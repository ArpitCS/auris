/**
 * Single source of truth for facts that appear in several places.
 * Anything marked TODO is not known yet — never invent it.
 */
export const site = {
  name: "Auris",
  tagline: "The Scholarly Atelier",
  headline: "Turn any book into an audiobook, on your Mac.",
  description:
    "Auris narrates EPUB, PDF and text files with a natural voice that runs entirely on your Mac. Free, private, and no account needed.",
  author: "Arpit Garg",

  // Release facts. Update with each release.
  version: "1.0.0",
  released: false, // flip to true when the first DMG is published
  minOS: "macOS 14 Sonoma",
  chip: "Apple Silicon (M1 or later)",
  modelDownloadMB: 340,

  // Links. Set via env on Vercel once the repo is public / the DMG is uploaded.
  repoUrl: process.env.NEXT_PUBLIC_REPO_URL ?? "",
  downloadUrl: process.env.DOWNLOAD_URL ?? "",
  contactEmail: process.env.NEXT_PUBLIC_CONTACT_EMAIL ?? "", // TODO

  url: process.env.VERCEL_PROJECT_PRODUCTION_URL
    ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}`
    : (process.env.NEXT_PUBLIC_SITE_URL ?? "http://localhost:3000"),
} as const;

export const hasDownload = Boolean(site.downloadUrl);
export const nav = [
  { href: "/#features", label: "Features" },
  { href: "/#samples", label: "Voices" },
  { href: "/support", label: "Support" },
  { href: "/changelog", label: "Changelog" },
] as const;
