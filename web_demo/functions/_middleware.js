/**
 * The one header the static host will not let `_headers` set on the document.
 *
 * Cloudflare Pages serves the site root from its own asset path, and `_headers`
 * rules do not reach it: `/` keeps `cache-control: public, max-age=0,
 * must-revalidate` no matter what the file says. That is "revalidate before
 * use", which is safe but weaker than what this page needs: index.html is the
 * map of which hashed bundle to load, and a phone that keeps an old copy runs
 * old code against the new API with no visible error.
 *
 * So the document is marked no-store here, in the response path, and the hashed
 * files keep their immutable rule from `_headers`.
 */
export async function onRequest(context) {
  const response = await context.next();
  const contentType = response.headers.get('content-type') ?? '';
  if (!contentType.includes('text/html')) return response;

  const headers = new Headers(response.headers);
  headers.set('cache-control', 'no-store');
  return new Response(response.body, { status: response.status, headers });
}
