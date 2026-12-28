package hosts

import "testing"

func TestDefaultPortAndNormalization(t *testing.T) {
	cases := []struct {
		proto    string
		wantPort int
	}{
		{"ssh", 22},
		{"vnc", 5900},
		{"ard", 5900},
		{"proxmox", 8006},
		{"jetkvm", 443},
		{"", 22},
	}
	for _, tc := range cases {
		p := hostPayload{Hostname: "  10.0.0.1  ", Protocol: tc.proto}
		normalizeHostPayload(&p)
		if p.Hostname != "10.0.0.1" {
			t.Fatalf("hostname not trimmed: %q", p.Hostname)
		}
		if p.Port != tc.wantPort {
			t.Fatalf("proto %q: got port %d want %d", tc.proto, p.Port, tc.wantPort)
		}
	}
}
