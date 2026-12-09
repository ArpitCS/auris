import Image from "next/image";
import { cn } from "@/lib/cn";

/** A screenshot clipped to the macOS window radius, on a quiet border. */
export function AppShot({
  src,
  lightSrc,
  alt,
  priority,
  className,
  sizes = "(min-width: 1152px) 1100px, 100vw",
}: {
  /** Dark-theme image, or the only image when `lightSrc` is omitted. */
  src: string;
  /** Light-theme image; shown instead of `src` when the light theme is active. */
  lightSrc?: string;
  alt: string;
  priority?: boolean;
  className?: string;
  sizes?: string;
}) {
  return (
    <div
      className={cn(
        "overflow-hidden rounded-[14px] border border-line-strong bg-surface shadow-[var(--shadow)]",
        className,
      )}
    >
      <Image
        src={src}
        alt={alt}
        width={2000}
        height={1289}
        priority={priority}
        sizes={sizes}
        className={cn("h-auto w-full", lightSrc && "hidden dark:block")}
      />
      {lightSrc && (
        <Image
          src={lightSrc}
          alt={alt}
          width={2000}
          height={1289}
          priority={priority}
          sizes={sizes}
          className="h-auto w-full dark:hidden"
        />
      )}
    </div>
  );
}
