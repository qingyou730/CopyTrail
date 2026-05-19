# CopyTrail Website

Static marketing and download page for CopyTrail, deployed with Cloudflare Workers Static Assets.

## Local preview

```bash
cd site
npm install
npm run dev
```

## Deploy

```bash
cd site
npm install
npx wrangler login
npm run deploy
```

The Worker serves `public/` as static assets and dynamically generates `robots.txt`, `sitemap.xml`, and absolute canonical URLs from the active domain.
