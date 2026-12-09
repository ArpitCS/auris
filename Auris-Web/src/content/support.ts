export const guides = [
  {
    title: "Import a book",
    steps: [
      "Open New Project and choose your file. Auris fills in the title and author when the file includes them.",
      "Pick a binding colour, then create the folio. Chapters are detected automatically.",
      "Open the book and use Edit Chapters (the ⋯ menu) to rename, merge, split or delete chapters.",
    ],
  },
  {
    title: "Generate and listen",
    steps: [
      "Choose a narrator in Voices, or per book in Edit Details.",
      "Select Generate All Chapters, or generate a single chapter from its row.",
      "Progress shows in the toolbar. Click a finished chapter to play it, and use the mini player to control playback from anywhere.",
    ],
  },
  {
    title: "Fix pronunciations",
    steps: [
      "Open Settings → Pronunciation.",
      "Type the word as written and how it should sound, for example “Hermione” → “Her my oh nee”.",
      "Regenerate the chapter. New pronunciations apply to audio generated from then on.",
    ],
  },
  {
    title: "Export your audiobook",
    steps: [
      "Open the book's ⋯ menu and choose Export Audiobook.",
      "Choose .m4b for a single audiobook with chapters and cover, or .zip for one file per chapter.",
      "Pick where to save it. Only chapters you've generated are included.",
    ],
  },
] as const;

export const troubleshooting = [
  {
    q: "macOS won't open Auris",
    a: "Open System Settings → Privacy & Security, scroll to Security and click Open Anyway next to Auris. The button appears for about an hour after your first attempt to open the app.",
  },
  {
    q: "The voice model download fails or stalls",
    a: "Check your connection and try again from Settings → Voice Model. The download is about 340 MB. If it keeps failing, delete the model there and download it fresh.",
  },
  {
    q: "A chapter says “Generation failed”",
    a: "Open the generation sheet to read the error, then press Retry on that chapter. Make sure the voice model shows as Ready in Settings.",
  },
  {
    q: "Chapters are split in the wrong places",
    a: "Use Edit Chapters to merge or split them. For text files, chapters are found from headings such as “Chapter I”; EPUBs use the book's own table of contents.",
  },
  {
    q: "A name is pronounced wrong",
    a: "Add it to Settings → Pronunciation with a phonetic spelling, then regenerate the chapter.",
  },
  {
    q: "Where does Auris keep my files?",
    a: "In its own folder inside your Mac's Application Support. Settings → Storage shows the location and has a Show in Finder button.",
  },
] as const;
