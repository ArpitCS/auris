import { after, NextResponse, type NextRequest } from "next/server";
import { site } from "@/content/site";
import { isLikelyHuman, recordDownload } from "@/lib/downloads";

/**
 * The download button points here. We count the download server-side, then redirect to the file
 * (a GitHub Releases asset, set via the DOWNLOAD_URL environment variable).
 */
export function GET(request: NextRequest) {
  if (!site.downloadUrl) {
    return NextResponse.redirect(new URL("/download", request.url), 307);
  }

  if (isLikelyHuman(request.headers.get("user-agent"))) {
    const headers = request.headers;
    after(() => recordDownload(headers));
  }

  return NextResponse.redirect(site.downloadUrl, 302);
}
