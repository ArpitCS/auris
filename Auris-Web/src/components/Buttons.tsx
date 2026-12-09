import Link from "next/link";
import type { ReactNode } from "react";
import { cn } from "@/lib/cn";

const base =
  "inline-flex items-center justify-center gap-2 rounded-full px-6 py-3 text-[15px] font-semibold transition-all duration-200 active:scale-[0.98]";

const variants = {
  primary:
    "bg-accent-solid text-white shadow-[0_8px_24px_-10px_var(--glow)] hover:-translate-y-0.5 hover:shadow-[0_14px_30px_-10px_var(--glow)] hover:brightness-110",
  secondary:
    "border border-line-strong bg-surface/60 text-text hover:-translate-y-0.5 hover:bg-surface",
  quiet: "text-muted hover:text-text",
} as const;

type Props = {
  href: string;
  children: ReactNode;
  variant?: keyof typeof variants;
  className?: string;
  /** Plain <a> instead of next/link: use for files and API routes so they are never prefetched. */
  plain?: boolean;
};

export function ButtonLink({ href, children, variant = "primary", className, plain }: Props) {
  const classes = cn(base, variants[variant], className);
  if (plain) {
    return (
      <a href={href} className={classes}>
        {children}
      </a>
    );
  }
  return (
    <Link href={href} className={classes}>
      {children}
    </Link>
  );
}
