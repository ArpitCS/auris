# CLAUDE.md

## Project
Auris: a native macOS app (SwiftUI) that turns books (.txt, .epub, .pdf) into audiobooks, fully on-device. The user imports a book ("folio"), the app splits it into chapters, narrates each chapter with the Kokoro TTS model (preset voices), plays them in a reader, and exports to zip or m4b.

Status: **mid-rewrite on branch `kokoro-migration` (uncommitted).** The speech pipeline was rebuilt around Kokoro and verified headlessly (download, install verification, chunked render, cancel). The migrated app has **not yet been run through the GUI**. Remaining work is listed under "Open issues".

Bundle ID `com.arpit.Auris`. macOS deployment target 14.0 (MLX needs Apple Silicon; not runtime-tested on 14 yet). Swift 5 language mode, **default main-actor isolation is on**: pure helper types must be marked `nonisolated` (see `SpeechChunker`, `KokoroModelStore`). No tests exist yet.

## Decisions (agreed with Arpit)
- **No voice cloning in v1.** Preset Kokoro voices only. Cloning may return later as an optional "Custom Voice" download (candidate: Qwen3-TTS via mlx-audio-swift).
- **Engine: Kokoro-82M** (Apache-2.0) via `Blaizzy/mlx-audio-swift` 0.2.2 (MIT), pinned to an exact version. F5-TTS is gone (non-commercial weight licence).
- **No quantization setting.** Spike showed 4/8-bit vs full precision gives no speed, memory or size benefit for an 82M model, and they sound the same. Ship one variant: `mlx-community/Kokoro-82M-bf16` (~341 MB incl. voices).
- Output audio is **AAC `.m4a`, 24 kHz mono, 64 kbps** (~8 KB/s; 5 min is ~2.5 MB vs ~29 MB as WAV).
- Ask before adding or upgrading dependencies.

## Commands
Run from the repo root (the folder containing `Auris.xcodeproj`):
- Build: `xcodebuild -project Auris.xcodeproj -scheme Auris -destination 'platform=macOS' build`
- Run: Xcode ⌘R. The app is sandboxed, so its container is `~/Library/Containers/com.arpit.Auris/Data/`.
- Logs: `os.Logger`, subsystem `com.arpit.Auris`, categories `ModelStore`, `TTSEngine`, `KokoroEngine`, `GenerationQueue`. Stream with `log stream --predicate 'subsystem == "com.arpit.Auris"'`. The mlx-audio library itself `print`s "Using cached model" per chunk (console noise, harmless).
- Wipe state: delete `~/Library/Containers/com.arpit.Auris/Data/Library/Application Support/Auris/` (library, audio, models). Reset onboarding: `defaults delete com.arpit.Auris auris.hasSeenModelDownloadOnboarding`.
- Dependency source is in `~/Library/Developer/Xcode/DerivedData/Auris-*/SourcePackages/checkouts/`.

## Architecture
```
Auris/
  AurisApp.swift             # entry; shows ModelDownloadView until model installed or skipped
  Models/                    # Audiobook (voiceID? override), Chapter, AppSettings (voiceID), ToastMessage; immutable Codable structs
  Services/
    TTSEngine.swift          # @MainActor ObservableObject facade: install state, download+load, generateAudio, previewURL, deleteModel
    TTS/KokoroModelStore.swift  # downloads from huggingface.co with byte progress, verifies sizes, writes install.json; nonisolated
    TTS/KokoroEngine.swift   # actor: loads KokoroModel, renders chunked text to a temp .m4a, then atomically moves it into place
    TTS/SpeechNormalizer.swift  # runs before chunking: user pronunciations, titles/abbreviations (Mr. -> Mister), numbers, years, currency, %, ordinals, times, symbols
    PronunciationStore.swift    # UserDefaults-backed word -> spoken dictionary (edited in Settings > Pronunciation)
    ChapterEditing.swift        # pure rename/delete/merge/split ops; ChapterEditorView (reader menu > Edit Chapters) applies them and deletes stale audio
    PlaybackProgressStore.swift # per-book chapter + seconds in UserDefaults; reader saves every 5 s/pause/disappear, restores paused (rewound 3 s)
    GenerationQueue persists pending jobs to Application Support/Auris/generation-queue.json; on launch AppShell offers Resume/Discard; stray `.UUID.m4a` temp files are purged
    TTS/SpeechChunker.swift  # paragraphs -> sentences -> <=350-char chunks; 0.25 s / 0.7 s pauses; cleans hyphenation and whitespace
    TTS/KokoroVoice.swift    # 27 English preset voices (American + British); default af_heart
    GenerationQueue.swift    # serial queue; cancel removes jobs, failures keep errorMessage + toast; run IDs guard shared state
    DataStore.swift          # library.json (audiobooks + settings), atomic writes
    Persistence.swift        # Application Support/Auris/{library.json, AudioCache/, Models/}
    BookImporter.swift       # entry point: importBook(from:) -> ImportedBook; metadata(from:) for form prefill; nonisolated
    Import/ZipArchive.swift  # in-process ZIP reader (Compression framework); no shelling out to unzip
    Import/XMLTree.swift     # small XML DOM + HTML named-entity fixup for XHTML
    Import/XHTMLBlockExtractor.swift # XHTML -> paragraph/heading blocks with anchors; skips figures, captions, page numbers, noterefs, Gutenberg boilerplate
    Import/EPUBReader.swift  # container -> OPF -> spine; chapters from nav/NCX anchors; falls back to flat text if no usable TOC
    Import/ChapterTitle.swift# title normalisation ("CHAPTER II." / "IV" -> "Chapter II"), front/back-matter detection
    Import/TextCleaners.swift# GutenbergCleaner (licence, [Illustration], _italics_), PageTextCleaner (PDF headers/page numbers), LeadingCapsFixer
    ChapterSplitter.swift    # heuristic splitting for txt/pdf/fallback; trims "THE END"/imprint from the last chapter
    Export/M4BExporter.swift # AVAssetReader/Writer: concatenates chapters, AAC 24 kHz mono, QuickTime chapter track (3GPP text), title/author/album/cover
    Export/ZipWriter.swift   # in-process stored-method ZIP (CRC32, UTF-8 names); no shelling out to zip
    ExportService.swift      # NSSavePanel with a format pop-up (.m4b / .zip); runs the export off the main thread
    AudioPlayerService / ToastManager / AlertManager
  Views/                     # AppShell, Sidebar, Library, NewProject, ActiveReader, Voices (preset picker + preview), Settings, Generation, Onboarding
  DesignSystem/AurisTheme.swift
```
Data on disk (inside the container):
- `Application Support/Auris/Models/kokoro-82m-bf16/` : `config.json`, `kokoro-v1_0.safetensors`, `voices/*.safetensors`, `install.json` (manifest of file sizes; install is valid only if every listed file matches)
- `Application Support/Auris/AudioCache/chapters/<bookID>/<chapterID>.m4a`
- `Caches/Auris/voice-previews/<voiceID>.m4a`
- G2P data (`beshkenadze/kitten-tts-g2p`, ~9 MB) is fetched by mlx-audio into the Hugging Face cache on first model load; it is not covered by `install.json` (it re-downloads silently if cleared).

Pipeline: Onboarding/Settings -> `TTSEngine.downloadAndLoadModel` -> `KokoroModelStore.install` -> `KokoroEngine.load`. Generation: "Generate" in Library/Reader -> `GenerationQueue.enqueueChapters(_:of:voiceID:)` -> `TTSEngine.generateAudio` -> `KokoroEngine.render` -> `DataStore.updateAudiobook`. Voice = `audiobook.voiceID ?? settings.voiceID`.

## Verified so far (headless harness, real model, this Mac)
- Download 341 MB in ~72 s with monotonic byte progress; install verified; deleting one voice file makes `isInstalled()` false; re-install fetches only the missing file (1 s).
- 905-word chapter x4 (317 s of audio) rendered in ~53 s (~6x realtime incl. first-load work; ~11x warm). m4a duration matches the returned duration; one audio track.
- Cancelling mid-render throws `CancellationError` and leaves no partial or temp files. Empty/symbol-only text throws `nothingToSpeak`.
- Kokoro limits input to 510 tokens per pass, hence chunking. Peak memory ~475 MB.
- Not verified: anything through the GUI (onboarding flow, Settings download/delete, Voices preview, Library/Reader generate, playback, export), and behaviour inside the sandbox (network entitlement exists; model path is container-relative).

## Sandbox / persistence (done 2026-12-09)
- Entitlement `files.user-selected.read-write` (build setting `ENABLE_USER_SELECTED_FILES = readwrite`) so save panels can write.
- No more `Process` shell-outs anywhere (import uses `ZipArchive`, export uses `ZipWriter`/`M4BExporter`).
- `Persistence.rebased(_:)` re-roots any stored URL under `.../Application Support/Auris/` onto the current container; `DataStore.loadLibrary` applies it to chapter audio and cover paths, so a moved/reinstalled container does not break playback.
- `Audiobook.sourceFileURL` is never read after import (chapter text is stored in `library.json`), so no security-scoped bookmark is needed. It is informational only.
- m4b notes: written with `AVFileType.m4a` into a `.m4b` path (the extension marks it as an audiobook; brand is `mp42`). The chapter text track REQUIRES a complete 3GPP `CMFormatDescription` (display flags, justification, colours, text box, default style, font table); partial descriptions fail with -12712/-12715. Cancellation must be cooperative: set a flag, let the append callbacks finish their inputs, then `cancelWriting()`; cancelling mid-append from another thread segfaults.
- Verified headlessly: zip passes `unzip -t`, Python `zipfile` and `ditto`; m4b reads back 3 chapters with exact start times, title/artist/album and PNG artwork via AVFoundation; cancel leaves no file. NOT verified: the save-panel UI, Apple Books/Music chapter display, very large books.

## Open issues (found by code reading; verify before fixing)
1. **GUI never run after migration and import/export changes.** Walk through: onboarding, download, preview a voice, import each fixture, generate a chapter, play, export .m4b and .zip, relaunch and confirm persistence.
2. Models are immutable structs rebuilt field by field in ~7 places (GenerationQueue, DataStore, SettingsView, NewProjectView, EditBookView, `rebasingPaths`). Prefer `var` fields and mutation.
3. m4b export: no progress UI (a 16-minute book encodes in ~1 s, so likely unnecessary); books without a custom cover export without artwork (could render the binding-colour cover); no `chpl` (Nero) chapters for non-Apple players; zip is limited to 4 GB (no ZIP64).
4. `AudioPlayerService`: `preloadedPlayerItem` unused, `duration` is 0 until the item loads, URL equality via asset URL can mismatch; no resume position, sleep timer or Now Playing.
5. Importer gaps: no EPUB cover extraction; PDF outline unused; DRM EPUBs unsupported; only two real-world EPUB layouts tested; chapter titles are not announced in the audio.
6. Unused `ContentView.swift`; stale `modelVersion` setting.
7. Text cleanup before synthesis is minimal (whitespace, hyphenation); no abbreviation/number expansion or pronunciation dictionary.
8. Model install cannot resume a partially downloaded file across relaunch (per-file skipping only).
9. Existing `.wav` chapters from the F5 era still play but are never regenerated automatically.

## Test fixtures
`~/Developer/iOS/Auris-TestBooks/` (outside the repo, public domain; do not commit): `pride-and-prejudice-gutenberg.txt`, `pride-and-prejudice-gutenberg.epub` (no images; chapters packed several per file; NCX labels have captions glued to titles; boilerplate inside the content files), `pride-and-prejudice-standardebooks.epub` (EPUB3, one file per chapter, nav in `toc.xhtml`).
Importer results (2026-12-09, headless harness, ~0.15 s each): all three give **61 chapters**, 121.5k-121.7k words, titles `Chapter I`..`Chapter LXI`, no Gutenberg licence or `[Illustration]` text, and the Gutenberg txt and epub agree chapter by chapter. Before the rewrite both EPUBs failed outright and the txt lost chapter I.
A PDF built from the txt via `cupsfilter` imports without losing words. PDF chapter detection is heuristic only (the PDF outline is not used yet); scanned PDFs have no text and raise `pdfTextExtractionFailed`.
Harness approach: copy `Services/Import/*`, `BookImporter.swift`, `ChapterSplitter.swift`, `Models/Chapter.swift` into a scratch dir, `swiftc -default-isolation MainActor`, and run `importBook` + `chapters(from:)`/`splitIntoChapters` on each fixture.

## Roadmap (v1 scope)
Must: (EPUB import and sandbox-safe export done) chapter editor (merge/split/skip front matter); text cleanup; crash-safe resume of generation; playback polish (sleep timer, resume position, Now Playing/media keys); m4b export with chapter markers, cover, metadata; sandbox-safe file access.
Should: pronunciation dictionary, per-chapter regeneration, storage manager, Shortcuts/App Intents, drag-and-drop import, per-book voice override UI.
Later: multi-voice (narrator vs dialogue), streaming playback while generating, other languages, voice cloning.
UI: current style is fine; polish empty/loading/error states, generation sheet (time remaining, retry per chapter, show `GenerationJob.errorMessage`), onboarding copy, VoiceOver labels and keyboard navigation.

## Conventions
- Swift, SwiftUI, `@MainActor` services as `static let shared` singletons, injected via `environmentObject`.
- Default main-actor isolation: mark non-UI value types and helpers `nonisolated`.
- Models are immutable `Codable` structs; persistence is the single `library.json` written atomically via `DataStore`. New fields must decode with a default (old library files must still load).
- Styling goes through `AurisColors/Fonts/Spacing/Radius/Shadows`; no hardcoded colors or magic spacing in views.
- User-facing errors use `ToastManager.shared.showToast(message:style:)`; log details with `os.Logger`.
- Files are written to a temp path and moved into place only on success.
- Indentation is 4 spaces (`TTSEngine.swift` was converted from tabs). Don't reformat unrelated code.
- No force unwraps in new code. Don't commit build output or `xcuserdata`.

## Done means
Builds with `xcodebuild` and no new warnings, and the change was verified by actually running it. For pipeline work: a real model download, a generated chapter that plays back, and a clean relaunch with persistence intact.


## Website (`../Auris-Web/`)
Next.js 16 (Cache Components on), Tailwind v4, Vercel Analytics. Static marketing/download/support site; see `Auris-Web/README.md` (repo root, sibling of `Auris/`). Read `Auris-Web/node_modules/next/dist/docs/` before changing Next APIs (this Next version differs from older docs). All CTAs go to `/download`; the button hits `/api/download`, which counts the download server-side and 302s to `DOWNLOAD_URL`. App is not notarized, so the Download page documents the Gatekeeper "Open Anyway" step. Screenshots in `Auris-Web/public/screenshots/` are current themed dark/light pairs.
