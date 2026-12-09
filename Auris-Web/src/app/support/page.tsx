import type { Metadata } from "next";
import { Faq } from "@/components/Faq";
import { PageShell } from "@/components/Section";
import { site } from "@/content/site";
import { guides, troubleshooting } from "@/content/support";

export const metadata: Metadata = {
  title: "Support",
  description: `Guides, troubleshooting and contact details for ${site.name}.`,
};

export default function SupportPage() {
  return (
    <PageShell title="Support" lead="Short guides for the common tasks, and fixes for the common snags.">
      <h2 className="font-serif text-3xl tracking-tight">Guides</h2>
      <div className="mt-8 grid gap-5 sm:grid-cols-2">
        {guides.map((g) => (
          <section key={g.title} className="rounded-3xl border border-line bg-surface p-6 sm:p-7">
            <h3 className="font-serif text-xl tracking-tight">{g.title}</h3>
            <ol className="mt-4 grid list-decimal gap-3 pl-5 text-[15px] leading-relaxed text-muted marker:text-accent">
              {g.steps.map((s) => (
                <li key={s}>{s}</li>
              ))}
            </ol>
          </section>
        ))}
      </div>

      <h2 className="mt-20 font-serif text-3xl tracking-tight">Troubleshooting</h2>
      <div className="mt-6">
        <Faq items={troubleshooting} />
      </div>

      <h2 className="mt-20 font-serif text-3xl tracking-tight">Still stuck?</h2>
      <p className="mt-4 max-w-xl leading-relaxed text-muted">
        {site.repoUrl ? (
          <>
            Open an issue on{" "}
            <a href={`${site.repoUrl}/issues`} className="font-semibold text-accent underline underline-offset-4">
              GitHub
            </a>{" "}
            with your macOS version, what you expected and what happened. Screenshots help.
          </>
        ) : (
          "Contact details will be added here when the project goes public."
        )}
        {site.contactEmail && (
          <>
            {" "}
            You can also email{" "}
            <a href={`mailto:${site.contactEmail}`} className="font-semibold text-accent underline underline-offset-4">
              {site.contactEmail}
            </a>
            .
          </>
        )}
      </p>
    </PageShell>
  );
}
