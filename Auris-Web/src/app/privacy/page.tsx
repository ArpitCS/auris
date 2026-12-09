import type { Metadata } from "next";
import { PageShell } from "@/components/Section";
import { site } from "@/content/site";

export const metadata: Metadata = {
  title: "Privacy",
  description: `How ${site.name} and this website handle your data.`,
};

const sections = [
  {
    title: "The app",
    body: [
      `${site.name} runs on your Mac. Your books, text and generated audio stay on your device. The app has no accounts and sends no analytics.`,
      `The only network use is a one-time download of the voice model (about ${site.modelDownloadMB} MB) the first time you generate audio, fetched from the model's public host. After that, ${site.name} works offline.`,
    ],
  },
  {
    title: "This website",
    body: [
      "The site uses Vercel Web Analytics to count page views. It doesn't use cookies and doesn't track you across other sites.",
      "When you press Download, the server records that a download happened (the time, the version and a rough country) so we can see how many people use the app. It doesn't store your IP address or any personal details.",
    ],
  },
  {
    title: "Contact",
    body: [
      site.repoUrl
        ? `Questions about privacy? Open an issue at ${site.repoUrl}/issues.`
        : "Questions about privacy? Contact details will be listed here when the project goes public.",
    ],
  },
] as const;

export default function PrivacyPage() {
  return (
    <PageShell title="Privacy" lead="Short version: your books stay on your Mac.">
      <div className="grid gap-12">
        {sections.map((s) => (
          <section key={s.title}>
            <h2 className="font-serif text-2xl tracking-tight">{s.title}</h2>
            <div className="mt-4 grid gap-4 leading-relaxed text-muted">
              {s.body.map((p) => (
                <p key={p}>{p}</p>
              ))}
            </div>
          </section>
        ))}
      </div>
    </PageShell>
  );
}
