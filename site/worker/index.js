// The site's only code on a server: it counts presses on the font pages, and hands everything else to the static files.
// assets/js/lib/count.js sends which font, and whether it was downloaded, its command copied, or its QR code shown.
// Nothing about who pressed is read or kept: no address, no browser, no identifier. docs/site.md says how to read the
// counts.

const EVENTS = new Set(["download", "copy", "qr"]);
const TOKEN = /^font-[a-z0-9][a-z0-9.+-]{0,99}$/;
const MOST = 25;

const status = (code) => new Response(null, { status: code, headers: { "Cache-Control": "no-store" } });

const count = async (request, env) => {
  if (request.method !== "POST") return status(405);
  // A browser says which site a request came from, and only this one's pages have reason to send any.
  if (request.headers.get("Origin") !== new URL(request.url).origin) return status(403);
  if (Number(request.headers.get("Content-Length") ?? Infinity) > 4000) return status(413);
  const sent = new URLSearchParams(await request.text());
  const event = sent.get("event");
  const fonts = new Set((sent.get("fonts") ?? "").split(","));
  if (!EVENTS.has(event) || fonts.size > MOST || ![...fonts].every((font) => TOKEN.test(font))) return status(400);
  for (const font of fonts) env.PRESSES.writeDataPoint({ indexes: [font], blobs: [event], doubles: [1] });
  return status(204);
};

export default {
  fetch: (request, env) =>
    new URL(request.url).pathname === "/count" ? count(request, env) : env.ASSETS.fetch(request),
};
