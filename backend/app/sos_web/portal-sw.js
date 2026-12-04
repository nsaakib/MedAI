'use strict';
// Med.ai partner portal service worker: shows driver offer alerts from Web Push.
// The push message carries no patient details; the portal shows them after sign-in.

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));

self.addEventListener('push', event => {
  let data = {};
  try { data = event.data ? event.data.json() : {}; } catch (_) { data = {}; }
  const url = typeof data.url === 'string' && data.url.startsWith('/sos/portal') ? data.url : '/sos/portal';
  event.waitUntil(self.registration.showNotification(data.title || 'Med.ai', {
    body: data.body || 'নতুন অ্যাম্বুলেন্স অফার · New ambulance offer',
    tag: data.tag || 'medai-offer',
    renotify: true,
    requireInteraction: true,
    vibrate: [400, 150, 400, 150, 400],
    data: {url},
  }));
});

self.addEventListener('notificationclick', event => {
  event.notification.close();
  const url = new URL(event.notification.data?.url || '/sos/portal', self.location.origin).href;
  event.waitUntil((async () => {
    const open = await self.clients.matchAll({type: 'window', includeUncontrolled: true});
    for (const client of open) {
      if (new URL(client.url).pathname === '/sos/portal') {
        await client.focus();
        return client.navigate(url);
      }
    }
    return self.clients.openWindow(url);
  })());
});
