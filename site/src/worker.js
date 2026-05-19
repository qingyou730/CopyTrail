const SITE_PLACEHOLDER = "__SITE_URL__";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const siteUrl = url.origin;

    if (url.pathname === "/robots.txt") {
      return textResponse(`User-agent: *\nAllow: /\nSitemap: ${siteUrl}/sitemap.xml\n`, "text/plain; charset=utf-8");
    }

    if (url.pathname === "/sitemap.xml") {
      const today = new Date().toISOString().slice(0, 10);
      return textResponse(
        `<?xml version="1.0" encoding="UTF-8"?>\n` +
          `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n` +
          `  <url>\n` +
          `    <loc>${siteUrl}/</loc>\n` +
          `    <lastmod>${today}</lastmod>\n` +
          `    <changefreq>weekly</changefreq>\n` +
          `    <priority>1.0</priority>\n` +
          `  </url>\n` +
          `</urlset>\n`,
        "application/xml; charset=utf-8"
      );
    }

    const response = await env.ASSETS.fetch(request);
    const headers = new Headers(response.headers);
    applySecurityHeaders(headers);

    const contentType = headers.get("content-type") || "";
    if (contentType.includes("text/html")) {
      headers.set("cache-control", "public, max-age=300");
      const html = (await response.text()).replaceAll(SITE_PLACEHOLDER, siteUrl);
      return new Response(html, {
        status: response.status,
        statusText: response.statusText,
        headers
      });
    }

    if (url.pathname.startsWith("/assets/")) {
      headers.set("cache-control", "public, max-age=31536000, immutable");
    }

    if (url.pathname.startsWith("/downloads/")) {
      headers.set("cache-control", "public, max-age=86400");
      if (url.pathname.endsWith(".dmg")) {
        headers.set("content-type", "application/x-apple-diskimage");
      }
      if (url.pathname.endsWith(".exe")) {
        headers.set("content-type", "application/vnd.microsoft.portable-executable");
      }
    }

    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers
    });
  }
};

function textResponse(body, contentType) {
  const headers = new Headers({ "content-type": contentType });
  applySecurityHeaders(headers);
  headers.set("cache-control", "public, max-age=300");
  return new Response(body, { headers });
}

function applySecurityHeaders(headers) {
  headers.set("x-content-type-options", "nosniff");
  headers.set("referrer-policy", "strict-origin-when-cross-origin");
  headers.set("x-frame-options", "DENY");
  headers.set("permissions-policy", "camera=(), microphone=(), geolocation=()");
}
