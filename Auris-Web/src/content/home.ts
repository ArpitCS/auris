export const features = [
  {
    id: "import",
    icon: "BookOpen",
    title: "Bring any book",
    body: "Drop in an EPUB, PDF or plain text file. Auris reads the table of contents to find chapters, and leaves out page numbers, front matter and boilerplate so you hear the story, not the scaffolding.",
  },
  {
    id: "voices",
    icon: "AudioLines",
    title: "27 natural voices",
    body: "American and British, male and female. Preview any voice before you commit, and pick a different narrator per book.",
  },
  {
    id: "pronounce",
    icon: "MessageSquareText",
    title: "Say it right",
    body: "Numbers, years, currency and titles are spoken the way a person would say them. Add your own pronunciations for names and unusual words.",
  },
  {
    id: "chapters",
    icon: "ListTree",
    title: "Edit chapters",
    body: "Rename, merge, split or delete chapters before you generate, so the audiobook is shaped exactly how you want it.",
  },
  {
    id: "export",
    icon: "PackageOpen",
    title: "Export anywhere",
    body: "Save one .m4b audiobook with chapter markers and cover art, or a folder of per-chapter files in a .zip.",
  },
  {
    id: "listen",
    icon: "Headphones",
    title: "Pick up where you left off",
    body: "A mini player follows you around the app, your place in every book is remembered, and your keyboard's media keys just work. Listen from 0.5× to 2×.",
  },
  {
    id: "background",
    icon: "Layers",
    title: "Works while you browse",
    body: "Generation runs in the background with live progress in the toolbar. Quit mid-book and Auris offers to carry on next time.",
  },
] as const;

export const steps = [
  {
    title: "Add a book",
    body: "Choose a file and Auris splits it into chapters. Review them, fix a title, merge or split as needed.",
  },
  {
    title: "Pick a voice",
    body: "Preview the narrators, then generate one chapter or the whole book. It all happens on your Mac.",
  },
  {
    title: "Listen or export",
    body: "Play right in Auris, or export an audiobook file to take with you.",
  },
] as const;

export const sampleText =
  "It is a truth universally acknowledged, that a single man in possession of a good fortune must be in want of a wife. However little known the feelings or views of such a man may be on his first entering a neighbourhood, this truth is so well fixed in the minds of the surrounding families, that he is considered the rightful property of some one or other of their daughters.";

export const samples = [
  { id: "af_heart", name: "Heart", detail: "American · Female", src: "/samples/af_heart.m4a" },
  { id: "bf_emma", name: "Emma", detail: "British · Female", src: "/samples/bf_emma.m4a" },
  { id: "bm_george", name: "George", detail: "British · Male", src: "/samples/bm_george.m4a" },
  { id: "am_michael", name: "Michael", detail: "American · Male", src: "/samples/am_michael.m4a" },
] as const;

export const faqs = [
  {
    q: "Is Auris really free?",
    a: "Yes. Auris is free to download and use. There is no account, subscription or usage limit.",
  },
  {
    q: "Does it need an internet connection?",
    a: "Only once. The first time you generate audio, Auris downloads its voice model (about 340 MB). After that everything runs offline, and your books never leave your Mac.",
  },
  {
    q: "Which Macs does it run on?",
    a: "Macs with Apple Silicon (M1 or later) running macOS 14 Sonoma or newer. Intel Macs aren't supported because the voice model relies on Apple's MLX framework.",
  },
  {
    q: "What can I import?",
    a: "EPUB, PDF and plain text. PDFs need selectable text; scanned pages without text aren't read, because Auris doesn't do OCR.",
  },
  {
    q: "Which languages are supported?",
    a: "English for now, with American and British voices.",
  },
  {
    q: "How long does it take to generate a book?",
    a: "It depends on your Mac. In our tests on an M4 Mac, a chapter rendered roughly six times faster than real time, so a five-minute chapter took under a minute.",
  },
  {
    q: "Why does macOS say it can't verify Auris?",
    a: "Auris is a free, independent app and isn't notarized by Apple yet, so macOS shows a warning the first time you open it. It's a one-time step: open System Settings → Privacy & Security and click Open Anyway. The Download page walks through it.",
  },
  {
    q: "How do I listen on my phone?",
    a: "Export your book as an .m4b, a standard audiobook file with chapter markers and cover art, then open it in Apple Books or your favourite audiobook player.",
  },
] as const;
