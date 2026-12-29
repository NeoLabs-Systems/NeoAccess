/* Interactive hero wheel showcasing NeoAccess protocols and capabilities. */
(function () {
  var root = document.querySelector('[data-picker]');
  if (!root) return;

  var promptEl = root.querySelector('[data-picker-prompt]');
  var listEl = root.querySelector('[data-picker-list]');
  var timeEl = root.querySelector('[data-picker-time]');
  var statusEl = root.querySelector('[data-picker-status]');
  var badgeEl = root.querySelector('[data-picker-badge]');

  var items = [
    {
      label: 'SSH · xterm.js',
      host: 'prod-edge-01 · 10.0.14.21',
      latency: '14 ms',
      status: 'Connected via SSH · Ed25519 key',
      badge: 'encrypted'
    },
    {
      label: 'Apple Remote Desktop',
      host: 'studio-mac-mini · 10.0.14.42',
      latency: '22 ms',
      status: 'Streaming ARD/VNC · adaptive JPEG',
      badge: 'encrypted'
    },
    {
      label: 'Proxmox VE Cluster',
      host: 'pve-node-01 · 10.0.14.10',
      latency: '18 ms',
      status: '12 VMs & 6 LXC online · direct SSH',
      badge: 'tls verified'
    },
    {
      label: 'JetKVM Hardware',
      host: 'rack-02-kvm · 10.0.14.99',
      latency: '9 ms',
      status: 'Out-of-band BIOS & power ready',
      badge: 'hardware'
    },
    {
      label: 'Session Recorder',
      host: 'audit-vault · extension',
      latency: '0 ms',
      status: 'Capturing SSH & ARD replay stream',
      badge: 'extension'
    },
    {
      label: 'Wake-on-LAN',
      host: 'homelab-nas · 10.0.14.50',
      latency: '2 ms',
      status: 'Magic packet sent to offline host',
      badge: 'extension'
    },
    {
      label: 'Live Server Stats',
      host: 'prod-edge-01 · telemetry',
      latency: '11 ms',
      status: 'CPU 18% · RAM 4.2 / 16 GB · 42d up',
      badge: 'live'
    }
  ];

  // Build static DOM rows once
  listEl.innerHTML = '';
  var rows = items.map(function (item) {
    var li = document.createElement('li');
    li.textContent = item.label;
    listEl.appendChild(li);
    return li;
  });

  var active = 0;
  var reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function rowHeight() {
    var val = parseFloat(getComputedStyle(root).getPropertyValue('--row'));
    return isNaN(val) ? 40 : val;
  }

  function render(index) {
    var item = items[index];
    if (promptEl) promptEl.textContent = item.host;
    if (timeEl) timeEl.textContent = item.latency;
    if (statusEl) statusEl.textContent = item.status;
    if (badgeEl) badgeEl.textContent = item.badge;

    var rh = rowHeight();
    // Center the active row at slot 3 (matching .picker-time top: calc(var(--row) * 3))
    var offset = (3 - index) * rh;
    listEl.style.transform = 'translateY(' + offset + 'px)';

    rows.forEach(function (li, i) {
      var dist = Math.abs(i - index);
      li.className = i === index ? 'on done' : '';
      if (dist === 0) {
        li.style.opacity = '1';
      } else if (dist === 1) {
        li.style.opacity = '0.45';
      } else if (dist === 2) {
        li.style.opacity = '0.2';
      } else {
        li.style.opacity = '0.08';
      }
    });
  }

  listEl.classList.add('instant');
  render(active);
  requestAnimationFrame(function () {
    listEl.classList.remove('instant');
  });

  if (reduced) return;

  setInterval(function () {
    active = (active + 1) % items.length;
    render(active);
  }, 3200);
})();
