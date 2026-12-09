import { ArrowRight, Download, Lock, WifiOff } from "lucide-react";
import Image from "next/image";
import { AppShot } from "@/components/AppShot";
import { ButtonLink } from "@/components/Buttons";
import { Faq } from "@/components/Faq";
import { FeatureIcon } from "@/components/FeatureIcon";
import { Reveal } from "@/components/Reveal";
import { SamplePlayer } from "@/components/SamplePlayer";
import { Section } from "@/components/Section";
import { faqs, features, sampleText, samples, steps } from "@/content/home";
import { site } from "@/content/site";
import { cn } from "@/lib/cn";

const jsonLd = {
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  name: site.name,
  description: site.description,
  applicationCategory: "MultimediaApplication",
  operatingSystem: "macOS 14 or later",
  offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
  author: { "@type": "Person", name: site.author },
};

export default function Home() {
  return (
    <>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd).replace(/</g, "\\u003c") }}
      />

      {/* ───────── Hero ───────── */}
      <section className="relative overflow-hidden">
        <div
          aria-hidden
          className="glow pointer-events-none absolute left-1/2 top-24 h-[520px] w-[920px] -translate-x-1/2 rounded-full blur-3xl"
          style={{ background: "radial-gradient(closest-side, var(--glow), transparent)" }}
        />

        <div className="relative mx-auto max-w-6xl px-5 pb-6 pt-32 text-center sm:px-8 sm:pt-40">
          <p
            className="rise mx-auto inline-flex items-center gap-2 rounded-full border border-line bg-surface/60 px-4 py-1.5 text-[13px] text-muted backdrop-blur"
            style={{ ["--d" as string]: 0 }}
          >
            <span className="size-1.5 rounded-full bg-accent" aria-hidden />
            Free · Runs entirely on your Mac
          </p>

          <h1
            className="rise mx-auto mt-7 max-w-4xl font-serif text-[2.9rem] leading-[1.02] tracking-tight sm:text-7xl lg:text-[5.4rem]"
            style={{ ["--d" as string]: 90 }}
          >
            Turn any book into an audiobook,{" "}
            <span className="italic text-accent">on your Mac.</span>
          </h1>

          <p
            className="rise mx-auto mt-7 max-w-2xl text-lg leading-relaxed text-muted sm:text-xl"
            style={{ ["--d" as string]: 180 }}
          >
            Auris narrates EPUB, PDF and text files with a natural voice that never leaves your device. No
            account, no subscription, no uploads.
          </p>

          <div
            className="rise mt-10 flex flex-col items-center justify-center gap-3 sm:flex-row"
            style={{ ["--d" as string]: 270 }}
          >
            <ButtonLink href="/download">
              <Download className="size-[18px]" aria-hidden /> Download for macOS
            </ButtonLink>
            <ButtonLink href="#samples" variant="secondary">
              Hear a sample <ArrowRight className="size-4" aria-hidden />
            </ButtonLink>
          </div>

          <p className="rise mt-5 text-[13px] text-muted" style={{ ["--d" as string]: 340 }}>
            {site.minOS} or later · {site.chip}
          </p>
        </div>

        <div
          className="rise relative mx-auto mt-14 max-w-5xl px-5 sm:px-8 [mask-image:linear-gradient(to_bottom,black_72%,transparent)]"
          style={{ ["--d" as string]: 420 }}
        >
          <AppShot
            src="/screenshots/reader-dark.webp"
            lightSrc="/screenshots/reader-light.webp"
            alt="The Auris reader showing Pride and Prejudice with a list of chapters and an audio player"
            priority
          />
        </div>
      </section>

      {/* ───────── Features ───────── */}
      <Section
        id="features"
        eyebrow="What it does"
        title={
          <>
            Everything a book needs to <span className="italic text-accent">find its voice.</span>
          </>
        }
        lead="Auris handles the fiddly parts (chapters, numbers, names) so the result sounds like a proper audiobook."
      >
        <div className="grid gap-4 lg:grid-cols-6">
          {features.map((f, i) => {
            const span =
              i === 0 ? "lg:col-span-4" : i >= 5 ? "lg:col-span-3" : "lg:col-span-2";
            return (
              <Reveal key={f.id} delay={(i % 3) * 80} className={cn("flex", span)}>
                <article className="group relative flex w-full flex-col overflow-hidden rounded-3xl border border-line bg-surface p-7 transition-all duration-300 hover:-translate-y-1 hover:border-line-strong hover:shadow-[var(--shadow)] sm:p-8">
                  <span className="grid size-11 place-items-center rounded-2xl bg-accent/10 text-accent">
                    <FeatureIcon name={f.icon} className="size-5" />
                  </span>
                  <h3 className="mt-6 font-serif text-2xl tracking-tight">{f.title}</h3>
                  <p className="mt-3 leading-relaxed text-muted">{f.body}</p>

                  {i === 0 && (
                    <div className="relative mt-8 -mb-8 -mr-8 hidden h-60 overflow-hidden rounded-tl-2xl border-l border-t border-line-strong sm:block">
                      {(["dark", "light"] as const).map((t) => (
                        <Image
                          key={t}
                          src={`/screenshots/new-project-${t}.webp`}
                          alt="Creating a new project in Auris with a live book cover preview"
                          width={2000}
                          height={1289}
                          sizes="(min-width: 1152px) 640px, 90vw"
                          className={t === "dark" ? "hidden h-auto w-full dark:block" : "h-auto w-full dark:hidden"}
                        />
                      ))}
                    </div>
                  )}

                  {f.id === "voices" && (
                    <ul className="mt-auto flex flex-wrap gap-2 pt-8" aria-label="Some of the available voices">
                      {["Heart", "Bella", "Nicole", "Adam", "Michael", "Emma", "Isabella", "George", "Daniel", "Lewis"].map((v) => (
                        <li key={v} className="rounded-full border border-line-strong px-3 py-1 text-[13px] text-muted">
                          {v}
                        </li>
                      ))}
                    </ul>
                  )}
                </article>
              </Reveal>
            );
          })}
        </div>
      </Section>

      {/* ───────── Samples ───────── */}
      <Section
        id="samples"
        eyebrow="Listen"
        title={
          <>
            Natural voices, <span className="italic text-accent">generated on a Mac.</span>
          </>
        }
        lead="These clips were rendered by Auris itself, the same way your books will be. Pick a narrator and press play."
        className="bg-bg-soft/0"
      >
        <Reveal>
          <SamplePlayer samples={samples} text={sampleText} />
        </Reveal>
      </Section>

      {/* ───────── How it works ───────── */}
      <Section
        eyebrow="How it works"
        title={
          <>
            From file to audiobook in <span className="italic text-accent">three steps.</span>
          </>
        }
      >
        <ol className="grid gap-10 md:grid-cols-3 md:gap-8">
          {steps.map((s, i) => (
            <Reveal key={s.title} delay={i * 100}>
              <li className="list-none">
                <span className="font-serif text-6xl italic leading-none text-accent/40">{i + 1}</span>
                <h3 className="mt-4 font-serif text-2xl tracking-tight">{s.title}</h3>
                <p className="mt-3 leading-relaxed text-muted">{s.body}</p>
              </li>
            </Reveal>
          ))}
        </ol>

        <Reveal className="mx-auto mt-16 max-w-5xl">
          <AppShot
            src="/screenshots/library-dark.webp"
            lightSrc="/screenshots/library-light.webp"
            alt="The Auris library with book covers and reading progress"
          />
        </Reveal>
      </Section>

      {/* ───────── Privacy ───────── */}
      <section id="privacy" className="mx-auto max-w-6xl px-5 py-12 sm:px-8 sm:py-16">
        <Reveal>
          <div className="relative overflow-hidden rounded-[2rem] border border-line bg-surface p-8 sm:p-14">
            <div
              aria-hidden
              className="pointer-events-none absolute -right-24 -top-24 size-80 rounded-full blur-3xl"
              style={{ background: "radial-gradient(closest-side, var(--glow), transparent)" }}
            />
            <div className="relative grid gap-10 md:grid-cols-[1.2fr_1fr] md:items-center">
              <div>
                <p className="mb-4 text-xs font-semibold uppercase tracking-[0.22em] text-accent">Private by design</p>
                <h2 className="font-serif text-4xl leading-[1.08] tracking-tight sm:text-5xl">
                  Your library never <span className="italic text-accent">leaves your Mac.</span>
                </h2>
                <p className="mt-5 max-w-xl text-lg leading-relaxed text-muted">
                  The voice model runs on your device. Your books and the audio made from them aren&apos;t uploaded
                  anywhere, and the app has no account and no analytics.
                </p>
              </div>
              <ul className="grid gap-5">
                {[
                  { icon: Lock, t: "Nothing is uploaded", d: "Text and audio are processed locally." },
                  {
                    icon: WifiOff,
                    t: "Offline after setup",
                    d: `One ${site.modelDownloadMB} MB model download the first time, then no internet needed.`,
                  },
                ].map(({ icon: Icon, t, d }) => (
                  <li key={t} className="flex gap-4">
                    <span className="grid size-10 shrink-0 place-items-center rounded-xl bg-accent/10 text-accent">
                      <Icon className="size-[18px]" aria-hidden />
                    </span>
                    <span>
                      <span className="block font-semibold">{t}</span>
                      <span className="block text-sm leading-relaxed text-muted">{d}</span>
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </Reveal>
      </section>

      {/* ───────── FAQ ───────── */}
      <Section id="faq" eyebrow="Questions" title="Good to know.">
        <Reveal className="max-w-3xl">
          <Faq items={faqs} />
        </Reveal>
      </Section>

      {/* ───────── Final CTA ───────── */}
      <section className="mx-auto max-w-6xl px-5 pb-24 sm:px-8 sm:pb-32">
        <Reveal>
          <div className="relative overflow-hidden rounded-[2rem] bg-[#7f1d1d] px-8 py-16 text-center text-white sm:py-20">
            <Image
              src="/auris-icon.png"
              alt=""
              width={72}
              height={72}
              className="mx-auto size-[72px] rounded-[18px] shadow-2xl ring-1 ring-white/20"
            />
            <h2 className="mx-auto mt-8 max-w-2xl font-serif text-4xl leading-[1.1] tracking-tight sm:text-5xl">
              Give your next book <span className="italic">a voice.</span>
            </h2>
            <p className="mx-auto mt-4 max-w-md text-white/80">
              Free for {site.minOS} or later on {site.chip}.
            </p>
            <a
              href="/download"
              className="mt-9 inline-flex items-center gap-2 rounded-full bg-white px-7 py-3.5 text-[15px] font-semibold text-[#7f1d1d] transition-all hover:-translate-y-0.5 hover:shadow-xl active:scale-[0.98]"
            >
              <Download className="size-[18px]" aria-hidden /> Download Auris
            </a>
          </div>
        </Reveal>
      </section>
    </>
  );
}
