// Only the production game's HTML enables web ads. API, admin, support pages,
// workers.dev previews and bundled Android retain their existing strict policy.
export function isWebAdPage(request, env = {}) {
  const url = new URL(request.url);
  const ua = request.headers.get('user-agent') || '';
  // Legacy CSP2 clients cannot separate inline attributes from nonce-protected
  // script elements. Preserve their original working game, without advertising.
  const modern = Number(ua.match(/(?:Chrome|Chromium|Edg)\/(\d+)/)?.[1]) >= 120
    || Number(ua.match(/Firefox\/(\d+)/)?.[1]) >= 120
    || (/Safari\//.test(ua) && Number(ua.match(/Version\/(\d+)/)?.[1]) >= 17);
  return env.WEB_ADS_ENABLED !== 'false' && url.protocol === 'https:'
    && url.hostname === 'potuzhnodrop.com' && ['/', '/index.html'].includes(url.pathname)
    && ['GET', 'HEAD'].includes(request.method) && modern
    && !/Mobile|Android|iPhone|iPad|iPod|\bwv\b|WebView/i.test(ua);
}

export function webAdPolicy(nonce) {
  // CSP3 separates script elements from the legacy inline event handlers used
  // throughout the game. Every initial script gets a fresh response nonce;
  // strict-dynamic allows Google's changing descendants, not injected scripts.
  // Google documents eval support and HTTPS subresources for ad creatives/CMP.
  // Host entries are a CSP2 fallback, not a rolling CSP3 script allowlist.
  return [
    "default-src 'self'", "base-uri 'self'", "object-src 'none'", "form-action 'self'",
    `script-src 'self' 'nonce-${nonce}' 'strict-dynamic' 'unsafe-eval' 'unsafe-inline' https://pagead2.googlesyndication.com https://*.googlesyndication.com https://*.doubleclick.net https://*.google.com https://*.gstatic.com https://*.adtrafficquality.google`,
    "script-src-attr 'unsafe-inline'",
    "style-src 'self' 'unsafe-inline' https:", "font-src 'self' data: https:",
    "img-src 'self' data: blob: https:", "connect-src 'self' https:", "frame-src https:",
    "frame-ancestors 'none'"
  ].join('; ');
}

export function enableWebAds(response) {
  if (response.status !== 200 || !response.headers.get('content-type')?.includes('text/html')) return response;
  const nonce = crypto.randomUUID().replaceAll('-', '') + crypto.randomUUID().replaceAll('-', '');
  const headers = new Headers(response.headers);
  headers.set('Content-Security-Policy', webAdPolicy(nonce));
  // Per-response nonces must never be reused by a shared cache / 304 response.
  headers.set('Cache-Control', 'private, no-store');
  headers.delete('ETag');
  headers.delete('Last-Modified');
  headers.delete('Content-Length');
  const page = new Response(response.body, { status: response.status, headers });
  return new HTMLRewriter()
    .on('html', { element(element) { element.setAttribute('data-web-ads', 'enabled'); } })
    .on('script', { element(element) { element.setAttribute('nonce', nonce); } })
    .transform(page);
}
