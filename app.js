const statusBox = document.getElementById('status');
const timers = new WeakMap();
const ipStorageKey = 'n1-ip';

function currentIp() { return document.getElementById('ip').value.trim(); }

async function key(keycode, longclick = false) {
  const ip = currentIp();
  if (!ip) { statusBox.textContent = '请先设置 N1 IP'; return; }
  statusBox.textContent = '发送中…';
  try {
    const response = await fetch('/api/key', {
      method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({keycode, longclick, ip})
    });
    const result = await response.json();
    statusBox.textContent = result.ok ? '已发送 · N1: ' + document.getElementById('ip').value : '失败：' + (result.error || response.status);
  } catch (error) { statusBox.textContent = '连接失败：' + error.message; }
}

function bind(button) {
  const code = Number(button.dataset.key);
  let pointerActive = false;
  button.addEventListener('click', () => { if (!pointerActive) key(code); });
  button.addEventListener('pointerdown', event => {
    pointerActive = true; event.preventDefault(); key(code);
    timers.set(button, setInterval(() => key(code, true), 350));
  });
  ['pointerup', 'pointercancel', 'pointerleave'].forEach(name => button.addEventListener(name, () => {
    const timer = timers.get(button); if (timer) clearInterval(timer);
    timers.delete(button); setTimeout(() => { pointerActive = false; }, 0);
  }));
}
document.querySelectorAll('[data-key]').forEach(bind);
document.getElementById('test').addEventListener('click', () => key(23));

async function saveIp() {
  const ip = currentIp();
  if (!/^[0-9]{1,3}(\.[0-9]{1,3}){3}$/.test(ip)) { statusBox.textContent = '保存失败：invalid IPv4 address'; return; }
  localStorage.setItem(ipStorageKey, ip);
  statusBox.textContent = 'IP 已保存：' + ip;
}
document.getElementById('save-ip').addEventListener('click', saveIp);

async function scan() {
  statusBox.textContent = '扫描中，请稍候…';
  document.getElementById('candidates').textContent = '';
  try {
    const scanIp = document.getElementById('scan-ip').value.trim();
    const query = scanIp ? '?ip=' + encodeURIComponent(scanIp) : '';
    const response = await fetch('/api/scan' + query); const result = await response.json();
    if (!result.ok) { statusBox.textContent = result.error; return; }
    if (!result.candidates.length) { statusBox.textContent = '未发现 8080 HTTP 服务'; return; }
    statusBox.textContent = '请选择发现的设备（本机 IP：' + result.ip + '）';
    const box = document.getElementById('candidates');
    result.candidates.forEach(ip => { const button = document.createElement('button'); button.type = 'button'; button.className = 'secondary'; button.textContent = '使用 ' + ip; button.addEventListener('click', () => { document.getElementById('ip').value = ip; saveIp(); }); box.appendChild(button); });
  } catch (error) { statusBox.textContent = '扫描失败：' + error.message; }
}
document.getElementById('scan').addEventListener('click', scan);

const savedIp = localStorage.getItem(ipStorageKey) || '';
document.getElementById('ip').value = savedIp;
statusBox.textContent = 'N1: ' + (savedIp || '未设置');
