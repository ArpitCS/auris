import { ButtonLink } from "@/components/Buttons";

export default function NotFound() {
  return (
    <div className="mx-auto max-w-xl px-5 py-44 text-center sm:px-8">
      <p className="font-serif text-7xl italic text-accent">404</p>
      <h1 className="mt-4 font-serif text-3xl tracking-tight">This page has gone off the record.</h1>
      <p className="mt-3 text-muted">The page you&apos;re looking for doesn&apos;t exist or has moved.</p>
      <ButtonLink href="/" className="mt-8">
        Back home
      </ButtonLink>
    </div>
  );
}
