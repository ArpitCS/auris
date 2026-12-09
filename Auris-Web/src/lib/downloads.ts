import { track } from "@vercel/analytics/server";
import { site } from "@/content/site";

const BOT = /bot|crawl|spider|slurp|preview|facebookexternalhit|curl|wget|python-requests|headless|monitor|uptime/i;

/** True when the request looks like a person's browser rather than a crawler or link unfurler. */
export function isLikelyHuman(userAgent: string | null): boolean {
  return Boolean(userAgent) && !BOT.test(userAgent ?? "");
}

/**
 * Records one download. Server-side so it works with ad-blockers and without JavaScript.
 * No IP address or other personal data is stored: only time, version and country.
 *
 * Counts show up in the Vercel project logs (search for `"event":"download"`).
 * `track` also sends a custom event, which Vercel only keeps on paid plans, so it is best-effort.
 * To keep a durable total on a free plan, swap this for a counter in Vercel KV / Upstash Redis.
 */
export async function recordDownload(headers: Headers): Promise<void> {
  const country = headers.get("x-vercel-ip-country") ?? "unknown";
  console.log(
    JSON.stringify({ event: "download", version: site.version, country, at: new Date().toISOString() }),
  );
  try {
    await track("download", { version: site.version, country });
  } catch {
    // Analytics must never break a download.
  }
}
