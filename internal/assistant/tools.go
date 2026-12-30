package assistant

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"strconv"
	"strings"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/hosts"
	"github.com/NeoLabs-Systems/neolabs-go/agent"
	"github.com/google/uuid"
)

type ctxUserKey struct{}

func withUserID(ctx context.Context, userID int64) context.Context {
	return context.WithValue(ctx, ctxUserKey{}, userID)
}

func userIDFromContext(ctx context.Context) (int64, error) {
	id, ok := ctx.Value(ctxUserKey{}).(int64)
	if !ok || id <= 0 {
		return 0, errors.New("unauthorized assistant context")
	}
	return id, nil
}

func (s *Service) buildTools() *agent.Registry {
	reg := agent.NewRegistry()

	// --- Read tools (run immediately, strictly scoped to authenticated user) ---

	reg.Add(agent.Tool{
		Name:        "list_servers",
		Description: "List all servers configured for the current user (names, hostnames, ports, protocols, groups, tags). Never returns passwords or keys.",
		Label:       "Listing servers",
		Params: map[string]any{
			"type":       "object",
			"properties": map[string]any{},
		},
		Run: func(ctx context.Context, _ map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			items, err := s.listUserHosts(ctx, uid)
			if err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    items,
				Summary: fmt.Sprintf("%d server(s)", len(items)),
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "list_groups",
		Description: "List all server folders/groups for the current user.",
		Label:       "Listing server groups",
		Params: map[string]any{
			"type":       "object",
			"properties": map[string]any{},
		},
		Run: func(ctx context.Context, _ map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			groups, err := s.listUserGroups(ctx, uid)
			if err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    groups,
				Summary: fmt.Sprintf("%d group(s)", len(groups)),
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "test_server",
		Description: "Check TCP reachability and latency to one of the user's servers by hostId or hostName.",
		Label:       "Testing server connectivity",
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"hostId":   map[string]any{"type": "string", "description": "Server ID (optional if hostName is provided)"},
				"hostName": map[string]any{"type": "string", "description": "Server display name (optional if hostId is provided)"},
			},
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			h, err := s.findUserHost(ctx, uid, strArg(args, "hostId"), strArg(args, "hostName"))
			if err != nil {
				return agent.Result{}, err
			}
			addr := net.JoinHostPort(h.Hostname, strconv.Itoa(h.Port))
			start := time.Now()
			d := net.Dialer{Timeout: 4 * time.Second}
			conn, dialErr := d.DialContext(ctx, "tcp", addr)
			ms := time.Since(start).Milliseconds()
			if dialErr != nil {
				return agent.Result{
					Data: map[string]any{
						"host":      h.Name,
						"address":   addr,
						"reachable": false,
						"error":     dialErr.Error(),
					},
					Summary: h.Name + ": unreachable",
				}, nil
			}
			_ = conn.Close()
			return agent.Result{
				Data: map[string]any{
					"host":      h.Name,
					"address":   addr,
					"reachable": true,
					"latencyMs": ms,
				},
				Summary: fmt.Sprintf("%s: online (%dms)", h.Name, ms),
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "list_snippets",
		Description: "List all saved command snippets for the current user.",
		Label:       "Listing snippets",
		Params: map[string]any{
			"type":       "object",
			"properties": map[string]any{},
		},
		Run: func(ctx context.Context, _ map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			items, err := s.listUserSnippets(ctx, uid)
			if err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    items,
				Summary: fmt.Sprintf("%d snippet(s)", len(items)),
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "list_extensions",
		Description: "List available NeoAccess extensions and whether each is enabled for the current user.",
		Label:       "Listing extensions",
		Params: map[string]any{
			"type":       "object",
			"properties": map[string]any{},
		},
		Run: func(ctx context.Context, _ map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			items := s.extReg.ListForUser(ctx, uid)
			out := make([]map[string]any, 0, len(items))
			for _, it := range items {
				out = append(out, map[string]any{
					"id":          it.ID,
					"name":        it.Name,
					"enabled":     it.Enabled,
					"description": it.Description,
				})
			}
			return agent.Result{
				Data:    out,
				Summary: fmt.Sprintf("%d extension(s)", len(out)),
			}, nil
		},
	})

	// --- Write / remote-action tools (require explicit user approval card) ---

	reg.Add(agent.Tool{
		Name:        "create_server",
		Description: "Create a new server entry for the current user.",
		Label:       "Creating server",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"name":      map[string]any{"type": "string", "description": "Display name of the server"},
				"hostname":  map[string]any{"type": "string", "description": "Hostname or IP address"},
				"port":      map[string]any{"type": "integer", "description": "Port number (default 22 for SSH/SFTP/Docker, 5900 for VNC/ARD, 8006 for Proxmox)"},
				"protocol":  map[string]any{"type": "string", "description": "Primary protocol: ssh, sftp, vnc, ard, proxmox, docker, or jetkvm"},
				"protocols": map[string]any{"type": "array", "items": map[string]any{"type": "string"}, "description": "Optional list of enabled protocols (e.g. [\"ssh\", \"sftp\", \"docker\"])"},
				"username":  map[string]any{"type": "string", "description": "Login username"},
				"authType":  map[string]any{"type": "string", "description": "Authentication method: password, ssh_key, api_token, or none"},
				"groupId":   map[string]any{"type": "string", "description": "Optional folder/group ID"},
				"tags":      map[string]any{"type": "array", "items": map[string]any{"type": "string"}, "description": "Optional tags"},
				"notes":     map[string]any{"type": "string", "description": "Optional notes"},
			},
			"required": []string{"name", "hostname"},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			proto := strings.ToUpper(strArgDefault(args, "protocol", "ssh"))
			port := intArg(args, "port")
			addr := strArg(args, "hostname")
			if port > 0 {
				addr = fmt.Sprintf("%s:%d", addr, port)
			}
			rows := []agent.Row{
				{Label: "Name", Value: strArg(args, "name")},
				{Label: "Address", Value: addr},
				{Label: "Protocol", Value: proto},
			}
			if u := strArg(args, "username"); u != "" {
				rows = append(rows, agent.Row{Label: "Username", Value: u})
			}
			return agent.Confirm{
				Title: "Create server \"" + strArg(args, "name") + "\"",
				Rows:  rows,
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			id, summary, err := s.createUserHost(ctx, uid, args)
			if err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    map[string]any{"id": id, "name": strArg(args, "name")},
				Summary: summary,
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "update_server",
		Description: "Edit an existing server owned by the current user (name, hostname, port, protocols, username, groupId, tags, notes).",
		Label:       "Updating server",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"hostId":    map[string]any{"type": "string", "description": "Server ID (optional if hostName is provided)"},
				"hostName":  map[string]any{"type": "string", "description": "Current server name (optional if hostId is provided)"},
				"name":      map[string]any{"type": "string", "description": "New display name"},
				"hostname":  map[string]any{"type": "string", "description": "New hostname or IP"},
				"port":      map[string]any{"type": "integer", "description": "New port"},
				"protocol":  map[string]any{"type": "string", "description": "New primary protocol"},
				"protocols": map[string]any{"type": "array", "items": map[string]any{"type": "string"}, "description": "New list of enabled protocols"},
				"username":  map[string]any{"type": "string", "description": "New username"},
				"groupId":   map[string]any{"type": "string", "description": "New group ID (empty string removes from group)"},
				"tags":      map[string]any{"type": "array", "items": map[string]any{"type": "string"}, "description": "New tags"},
				"notes":     map[string]any{"type": "string", "description": "New notes"},
			},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			target := strArgDefault(args, "hostName", strArg(args, "hostId"))
			var rows []agent.Row
			for _, field := range []struct{ key, label string }{
				{"name", "Name"},
				{"hostname", "Hostname"},
				{"port", "Port"},
				{"protocol", "Protocol"},
				{"username", "Username"},
				{"notes", "Notes"},
			} {
				if v, ok := args[field.key]; ok && fmt.Sprint(v) != "" {
					rows = append(rows, agent.Row{Label: field.label, Value: fmt.Sprint(v)})
				}
			}
			if protos := strSliceArg(args, "protocols"); len(protos) > 0 {
				rows = append(rows, agent.Row{Label: "Protocols", Value: strings.Join(protos, ", ")})
			}
			return agent.Confirm{
				Title: "Update server \"" + target + "\"",
				Rows:  rows,
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			updated, err := s.updateUserHost(ctx, uid, args)
			if err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    updated,
				Summary: "Updated " + updated["name"].(string),
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "delete_server",
		Description: "Permanently delete a server owned by the current user.",
		Label:       "Deleting server",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"hostId":   map[string]any{"type": "string", "description": "Server ID"},
				"hostName": map[string]any{"type": "string", "description": "Server display name"},
			},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			target := strArgDefault(args, "hostName", strArg(args, "hostId"))
			return agent.Confirm{
				Title:  "Delete server \"" + target + "\"",
				Danger: true,
				Rows:   []agent.Row{{Label: "Server", Value: target}},
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			h, err := s.findUserHost(ctx, uid, strArg(args, "hostId"), strArg(args, "hostName"))
			if err != nil {
				return agent.Result{}, err
			}
			if _, err := s.db.W.ExecContext(ctx, `DELETE FROM hosts WHERE id = ? AND user_id = ?`, h.ID, uid); err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    map[string]any{"deleted": true, "id": h.ID, "name": h.Name},
				Summary: "Deleted " + h.Name,
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "create_group",
		Description: "Create a new server folder/group for organizing hosts.",
		Label:       "Creating group",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"name": map[string]any{"type": "string", "description": "Folder/group name"},
			},
			"required": []string{"name"},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			return agent.Confirm{
				Title: "Create folder \"" + strArg(args, "name") + "\"",
				Rows:  []agent.Row{{Label: "Folder", Value: strArg(args, "name")}},
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			name := strings.TrimSpace(strArg(args, "name"))
			if name == "" {
				return agent.Result{}, errors.New("group name is required")
			}
			id := uuid.NewString()
			_, err = s.db.W.ExecContext(
				ctx,
				`INSERT INTO host_groups (id, user_id, name, icon, sort_order) VALUES (?, ?, ?, 'dns', 0)`,
				id, uid, name,
			)
			if err != nil {
				return agent.Result{}, err
			}
			return agent.Result{
				Data:    map[string]any{"id": id, "name": name},
				Summary: "Created group " + name,
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "ssh_exec",
		Description: "Connect via SSH to one of the user's servers and execute a shell command end-to-end, returning stdout, stderr, and exit code.",
		Label:       "Running SSH command",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"hostId":   map[string]any{"type": "string", "description": "Server ID (optional if hostName is provided)"},
				"hostName": map[string]any{"type": "string", "description": "Server display name (optional if hostId is provided)"},
				"command":  map[string]any{"type": "string", "description": "Shell command to execute on the remote server"},
			},
			"required": []string{"command"},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			target := strArgDefault(args, "hostName", strArg(args, "hostId"))
			return agent.Confirm{
				Title: "Run SSH command on \"" + target + "\"",
				Rows: []agent.Row{
					{Label: "Server", Value: target},
					{Label: "Command", Value: strArg(args, "command")},
				},
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			cmd := strings.TrimSpace(strArg(args, "command"))
			if cmd == "" {
				return agent.Result{}, errors.New("command is required")
			}
			h, err := s.findUserHost(ctx, uid, strArg(args, "hostId"), strArg(args, "hostName"))
			if err != nil {
				return agent.Result{}, err
			}
			resolved, err := s.hostsSvc.ResolveByID(ctx, uid, h.ID)
			if err != nil {
				return agent.Result{}, err
			}
			execCtx, cancel := context.WithTimeout(ctx, 30*time.Second)
			defer cancel()
			res, execErr := s.sshGW.ExecHost(execCtx, uid, resolved, cmd)
			out := res.Stdout
			if len(out) > 8000 {
				out = out[:8000] + "\n... (truncated)"
			}
			errOut := res.Stderr
			if len(errOut) > 4000 {
				errOut = errOut[:4000] + "\n... (truncated)"
			}
			payload := map[string]any{
				"host":       h.Name,
				"ok":         res.OK,
				"exitCode":   res.ExitCode,
				"stdout":     out,
				"stderr":     errOut,
				"durationMs": res.DurationMs,
			}
			if execErr != nil {
				payload["error"] = execErr.Error()
			}
			summary := fmt.Sprintf("%s: exit %d (%dms)", h.Name, res.ExitCode, res.DurationMs)
			return agent.Result{Data: payload, Summary: summary}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "create_snippet",
		Description: "Create a reusable command snippet for the current user, optionally bound to a default server.",
		Label:       "Creating snippet",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"name":        map[string]any{"type": "string", "description": "Snippet title"},
				"command":     map[string]any{"type": "string", "description": "Shell command body"},
				"description": map[string]any{"type": "string", "description": "Short description"},
				"tags":        map[string]any{"type": "array", "items": map[string]any{"type": "string"}, "description": "Optional tags"},
				"hostId":      map[string]any{"type": "string", "description": "Optional default server ID"},
				"hostName":    map[string]any{"type": "string", "description": "Optional default server name"},
			},
			"required": []string{"name", "command"},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			rows := []agent.Row{
				{Label: "Name", Value: strArg(args, "name")},
				{Label: "Command", Value: strArg(args, "command")},
			}
			if srv := strArgDefault(args, "hostName", strArg(args, "hostId")); srv != "" {
				rows = append(rows, agent.Row{Label: "Server", Value: srv})
			}
			return agent.Confirm{
				Title: "Create snippet \"" + strArg(args, "name") + "\"",
				Rows:  rows,
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			name := strings.TrimSpace(strArg(args, "name"))
			command := strings.TrimSpace(strArg(args, "command"))
			if name == "" || command == "" {
				return agent.Result{}, errors.New("snippet name and command are required")
			}
			var hostID sql.NullString
			if rawHostID, rawHostName := strings.TrimSpace(strArg(args, "hostId")), strings.TrimSpace(strArg(args, "hostName")); rawHostID != "" || rawHostName != "" {
				h, findErr := s.findUserHost(ctx, uid, rawHostID, rawHostName)
				if findErr != nil {
					return agent.Result{}, findErr
				}
				hostID = sql.NullString{String: h.ID, Valid: true}
			}
			tagsJSON, _ := json.Marshal(strSliceArg(args, "tags"))
			id := uuid.NewString()
			_, err = s.db.W.ExecContext(
				ctx,
				`INSERT INTO snippets (id, user_id, name, description, command, tags_json, host_id) VALUES (?, ?, ?, ?, ?, ?, ?)`,
				id, uid, name, strings.TrimSpace(strArg(args, "description")), command, string(tagsJSON), hostID,
			)
			if err != nil {
				return agent.Result{}, err
			}
			data := map[string]any{"id": id, "name": name, "command": command}
			if hostID.Valid {
				data["hostId"] = hostID.String
			}
			return agent.Result{
				Data:    data,
				Summary: "Created snippet " + name,
			}, nil
		},
	})

	reg.Add(agent.Tool{
		Name:        "delete_snippet",
		Description: "Delete a saved command snippet owned by the current user.",
		Label:       "Deleting snippet",
		Write:       true,
		Params: map[string]any{
			"type": "object",
			"properties": map[string]any{
				"snippetId": map[string]any{"type": "string", "description": "Snippet ID"},
				"name":      map[string]any{"type": "string", "description": "Snippet name (optional if snippetId is provided)"},
			},
		},
		Confirm: func(args map[string]any) agent.Confirm {
			target := strArgDefault(args, "name", strArg(args, "snippetId"))
			return agent.Confirm{
				Title:  "Delete snippet \"" + target + "\"",
				Danger: true,
				Rows:   []agent.Row{{Label: "Snippet", Value: target}},
			}
		},
		Run: func(ctx context.Context, args map[string]any) (agent.Result, error) {
			uid, err := userIDFromContext(ctx)
			if err != nil {
				return agent.Result{}, err
			}
			id := strings.TrimSpace(strArg(args, "snippetId"))
			name := strings.TrimSpace(strArg(args, "name"))
			var resErr error
			if id != "" {
				_, resErr = s.db.W.ExecContext(ctx, `DELETE FROM snippets WHERE id = ? AND user_id = ? AND (? = '' OR LOWER(name) = LOWER(?))`, id, uid, name, name)
			} else if name != "" {
				_, resErr = s.db.W.ExecContext(ctx, `DELETE FROM snippets WHERE LOWER(name) = LOWER(?) AND user_id = ?`, name, uid)
			} else {
				return agent.Result{}, errors.New("snippetId or name is required")
			}
			if resErr != nil {
				return agent.Result{}, resErr
			}
			return agent.Result{
				Data:    map[string]any{"deleted": true},
				Summary: "Deleted snippet",
			}, nil
		},
	})

	return reg
}

// --- DB helpers strictly scoped to userID ---

func (s *Service) listUserHosts(ctx context.Context, userID int64) ([]map[string]any, error) {
	rows, err := s.db.R.QueryContext(
		ctx,
		`SELECT id, COALESCE(group_id, ''), category, name, hostname, port, protocol, username, auth_type, config_json, tags_json, notes
		 FROM hosts WHERE user_id = ? ORDER BY LOWER(name)`,
		userID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]map[string]any, 0)
	for rows.Next() {
		var id, groupID, category, name, hostname, protocol, username, authType, cfgJSON, tagsJSON, notes string
		var port int
		if err := rows.Scan(&id, &groupID, &category, &name, &hostname, &port, &protocol, &username, &authType, &cfgJSON, &tagsJSON, &notes); err != nil {
			return nil, err
		}
		var cfg map[string]any
		_ = json.Unmarshal([]byte(cfgJSON), &cfg)
		var tags []string
		_ = json.Unmarshal([]byte(tagsJSON), &tags)
		item := map[string]any{
			"id":       id,
			"name":     name,
			"hostname": hostname,
			"port":     port,
			"protocol": protocol,
			"category": category,
			"username": username,
			"authType": authType,
			"groupId":  groupID,
			"tags":     tags,
			"notes":    notes,
		}
		if protos, ok := cfg["protocols"]; ok {
			item["protocols"] = protos
		}
		out = append(out, item)
	}
	return out, rows.Err()
}

func (s *Service) findUserHost(ctx context.Context, userID int64, hostID, hostName string) (hosts.Host, error) {
	hostID = strings.TrimSpace(hostID)
	hostName = strings.TrimSpace(hostName)
	if hostID != "" {
		h, err := s.hostsSvc.GetByID(ctx, userID, hostID)
		// The approval card shows hostName, so it must name the server hostId selects.
		if err == nil && hostName != "" && !strings.EqualFold(h.Name, hostName) && !strings.EqualFold(h.Hostname, hostName) {
			return hosts.Host{}, fmt.Errorf("hostId and hostName %q refer to different servers", hostName)
		}
		return h, err
	}
	if hostName == "" {
		return hosts.Host{}, errors.New("hostId or hostName is required")
	}
	var id string
	err := s.db.R.QueryRowContext(
		ctx,
		`SELECT id FROM hosts WHERE user_id = ? AND (LOWER(name) = LOWER(?) OR LOWER(hostname) = LOWER(?)) LIMIT 1`,
		userID, hostName, hostName,
	).Scan(&id)
	if err != nil {
		return hosts.Host{}, fmt.Errorf("server %q not found", hostName)
	}
	return s.hostsSvc.GetByID(ctx, userID, id)
}

func (s *Service) createUserHost(ctx context.Context, userID int64, args map[string]any) (string, string, error) {
	name := strings.TrimSpace(strArg(args, "name"))
	hostname := strings.TrimSpace(strArg(args, "hostname"))
	if name == "" || hostname == "" {
		return "", "", errors.New("name and hostname are required")
	}
	proto := strings.ToLower(strArgDefault(args, "protocol", hosts.ProtoSSH))
	switch proto {
	case hosts.ProtoSSH, hosts.ProtoSFTP, hosts.ProtoVNC, hosts.ProtoARD, hosts.ProtoProxmox, hosts.ProtoDocker, hosts.ProtoJetKVM:
	default:
		proto = hosts.ProtoSSH
	}
	port := intArg(args, "port")
	if port <= 0 || port > 65535 {
		switch proto {
		case hosts.ProtoVNC, hosts.ProtoARD:
			port = 5900
		case hosts.ProtoProxmox:
			port = 8006
		case hosts.ProtoJetKVM:
			port = 443
		default:
			port = 22
		}
	}
	category := hosts.CategoryRemote
	if proto == hosts.ProtoProxmox || proto == hosts.ProtoJetKVM || proto == hosts.ProtoDocker {
		category = hosts.CategoryPlatform
	}
	authType := strings.ToLower(strArgDefault(args, "authType", hosts.AuthPassword))
	switch authType {
	case hosts.AuthPassword, hosts.AuthSSHKey, hosts.AuthAPIToken, hosts.AuthNone:
	default:
		authType = hosts.AuthPassword
	}
	protos := strSliceArg(args, "protocols")
	if len(protos) == 0 {
		protos = []string{proto}
	}
	cfgJSON, _ := json.Marshal(map[string]any{"protocols": protos})
	tagsJSON, _ := json.Marshal(strSliceArg(args, "tags"))
	var groupID any
	if g := strings.TrimSpace(strArg(args, "groupId")); g != "" {
		groupID = g
	}

	id := uuid.NewString()
	_, err := s.db.W.ExecContext(
		ctx,
		`INSERT INTO hosts (id, user_id, group_id, category, name, hostname, port, protocol, username, auth_type, config_json, tags_json, notes)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, userID, groupID, category, name, hostname, port, proto,
		strings.TrimSpace(strArg(args, "username")), authType, string(cfgJSON), string(tagsJSON),
		strings.TrimSpace(strArg(args, "notes")),
	)
	if err != nil {
		return "", "", err
	}
	return id, fmt.Sprintf("Created %s (%s:%d)", name, hostname, port), nil
}

func (s *Service) updateUserHost(ctx context.Context, userID int64, args map[string]any) (map[string]any, error) {
	h, err := s.findUserHost(ctx, userID, strArg(args, "hostId"), strArg(args, "hostName"))
	if err != nil {
		return nil, err
	}
	name := h.Name
	if v := strings.TrimSpace(strArg(args, "name")); v != "" {
		name = v
	}
	hostname := h.Hostname
	if v := strings.TrimSpace(strArg(args, "hostname")); v != "" {
		hostname = v
	}
	port := h.Port
	if p := intArg(args, "port"); p > 0 && p <= 65535 {
		port = p
	}
	proto := h.Protocol
	if v := strings.ToLower(strings.TrimSpace(strArg(args, "protocol"))); v != "" {
		proto = v
	}
	username := h.Username
	if _, ok := args["username"]; ok {
		username = strings.TrimSpace(strArg(args, "username"))
	}
	notes := h.Notes
	if _, ok := args["notes"]; ok {
		notes = strings.TrimSpace(strArg(args, "notes"))
	}
	groupID := h.GroupID
	if _, ok := args["groupId"]; ok {
		g := strings.TrimSpace(strArg(args, "groupId"))
		if g == "" {
			groupID = nil
		} else {
			groupID = &g
		}
	}
	tags := h.Tags
	if _, ok := args["tags"]; ok {
		tags = strSliceArg(args, "tags")
	}
	cfg := h.Config
	if cfg == nil {
		cfg = map[string]any{}
	}
	if protos := strSliceArg(args, "protocols"); len(protos) > 0 {
		cfg["protocols"] = protos
	}
	cfgJSON, _ := json.Marshal(cfg)
	tagsJSON, _ := json.Marshal(tags)

	_, err = s.db.W.ExecContext(
		ctx,
		`UPDATE hosts SET name = ?, hostname = ?, port = ?, protocol = ?, username = ?, group_id = ?, config_json = ?, tags_json = ?, notes = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
		 WHERE id = ? AND user_id = ?`,
		name, hostname, port, proto, username, groupID, string(cfgJSON), string(tagsJSON), notes, h.ID, userID,
	)
	if err != nil {
		return nil, err
	}
	return map[string]any{
		"id":       h.ID,
		"name":     name,
		"hostname": hostname,
		"port":     port,
		"protocol": proto,
		"username": username,
	}, nil
}

func (s *Service) listUserGroups(ctx context.Context, userID int64) ([]map[string]any, error) {
	rows, err := s.db.R.QueryContext(ctx, `SELECT id, name FROM host_groups WHERE user_id = ? ORDER BY LOWER(name)`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]map[string]any, 0)
	for rows.Next() {
		var id, name string
		if err := rows.Scan(&id, &name); err != nil {
			return nil, err
		}
		out = append(out, map[string]any{"id": id, "name": name})
	}
	return out, rows.Err()
}

func (s *Service) listUserSnippets(ctx context.Context, userID int64) ([]map[string]any, error) {
	rows, err := s.db.R.QueryContext(
		ctx,
		`SELECT id, name, description, command, tags_json, host_id FROM snippets WHERE user_id = ? ORDER BY LOWER(name)`,
		userID,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := make([]map[string]any, 0)
	for rows.Next() {
		var id, name, desc, cmd, tagsJSON string
		var hostID sql.NullString
		if err := rows.Scan(&id, &name, &desc, &cmd, &tagsJSON, &hostID); err != nil {
			return nil, err
		}
		var tags []string
		_ = json.Unmarshal([]byte(tagsJSON), &tags)
		item := map[string]any{
			"id":          id,
			"name":        name,
			"description": desc,
			"command":     cmd,
			"tags":        tags,
		}
		if hostID.Valid && strings.TrimSpace(hostID.String) != "" {
			item["hostId"] = hostID.String
		}
		out = append(out, item)
	}
	return out, rows.Err()
}

func strArg(args map[string]any, key string) string {
	v, _ := args[key].(string)
	return v
}

func strArgDefault(args map[string]any, key, fallback string) string {
	v := strings.TrimSpace(strArg(args, key))
	if v == "" {
		return fallback
	}
	return v
}

func intArg(args map[string]any, key string) int {
	switch v := args[key].(type) {
	case float64:
		return int(v)
	case int:
		return v
	case int64:
		return int(v)
	case json.Number:
		n, _ := v.Int64()
		return int(n)
	case string:
		n, _ := strconv.Atoi(strings.TrimSpace(v))
		return n
	default:
		return 0
	}
}

func strSliceArg(args map[string]any, key string) []string {
	raw, ok := args[key].([]any)
	if !ok {
		if s, ok := args[key].([]string); ok {
			return s
		}
		return nil
	}
	out := make([]string, 0, len(raw))
	for _, item := range raw {
		if s, ok := item.(string); ok && strings.TrimSpace(s) != "" {
			out = append(out, strings.TrimSpace(s))
		}
	}
	return out
}
