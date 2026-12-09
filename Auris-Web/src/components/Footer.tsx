import Image from "next/image";
import Link from "next/link";
import { site } from "@/content/site";

const links = [
  { href: "/download", label: "Download" },
  { href: "/support", label: "Support" },
  { href: "/changelog", label: "Changelog" },
  { href: "/privacy", label: "Privacy" },
] as const;

export function Footer() {
  return (
    <footer className="border-t border-line">
      <div className="mx-auto flex max-w-6xl flex-col gap-8 px-5 py-12 sm:px-8 md:flex-row md:items-start md:justify-between">
        <div className="max-w-xs">
          <div className="flex items-center gap-2.5">
            <Image src="/auris-icon.png" alt="" width={28} height={28} className="size-7 rounded-[8px]" />
            <span className="font-serif text-2xl italic text-accent">{site.name}</span>
          </div>
          <p className="mt-3 text-sm leading-relaxed text-muted">
            {site.tagline}. Audiobooks from your own books, made privately on your Mac.
          </p>
        </div>

        <nav aria-label="Footer" className="flex flex-wrap gap-x-8 gap-y-3 text-sm">
          {links.map((l) => (
            <Link key={l.href} href={l.href} className="text-muted transition-colors hover:text-text">
              {l.label}
            </Link>
          ))}
          {site.repoUrl && (
            <a
              href={site.repoUrl}
              className="text-muted transition-colors hover:text-text"
              target="_blank"
              rel="noreferrer"
            >
              Source code
            </a>
          )}
        </nav>
      </div>
      <div className="border-t border-line">
        <p className="mx-auto max-w-6xl px-5 py-5 text-xs text-muted sm:px-8">
          Made by {site.author}. Auris is free. Not affiliated with Apple.
        </p>
      </div>
    </footer>
  );
}
