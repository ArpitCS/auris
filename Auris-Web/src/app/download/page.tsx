import type { Metadata } from "next";
import { Download } from "lucide-react";
import Image from "next/image";
import Link from "next/link";
import { ButtonLink } from "@/components/Buttons";
import { PageShell } from "@/components/Section";
import { hasDownload, site } from "@/content/site";

export const metadata: Metadata = {
  title: "Download",
  description: `Download ${site.name} for ${site.minOS} or later on ${site.chip}. Free.`,
};

const install = [
  {
    title: "Open the disk image",
    body: "Open the downloaded .dmg and drag Auris into your Applications folder.",
  },
  {
    title: "Open Auris",
    body: "Open it from Applications. macOS will say it can't verify the app. That's expected for now (see below). Click Done.",
  },
  {
    title: "Allow it once",
    body: "Open System Settings → Privacy & Security, scroll to the Security section, click Open Anyway next to Auris, then confirm with Open.",
  },
  {
    title: "Download the voice",
    body: `On first use Auris downloads its voice model (about ${site.modelDownloadMB} MB). After that it works offline.`,
  },
] as const;

export default function DownloadPage() {
  return (
    <PageShell title="Download Auris" lead="Free, with no account. Auris runs entirely on your Mac.">
      <div className="rise rounded-3xl border border-line bg-surface p-7 shadow-[var(--shadow)] sm:p-9" style={{ ["--d" as string]: 120 }}>
        <div className="flex flex-col gap-6 sm:flex-row sm:items-center">
          <Image src="/auris-icon.png" alt="" width={88} height={88} className="size-[88px] rounded-[22px] shadow-lg ring-1 ring-line" />
          <div className="flex-1">
            <h2 className="font-serif text-3xl tracking-tight">
              {site.name}
              <span className="ml-3 align-middle font-sans text-sm text-muted">
                {site.released ? `Version ${site.version}` : "Coming soon"}
              </span>
            </h2>
            <p className="mt-1 text-muted">
              {site.minOS} or later · {site.chip} · Free
            </p>
          </div>
          {hasDownload ? (
            <ButtonLink href="/api/download" plain>
              <Download className="size-[18px]" aria-hidden /> Download .dmg
            </ButtonLink>
          ) : (
            <span className="rounded-full border border-line-strong px-6 py-3 text-[15px] font-semibold text-muted">
              Not released yet
            </span>
          )}
        </div>

        {!hasDownload && (
          <p className="mt-6 rounded-2xl bg-accent/10 px-4 py-3 text-sm leading-relaxed text-text/80">
            The first release isn&apos;t published yet. Check back soon, or see what&apos;s planned in the{" "}
            <Link href="/changelog" className="font-semibold text-accent underline underline-offset-4">
              changelog
            </Link>
            .
          </p>
        )}
      </div>

      <h2 className="mt-20 font-serif text-3xl tracking-tight">Requirements</h2>
      <ul className="mt-6 grid gap-3 text-muted">
        <li className="rounded-2xl border border-line px-5 py-4">
          <strong className="text-text">{site.minOS}</strong> or later
        </li>
        <li className="rounded-2xl border border-line px-5 py-4">
          <strong className="text-text">{site.chip}</strong>. Intel Macs aren&apos;t supported.
        </li>
        <li className="rounded-2xl border border-line px-5 py-4">
          About <strong className="text-text">{site.modelDownloadMB} MB</strong> of free space for the voice model, plus room for your audio.
        </li>
      </ul>

      <h2 className="mt-20 font-serif text-3xl tracking-tight">Installing</h2>
      <ol className="mt-8 grid gap-7">
        {install.map((step, i) => (
          <li key={step.title} className="flex gap-5">
            <span className="grid size-9 shrink-0 place-items-center rounded-full bg-accent/10 font-serif text-lg italic text-accent">
              {i + 1}
            </span>
            <div>
              <h3 className="font-semibold">{step.title}</h3>
              <p className="mt-1 leading-relaxed text-muted">{step.body}</p>
            </div>
          </li>
        ))}
      </ol>

      <aside className="mt-12 rounded-2xl border border-line bg-surface p-6 text-sm leading-relaxed text-muted">
        <p className="font-semibold text-text">Why the warning?</p>
        <p className="mt-2">
          Auris is a free, independent app and hasn&apos;t been notarized by Apple yet, so macOS can&apos;t check it
          automatically. The app is{" "}
          {site.repoUrl ? (
            <a href={site.repoUrl} className="font-semibold text-accent underline underline-offset-4">
              open source
            </a>
          ) : (
            "open source"
          )}
          , so you can read exactly what it does. You only need to allow it once.
        </p>
      </aside>

      <p className="mt-10 text-sm text-muted">
        Need a hand? Visit{" "}
        <Link href="/support" className="font-semibold text-accent underline underline-offset-4">
          Support
        </Link>
        .
      </p>
    </PageShell>
  );
}
