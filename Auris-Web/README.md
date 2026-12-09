# Auris website

Marketing, download and support site for the Auris macOS app. Next.js (App Router), TypeScript, Tailwind v4, deployed on Vercel.

```bash
pnpm install
pnpm dev          # http://localhost:3000
pnpm lint && pnpm exec tsc --noEmit && pnpm build
```

## Where things live

| What | Where |
| --- | --- |
| Facts used in many places (version, requirements, links) | `src/content/site.ts` |
| Home copy, FAQ, audio samples | `src/content/home.ts` |
| Support guides / troubleshooting | `src/content/support.ts` |
| Release notes | `src/content/changelog.ts` |
| Design tokens (mirror the app's `AurisColors`) | `src/app/globals.css` |
| Download counting + redirect | `src/app/api/download/route.ts`, `src/lib/downloads.ts` |

## Shipping a release

1. Build, sign and notarize/package the `.dmg`, then upload it to GitHub Releases.
2. On Vercel set `DOWNLOAD_URL` to the asset URL (use `.../releases/latest/download/Auris.dmg` so it never goes stale) and `NEXT_PUBLIC_REPO_URL`.
3. In `site.ts` set `released: true` and bump `version`; add an entry to `changelog.ts`. Redeploy.

## Analytics

- **Page views:** Vercel Web Analytics (`<Analytics />` in the layout). No cookies.
- **Downloads:** every CTA goes to `/download`; its button hits `/api/download`, which counts the download **server-side** (works with ad-blockers), filters obvious bots, then redirects to `DOWNLOAD_URL`. Each human download writes one JSON line to the Vercel runtime logs (`"event":"download"`) and sends a `download` custom event, which Vercel only retains on paid plans. For a durable count on the free plan, add a counter (Vercel KV / Upstash) in `recordDownload`.
- Funnel to watch: `/` → `/download` → `download` events.

## Before launch

- All screenshots are themed `*-dark.webp` / `*-light.webp` pairs (2000×1289, cropped to the window).
- Fill the TODOs: `NEXT_PUBLIC_REPO_URL`, contact email, real version/date.
- Set the real domain in Vercel, then confirm the sitemap and OG image.
- Voice samples in `public/samples/` were rendered by Auris (Pride and Prejudice, public domain).
