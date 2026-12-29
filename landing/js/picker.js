/* Interactive hero showcase cycling through NeoAccess remote sessions. */
(function () {
  var root = document.querySelector('[data-picker]');
  if (!root) return;

  var promptEl = root.querySelector('[data-picker-prompt]');
  var listEl = root.querySelector('[data-picker-list]');
  var timeEl = root.querySelector('[data-picker-time]');
  var statusEl = root.querySelector('[data-picker-status]');
  var badgeEl = root.querySelector('[data-picker-badge]');

  var sessions = [
    {
      title: 'prod-edge-01 · 10.0.14.21',
      rows: ['SSH · xterm.js', 'Live Server Stats', 'Session Recorder', 'Wake-on-LAN'],
      winner: 0,
      latency: '14 ms',
      status: 'Connected via SSH · Ed25519 key',
      badge: 'encrypted'
    },
    {
      title: 'studio-mac-mini · 10.0.14.42',
      rows: ['Apple Remote Desktop', 'Adaptive JPEG Tiles', 'Clipboard Sync', 'Session Recorder'],
      winner: 0,
      latency: '22 ms',
      status: 'Streaming ARD/VNC · 60 fps adaptive',
      badge: 'encrypted'
    },
    {
      title: 'pve-cluster-01 · 10.0.14.10',
      rows: ['Proxmox VE API', 'VM & LXC Control', 'Direct SSH Bridge', 'Cluster Stats'],
      winner: 0,
      latency: '18 ms',
      status: '12 VMs & 6 LXC online · node pve-01',
      badge: 'tls verified'
    },
    {
      title: 'rack-02-kvm · 10.0.14.99',
      rows: ['JetKVM Hardware', 'BIOS / Out-of-Band', 'Power Control', 'Wake-on-LAN'],
      winner: 0,
      latency: '9 ms',
      status: 'Out-of-band KVM ready · BIOS access',
      badge: 'hardware'
    }
  ];

  var idx = 0;
  var reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function render(item) {
    if (promptEl) promptEl.textContent = item.title;
    if (timeEl) timeEl.textContent = item.latency;
    if (statusEl) statusEl.textContent = item.status;
    if (badgeEl) badgeEl.textContent = item.badge;
    if (listEl) {
      listEl.innerHTML = '';
      item.rows.forEach(function (label, i) {
        var li = document.createElement('li');
        li.textContent = label;
        if (i === item.winner) li.className = 'is-picked';
        listEl.appendChild(li);
      });
    }
  }

  render(sessions[0]);
  if (reduced) return;

  setInterval(function () {
    idx = (idx + 1) % sessions.length;
    render(sessions[idx]);
  }, 3600);
})();
