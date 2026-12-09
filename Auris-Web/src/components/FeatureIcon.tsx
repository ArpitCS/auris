import {
  AudioLines,
  BookOpen,
  Headphones,
  Layers,
  ListTree,
  MessageSquareText,
  PackageOpen,
  type LucideIcon,
} from "lucide-react";

const icons: Record<string, LucideIcon> = {
  AudioLines,
  BookOpen,
  Headphones,
  Layers,
  ListTree,
  MessageSquareText,
  PackageOpen,
};

export function FeatureIcon({ name, className }: { name: string; className?: string }) {
  const Icon = icons[name] ?? BookOpen;
  return <Icon className={className} aria-hidden strokeWidth={1.6} />;
}
