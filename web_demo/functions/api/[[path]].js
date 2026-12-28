/**
 * Same-origin API proxy.
 *
 * The web app talks to its Worker API. Calling that Worker directly from the
 * browser means every request is cross-origin, and on some mobile networks the
 * workers.dev domain is not reachable at all (Egyptian ISPs in particular block
 * it), which shows up in the app as a failed request and in the demo entry as a
 * body that is not JSON.
 *
 * So the browser only ever talks to this site: /api/* is forwarded to the Worker
 * from Cloudflare's edge. Same origin means no preflight, no CORS, and no
 * dependency on the workers.dev hostname from the visitor's phone.
 */
const WORKER = 'https://driver-management.ahmed-taher-salah-1.workers.dev';

// The Worker answers 403 (Cloudflare error 1010) to clients that do not look
// like a browser, so the forwarded request carries a normal browser UA.
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

export async function onRequest(context) {
  const url = new URL(context.request.url);
  const target = WORKER + url.pathname + url.search;

  const headers = new Headers(context.request.headers);
  headers.set('user-agent', UA);
  headers.delete('host');
  headers.delete('origin');
  headers.delete('referer');

  const method = context.request.method;
  const init = { method, headers, redirect: 'manual' };
  if (method !== 'GET' && method !== 'HEAD') init.body = context.request.body;

  let upstream;
  try {
    upstream = await fetch(target, init);
  } catch (e) {
    return new Response(
      JSON.stringify({ error: 'upstream_unreachable', message: String((e && e.message) || e) }),
      { status: 502, headers: { 'content-type': 'application/json; charset=utf-8' } }
    );
  }

  const out = new Headers(upstream.headers);
  out.delete('access-control-allow-origin');
  out.delete('access-control-allow-headers');
  out.delete('access-control-allow-methods');
  out.delete('content-encoding');
  out.delete('content-length');
  return new Response(upstream.body, { status: upstream.status, headers: out });
}
