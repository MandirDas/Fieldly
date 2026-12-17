if ('serviceWorker' in navigator && window.isSecureContext) {
  navigator.serviceWorker.register('/offline.js').catch(console.warn);
}
