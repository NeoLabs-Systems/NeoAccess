package stats

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/auth"
	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	sshproto "github.com/NeoLabs-Systems/neoaccess/internal/protocols/ssh"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
)

// ServerStats is the unified live telemetry response for Linux, macOS, Windows,
// Proxmox VE, and TCP-only targets (VNC/ARD/JetKVM).
type ServerStats struct {
	Reachable      bool     `json:"reachable"`
	LatencyMs      int64    `json:"latencyMs"`
	OS             string   `json:"os,omitempty"`
	OSVersion      string   `json:"osVersion,omitempty"`
	Hostname       string   `json:"hostname,omitempty"`
	Uptime         string   `json:"uptime,omitempty"`
	CPUPercent     *float64 `json:"cpuPercent,omitempty"`
	CPUCores       int      `json:"cpuCores,omitempty"`
	MemUsedBytes   int64    `json:"memUsedBytes,omitempty"`
	MemTotalBytes  int64    `json:"memTotalBytes,omitempty"`
	DiskUsedBytes  int64    `json:"diskUsedBytes,omitempty"`
	DiskTotalBytes int64    `json:"diskTotalBytes,omitempty"`
	LoadAvg        string   `json:"loadAvg,omitempty"`
	GuestsRunning  int      `json:"guestsRunning,omitempty"`
	GuestsTotal    int      `json:"guestsTotal,omitempty"`
	Note           string   `json:"note,omitempty"`
	Error          string   `json:"error,omitempty"`
}

// Service collects live server stats over Proxmox VE REST API, SSH
// (Linux / macOS / Windows), or TCP reachability probe.
type Service struct {
	hosts *hosts.Service
	sshGW *sshproto.Gateway
}

// New creates a live stats Service.
func New(hostsSvc *hosts.Service, sshGW *sshproto.Gateway) *Service {
	return &Service{hosts: hostsSvc, sshGW: sshGW}
}

// Register mounts GET /api/hosts/{id}/stats on mux.
func (s *Service) Register(mux *http.ServeMux, authSvc *auth.Service) {
	mux.HandleFunc("GET /api/hosts/{id}/stats", authSvc.RequireAuth(s.handleStats))
}

func (s *Service) handleStats(w http.ResponseWriter, r *http.Request) {
	u, _ := auth.UserFromContext(r.Context())
	target, err := s.hosts.ResolveByID(r.Context(), u.ID, r.PathValue("id"))
	if err != nil {
		httpx.ErrorCode(w, http.StatusNotFound, "Host not found", "NOT_FOUND")
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 12*time.Second)
	defer cancel()

	var result ServerStats
	switch target.Protocol {
	case hosts.ProtoProxmox:
		result = s.collectProxmox(ctx, target)
	case hosts.ProtoSSH:
		result = s.collectSSH(ctx, u.ID, target)
	default:
		result = s.collectTCP(ctx, target)
	}
	httpx.WriteJSON(w, http.StatusOK, result)
}

func (s *Service) collectTCP(ctx context.Context, target hosts.ResolvedHost) ServerStats {
	start := time.Now()
	d := net.Dialer{Timeout: 5 * time.Second}
	conn, err := d.DialContext(ctx, "tcp", net.JoinHostPort(target.Hostname, strconv.Itoa(target.Port)))
	latency := time.Since(start).Milliseconds()
	if err != nil {
		return ServerStats{
			Reachable: false,
			LatencyMs: latency,
			Error:     err.Error(),
		}
	}
	_ = conn.Close()
	return ServerStats{
		Reachable: true,
		LatencyMs: latency,
		OS:        strings.ToUpper(string(target.Protocol)),
		Hostname:  target.Hostname,
		Note:      "Live CPU/RAM/disk telemetry is available for SSH and Proxmox VE hosts.",
	}
}

func (s *Service) collectProxmox(ctx context.Context, target hosts.ResolvedHost) ServerStats {
	start := time.Now()
	tlsVerify := true
	if v, ok := target.Config["tlsVerify"].(bool); ok {
		tlsVerify = v
	}
	scheme := "https"
	if v, ok := target.Config["scheme"].(string); ok && (v == "http" || v == "https") {
		scheme = v
	}
	baseURL := fmt.Sprintf("%s://%s:%d", scheme, target.Hostname, target.Port)
	client := &http.Client{
		Timeout: 10 * time.Second,
		Transport: &http.Transport{
			TLSClientConfig: &tls.Config{InsecureSkipVerify: !tlsVerify},
		},
	}

	authHeader, err := proxmoxAuthHeader(ctx, client, baseURL, target)
	if err != nil {
		return ServerStats{
			Reachable: false,
			LatencyMs: time.Since(start).Milliseconds(),
			OS:        "Proxmox VE",
			Error:     err.Error(),
		}
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, baseURL+"/api2/json/cluster/resources", nil)
	if err != nil {
		return ServerStats{Reachable: false, Error: err.Error()}
	}
	if strings.HasPrefix(authHeader, "COOKIE:") {
		req.Header.Set("Cookie", "PVEAuthCookie="+strings.TrimPrefix(authHeader, "COOKIE:"))
	} else {
		req.Header.Set("Authorization", authHeader)
	}

	resp, err := client.Do(req)
	latency := time.Since(start).Milliseconds()
	if err != nil {
		return ServerStats{Reachable: false, LatencyMs: latency, OS: "Proxmox VE", Error: err.Error()}
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 4<<20))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return ServerStats{
			Reachable: false,
			LatencyMs: latency,
			OS:        "Proxmox VE",
			Error:     fmt.Sprintf("Proxmox API returned %d", resp.StatusCode),
		}
	}

	var env struct {
		Data []struct {
			Type    string  `json:"type"`
			Node    string  `json:"node"`
			Status  string  `json:"status"`
			CPU     float64 `json:"cpu"`
			MaxCPU  int     `json:"maxcpu"`
			Mem     int64   `json:"mem"`
			MaxMem  int64   `json:"maxmem"`
			Disk    int64   `json:"disk"`
			MaxDisk int64   `json:"maxdisk"`
			Uptime  int64   `json:"uptime"`
		} `json:"data"`
	}
	if err := json.Unmarshal(body, &env); err != nil {
		return ServerStats{Reachable: false, LatencyMs: latency, OS: "Proxmox VE", Error: "Invalid Proxmox JSON"}
	}

	var (
		nodeCount     int
		totalCPU      float64
		totalCores    int
		memUsed       int64
		memTotal      int64
		diskUsed      int64
		diskTotal     int64
		maxUptime     int64
		guestsRunning int
		guestsTotal   int
		firstNode     string
	)
	for _, r := range env.Data {
		switch r.Type {
		case "node":
			nodeCount++
			if firstNode == "" {
				firstNode = r.Node
			}
			totalCPU += r.CPU * 100
			totalCores += r.MaxCPU
			memUsed += r.Mem
			memTotal += r.MaxMem
			diskUsed += r.Disk
			diskTotal += r.MaxDisk
			if r.Uptime > maxUptime {
				maxUptime = r.Uptime
			}
		case "qemu", "lxc":
			guestsTotal++
			if r.Status == "running" {
				guestsRunning++
			}
		}
	}

	res := ServerStats{
		Reachable:      true,
		LatencyMs:      latency,
		OS:             "Proxmox VE",
		OSVersion:      fmt.Sprintf("%d %s", nodeCount, plural(nodeCount, "node", "nodes")),
		Hostname:       firstNode,
		Uptime:         formatUptimeSeconds(maxUptime),
		CPUCores:       totalCores,
		MemUsedBytes:   memUsed,
		MemTotalBytes:  memTotal,
		DiskUsedBytes:  diskUsed,
		DiskTotalBytes: diskTotal,
		GuestsRunning:  guestsRunning,
		GuestsTotal:    guestsTotal,
	}
	if nodeCount > 0 {
		avgCPU := totalCPU / float64(nodeCount)
		res.CPUPercent = &avgCPU
	}
	return res
}

func proxmoxAuthHeader(ctx context.Context, client *http.Client, baseURL string, target hosts.ResolvedHost) (string, error) {
	if target.AuthType == hosts.AuthAPIToken {
		tokenID := strings.TrimSpace(target.Username)
		secret := strings.TrimSpace(target.AuthSecret)
		if tokenID == "" || secret == "" {
			return "", fmt.Errorf("Proxmox API token ID and secret are required")
		}
		return fmt.Sprintf("PVEAPIToken=%s=%s", tokenID, secret), nil
	}
	form := url.Values{}
	user := strings.TrimSpace(target.Username)
	if !strings.Contains(user, "@") {
		realm, _ := target.Config["proxmoxRealm"].(string)
		if realm == "" {
			realm = "pam"
		}
		user = user + "@" + realm
	}
	form.Set("username", user)
	form.Set("password", target.AuthSecret)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, baseURL+"/api2/json/access/ticket", strings.NewReader(form.Encode()))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := client.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", fmt.Errorf("Proxmox login rejected (%d)", resp.StatusCode)
	}
	var ticket struct {
		Data struct {
			Ticket string `json:"ticket"`
		} `json:"data"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&ticket); err != nil || ticket.Data.Ticket == "" {
		return "", fmt.Errorf("Invalid Proxmox ticket response")
	}
	return "COOKIE:" + ticket.Data.Ticket, nil
}

// Single POSIX probe supporting both Linux and macOS (Darwin).
const posixStatsProbe = `
OS=$(uname -s 2>/dev/null || echo Unknown)
echo "OS=$OS"
echo "HOST=$(hostname 2>/dev/null)"
if [ "$OS" = "Linux" ]; then
  if [ -r /etc/os-release ]; then
    . /etc/os-release 2>/dev/null
    echo "OSVER=${PRETTY_NAME:-$NAME}"
  fi
  echo "CORES=$(nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo 2>/dev/null || echo 1)"
  awk '{printf "UPTIME=%.0f\n", $1}' /proc/uptime 2>/dev/null
  awk '{printf "LOAD=%s, %s, %s\n", $1, $2, $3}' /proc/loadavg 2>/dev/null
  awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} /^MemFree:/{f=$2} END{if(a==0)a=f; printf "MEMTOTAL=%d\nMEMUSED=%d\n", t*1024, (t-a)*1024}' /proc/meminfo 2>/dev/null
  df -Pk / 2>/dev/null | awk 'NR==2{printf "DISKTOTAL=%d\nDISKUSED=%d\n", $2*1024, $3*1024}'
  awk '/^cpu /{u=$2+$4; t=$2+$3+$4+$5+$6+$7+$8; if(t>0) printf "CPU=%.1f\n", (u*100)/t}' /proc/stat 2>/dev/null
elif [ "$OS" = "Darwin" ]; then
  echo "OSVER=$(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null)"
  echo "CORES=$(sysctl -n hw.ncpu 2>/dev/null || echo 1)"
  BOOT=$(sysctl -n kern.boottime 2>/dev/null | sed -E 's/.*sec = ([0-9]+).*/\1/')
  NOW=$(date +%s)
  if [ -n "$BOOT" ]; then echo "UPTIME=$((NOW - BOOT))"; fi
  sysctl -n vm.loadavg 2>/dev/null | awk '{printf "LOAD=%s, %s, %s\n", $2, $3, $4}'
  MEMTOTAL=$(sysctl -n hw.memsize 2>/dev/null || echo 0)
  echo "MEMTOTAL=$MEMTOTAL"
  PAGESIZE=$(pagesize 2>/dev/null || echo 4096)
  vm_stat 2>/dev/null | awk -v ps="$PAGESIZE" '
    /Pages active:/ {a=$3}
    /Pages wired down:/ {w=$4}
    /Pages occupied by compressor:/ {c=$5}
    END {gsub(/\./,"",a); gsub(/\./,"",w); gsub(/\./,"",c); printf "MEMUSED=%d\n", (a+w+c)*ps}
  '
  df -Pk / 2>/dev/null | awk 'NR==2{printf "DISKTOTAL=%d\nDISKUSED=%d\n", $2*1024, $3*1024}'
  top -l 1 -n 0 2>/dev/null | awk -F'[:,%]' '/CPU usage:/ {printf "CPU=%.1f\n", $2+$4}'
fi
`

// PowerShell probe fallback for Windows OpenSSH hosts.
const windowsStatsProbe = `powershell -NoProfile -Command "$os=Get-CimInstance Win32_OperatingSystem; $cpu=Get-CimInstance Win32_Processor; $disk=Get-CimInstance Win32_LogicalDisk -Filter \"DeviceID='C:'\"; $up=[int]((Get-Date)-$os.LastBootUpTime).TotalSeconds; Write-Output 'OS=Windows'; Write-Output ('OSVER='+$os.Caption); Write-Output ('HOST='+$env:COMPUTERNAME); Write-Output ('CORES='+(($cpu|Measure-Object -Property NumberOfLogicalProcessors -Sum).Sum)); Write-Output ('CPU='+(($cpu|Measure-Object -Property LoadPercentage -Average).Average)); Write-Output ('UPTIME='+$up); Write-Output ('MEMTOTAL='+($os.TotalVisibleMemorySize*1024)); Write-Output ('MEMUSED='+(($os.TotalVisibleMemorySize-$os.FreePhysicalMemory)*1024)); if($disk){Write-Output ('DISKTOTAL='+$disk.Size); Write-Output ('DISKUSED='+($disk.Size-$disk.FreeSpace))}"`

func (s *Service) collectSSH(ctx context.Context, userID int64, target hosts.ResolvedHost) ServerStats {
	start := time.Now()
	client, seenFP, err := s.sshGW.Dial(ctx, userID, target)
	latency := time.Since(start).Milliseconds()
	if err != nil {
		return ServerStats{
			Reachable: false,
			LatencyMs: latency,
			Error:     err.Error(),
		}
	}
	defer client.Close()
	s.hosts.RecordConnected(context.Background(), userID, target.ID, seenFP)

	runCmd := func(cmd string) (string, error) {
		sess, err := client.NewSession()
		if err != nil {
			return "", err
		}
		defer sess.Close()
		var out bytes.Buffer
		sess.Stdout = &out
		err = sess.Run(cmd)
		return out.String(), err
	}

	out, err := runCmd(posixStatsProbe)
	kv := parseKV(out)
	if err != nil || kv["OS"] == "" || kv["OS"] == "Unknown" {
		// Try Windows PowerShell fallback
		winOut, winErr := runCmd(windowsStatsProbe)
		if winErr == nil {
			winKV := parseKV(winOut)
			if winKV["OS"] != "" {
				kv = winKV
			}
		}
	}

	res := ServerStats{
		Reachable: true,
		LatencyMs: latency,
		OS:        normalizeOS(kv["OS"]),
		OSVersion: kv["OSVER"],
		Hostname:  kv["HOST"],
		LoadAvg:   kv["LOAD"],
	}
	if res.Hostname == "" {
		res.Hostname = target.Hostname
	}
	if v, err := strconv.Atoi(kv["CORES"]); err == nil && v > 0 {
		res.CPUCores = v
	}
	if v, err := strconv.ParseFloat(kv["CPU"], 64); err == nil && v >= 0 {
		if v > 100 {
			v = 100
		}
		res.CPUPercent = &v
	}
	if v, err := strconv.ParseInt(kv["UPTIME"], 10, 64); err == nil && v > 0 {
		res.Uptime = formatUptimeSeconds(v)
	}
	if v, err := strconv.ParseInt(kv["MEMTOTAL"], 10, 64); err == nil && v > 0 {
		res.MemTotalBytes = v
	}
	if v, err := strconv.ParseInt(kv["MEMUSED"], 10, 64); err == nil && v >= 0 {
		res.MemUsedBytes = v
	}
	if v, err := strconv.ParseInt(kv["DISKTOTAL"], 10, 64); err == nil && v > 0 {
		res.DiskTotalBytes = v
	}
	if v, err := strconv.ParseInt(kv["DISKUSED"], 10, 64); err == nil && v >= 0 {
		res.DiskUsedBytes = v
	}
	return res
}

func parseKV(raw string) map[string]string {
	out := make(map[string]string)
	for _, line := range strings.Split(raw, "\n") {
		line = strings.TrimSpace(line)
		idx := strings.IndexByte(line, '=')
		if idx <= 0 {
			continue
		}
		key := strings.TrimSpace(line[:idx])
		val := strings.TrimSpace(line[idx+1:])
		if key != "" && val != "" {
			out[key] = val
		}
	}
	return out
}

func normalizeOS(raw string) string {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "darwin":
		return "macOS"
	case "linux":
		return "Linux"
	case "windows":
		return "Windows"
	default:
		if raw == "" {
			return "SSH"
		}
		return raw
	}
}

func formatUptimeSeconds(sec int64) string {
	if sec <= 0 {
		return ""
	}
	days := sec / 86400
	hours := (sec % 86400) / 3600
	mins := (sec % 3600) / 60
	if days > 0 {
		return fmt.Sprintf("%dd %dh %dm", days, hours, mins)
	}
	if hours > 0 {
		return fmt.Sprintf("%dh %dm", hours, mins)
	}
	return fmt.Sprintf("%dm", mins)
}

func plural(n int, singular, plural string) string {
	if n == 1 {
		return singular
	}
	return plural
}
