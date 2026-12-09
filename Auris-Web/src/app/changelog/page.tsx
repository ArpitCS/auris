import type { Metadata } from "next";
import { PageShell } from "@/components/Section";
import { releases } from "@/content/changelog";

export const metadata: Metadata = {
  title: "Changelog",
  description: "What's new in each version of Auris.",
};

export default function ChangelogPage() {
  return (
    <PageShell title="Changelog" lead="What's new in each version of Auris.">
      <ol className="grid gap-12">
        {releases.map((r) => (
          <li key={r.version} className="grid gap-4 sm:grid-cols-[140px_1fr] sm:gap-10">
            <div>
              <p className="font-serif text-3xl tracking-tight">{r.version}</p>
              <p className="mt-1 text-sm text-muted">{r.date}</p>
            </div>
            <ul className="grid gap-3 border-l border-line pl-6 text-muted">
              {r.notes.map((n) => (
                <li key={n} className="leading-relaxed">
                  {n}
                </li>
              ))}
            </ul>
          </li>
        ))}
      </ol>
    </PageShell>
  );
}
