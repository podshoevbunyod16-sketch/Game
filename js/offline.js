'use strict';
// A full local source copy also works directly over file:// without a worker.
(async () => {
  const status = document.getElementById('offlineStatus');
  if (location.hostname === 'appassets.androidplatform.net') { status.textContent = 'Android · все ресурсы внутри приложения'; return; }
  if (location.protocol === 'file:') { status.textContent = 'Локальная копия · интернет не нужен'; return; }
  if (!('serviceWorker' in navigator)) { status.textContent = 'Для офлайна сохраните папку игры'; return; }
  try {
    await navigator.serviceWorker.register('./sw.js');
    const registration = await navigator.serviceWorker.ready;
    const announce = async () => {
      const worker = registration.active;
      if (!worker) return;
      const channel = new MessageChannel();
      channel.port1.onmessage = event => {
        if (event.data === 'offline-ready') status.textContent = 'Офлайн-копия готова ✓';
      };
      worker.postMessage('check-offline', [channel.port2]);
    };
    await announce();
    navigator.serviceWorker.addEventListener('controllerchange', announce);
  } catch (error) {
    status.textContent = 'Кэш недоступен · скачайте папку для офлайна';
  }
})();
