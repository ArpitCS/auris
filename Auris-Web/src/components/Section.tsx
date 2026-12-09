import type { ReactNode } from "react";
import { cn } from "@/lib/cn";
import { Reveal } from "@/components/Reveal";

export function Section({
  id,
  eyebrow,
  title,
  lead,
  children,
  className,
}: {
  id?: string;
  eyebrow?: string;
  title: ReactNode;
  lead?: string;
  children: ReactNode;
  className?: string;
}) {
  return (
    <section id={id} className={cn("mx-auto max-w-6xl px-5 py-20 sm:px-8 sm:py-28", className)}>
      <Reveal className="mb-12 max-w-2xl sm:mb-16">
        {eyebrow && (
          <p className="mb-4 text-xs font-semibold uppercase tracking-[0.22em] text-accent">{eyebrow}</p>
        )}
        <h2 className="font-serif text-4xl leading-[1.08] tracking-tight sm:text-5xl">{title}</h2>
        {lead && <p className="mt-5 text-lg leading-relaxed text-muted">{lead}</p>}
      </Reveal>
      {children}
    </section>
  );
}

/** Narrow page wrapper for the text-led pages (download, support, changelog, privacy). */
export function PageShell({
  title,
  lead,
  children,
}: {
  title: string;
  lead?: string;
  children: ReactNode;
}) {
  return (
    <div className="mx-auto max-w-3xl px-5 pb-24 pt-32 sm:px-8 sm:pt-40">
      <h1 className="rise font-serif text-5xl leading-[1.05] tracking-tight sm:text-6xl">{title}</h1>
      {lead && (
        <p className="rise mt-5 text-lg leading-relaxed text-muted" style={{ ["--d" as string]: 80 }}>
          {lead}
        </p>
      )}
      <div className="mt-14">{children}</div>
    </div>
  );
}
