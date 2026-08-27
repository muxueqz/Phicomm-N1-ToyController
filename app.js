const statusBox = document.getElementById('status');
const timers = new WeakMap();

async function key(keycode, longclick = false) {
  statusBox.textContent = '发送中…';
  try {
    const response = await fetch('/api/key', {
      method: 'POST', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({keycode, longclick})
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
  const ip = document.getElementById('ip').value.trim();
  const response = await fetch('/api/config', {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({ip})});
  const result = await response.json();
  statusBox.textContent = result.ok ? 'IP 已保存：' + ip : '保存失败：' + result.error;
}
document.getElementById('save-ip').addEventListener('click', saveIp);

async function scan() {
  statusBox.textContent = '扫描中，请稍候…';
  document.getElementById('candidates').textContent = '';
  try {
    const response = await fetch('/api/scan'); const result = await response.json();
    if (!result.ok) { statusBox.textContent = result.error; return; }
    if (!result.candidates.length) { statusBox.textContent = '未发现 8080 HTTP 服务'; return; }
    statusBox.textContent = '请选择发现的设备（本机 IP：' + result.ip + '）';
    const box = document.getElementById('candidates');
    result.candidates.forEach(ip => { const button = document.createElement('button'); button.type = 'button'; button.className = 'secondary'; button.textContent = '使用 ' + ip; button.addEventListener('click', () => { document.getElementById('ip').value = ip; saveIp(); }); box.appendChild(button); });
  } catch (error) { statusBox.textContent = '扫描失败：' + error.message; }
}
document.getElementById('scan').addEventListener('click', scan);

fetch('/api/config').then(response => response.json()).then(result => {
  document.getElementById('ip').value = result.ip || ''; statusBox.textContent = 'N1: ' + (result.ip || '未设置');
}).catch(error => { statusBox.textContent = '读取配置失败：' + error.message; });
