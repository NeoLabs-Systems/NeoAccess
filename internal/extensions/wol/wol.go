// Package wol implements the Wake-on-LAN extension for NeoAccess, sending
// IEEE 802.3 UDP Magic Packets to wake sleeping homelab or office machines
// configured with a MAC address.
package wol

import (
	"context"
	"fmt"
	"net"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/extensions"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

const ExtensionID = "wake-on-lan"

// Extension implements extensions.Extension for Wake-on-LAN.
type Extension struct {
	hosts *hosts.Service
}

// New creates a Wake-on-LAN extension.
func New(hostsSvc *hosts.Service) *Extension {
	return &Extension{hosts: hostsSvc}
}

func (e *Extension) Manifest() extensions.Manifest {
	return extensions.Manifest{
		ID:             ExtensionID,
		Name:           "Wake-on-LAN",
		Description:    "Send UDP Magic Packets to power on sleeping servers that have a MAC address configured.",
		Category:       "automation",
		Version:        "1.0.0",
		Author:         "NeoLabs",
		Icon:           "power",
		HasWorkspace:   false,
		DefaultEnabled: false,
		Capabilities:   []string{"host.wake"},
		ConfigSchema: []extensions.ConfigField{
			{
				Key:          "broadcastAddr",
				Label:        "Broadcast address",
				Description:  "Target UDP broadcast address for Magic Packets.",
				Type:         "string",
				DefaultValue: "255.255.255.255:9",
			},
		},
	}
}

func (e *Extension) RegisterRoutes(mux *http.ServeMux, authSvc *auth.Service, reg *extensions.Registry) {
	mux.HandleFunc("POST /api/extensions/wake-on-lan/wake/{hostId}", authSvc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		u, _ := auth.UserFromContext(r.Context())
		st := reg.StateFor(r.Context(), u.ID, ExtensionID)
		if !st.Enabled {
			httpx.ErrorCode(w, http.StatusForbidden, "Wake-on-LAN extension is disabled", "EXTENSION_DISABLED")
			return
		}
		target, err := e.hosts.ResolveByID(r.Context(), u.ID, r.PathValue("hostId"))
		if err != nil {
			httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
			return
		}
		macStr, _ := target.Config["wolMac"].(string)
		mac, err := net.ParseMAC(strings.TrimSpace(macStr))
		if err != nil || len(mac) != 6 {
			httpx.ErrorCode(w, http.StatusBadRequest, "Host has no valid Wake-on-LAN MAC address configured", "INVALID_MAC")
			return
		}
		bcast, _ := st.Config["broadcastAddr"].(string)
		if strings.TrimSpace(bcast) == "" {
			bcast = "255.255.255.255:9"
		}
		if err := sendMagicPacket(bcast, mac); err != nil {
			httpx.Error(w, http.StatusBadGateway, fmt.Sprintf("Failed to send Magic Packet: %v", err))
			return
		}
		httpx.WriteJSON(w, http.StatusOK, map[string]any{
			"ok":  true,
			"mac": mac.String(),
		})
	}))
}

func (e *Extension) OnSessionStart(_ context.Context, _ map[string]any, _ extensions.SessionEvent) {}
func (e *Extension) OnSessionChunk(_ context.Context, _ map[string]any, _ extensions.ChunkEvent)   {}
func (e *Extension) OnSessionEnd(_ context.Context, _ map[string]any, _ extensions.SessionEvent)   {}

func sendMagicPacket(broadcastAddr string, mac net.HardwareAddr) error {
	var packet [102]byte
	for i := 0; i < 6; i++ {
		packet[i] = 0xFF
	}
	for i := 0; i < 16; i++ {
		copy(packet[6+i*6:], mac)
	}
	conn, err := net.Dial("udp", broadcastAddr)
	if err != nil {
		return err
	}
	defer conn.Close()
	_, err = conn.Write(packet[:])
	return err
}
