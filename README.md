<div align="center">

<img src="Auris-Web/public/auris-icon.png" width="128" alt="Auris app icon" />

# Auris

**The Scholarly Atelier.** Turn any book into an audiobook, on your Mac.

Free · Private · Runs entirely on-device

[![Latest release](https://img.shields.io/github/v/release/ArpitCS/Auris?style=flat-square&color=7f1d1d)](https://github.com/ArpitCS/Auris/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-444?style=flat-square)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-M1%2B-444?style=flat-square)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-444?style=flat-square)
[![MIT License](https://img.shields.io/badge/license-MIT-444?style=flat-square)](LICENSE)

[**Download**](https://github.com/ArpitCS/Auris/releases/latest) · [Report an issue](https://github.com/ArpitCS/Auris/issues)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Auris-Web/public/screenshots/reader-dark.webp" />
  <img src="Auris-Web/public/screenshots/reader-light.webp" alt="The Auris reader, playing Pride and Prejudice" width="860" />
</picture>

</div>

---

## About

Auris narrates **EPUB, PDF and plain-text** books with natural-sounding voices. Speech is generated locally with the open [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) model through [mlx-audio-swift](https://github.com/Blaizzy/mlx-audio-swift), so there are no accounts, no subscriptions and no uploads. Your books never leave your Mac.

## Features

- **Bring any book.** Import EPUB, PDF or `.txt`. Chapters are detected automatically and boilerplate is skipped.
- **27 natural voices.** American and British, male and female. Preview any voice and choose a narrator per book.
- **Speech normalizer.** Numbers, years, currency, percentages, ordinals, times and abbreviations are spoken the way a person would say them.
- **Pronunciation dictionary.** Teach Auris how to say names and unusual words.
- **Chapter editor.** Rename, merge, split and delete chapters before generating.
- **Background generation.** Queue a whole book and keep using your Mac. Interrupted jobs offer to resume on the next launch.
- **Mini player and media keys.** A compact player stays with you on every screen, with system Now Playing support and playback resume.
- **Export.** A single `.m4b` audiobook with chapters and cover art, or a `.zip` of chapter files.
- **Light and dark themes.**

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Auris-Web/public/screenshots/library-dark.webp" />
  <img src="Auris-Web/public/screenshots/library-light.webp" alt="The Auris library" width="860" />
</picture>
</div>

## Install

1. Download `Auris-<version>.dmg` from the [latest release](https://github.com/ArpitCS/Auris/releases/latest).
2. Open it and drag **Auris** into **Applications**.
3. On first launch macOS will block the app, because it is not notarized yet. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Auris.
4. On first use Auris downloads the voice model once (about 340 MB). After that it works offline.

**Requirements:** macOS 14 Sonoma or later and an Apple Silicon Mac (M1 or later). Intel Macs are not supported.

## Build from source

You need a recent Xcode with the macOS SDK. Swift packages resolve on the first build.

```sh
git clone https://github.com/ArpitCS/Auris.git
cd Auris/Auris
open Auris.xcodeproj   # then press ⌘R
```

Or from the command line:

```sh
xcodebuild -project Auris/Auris.xcodeproj -scheme Auris -destination 'platform=macOS' build
```

To change the signing team, open the project's *Signing & Capabilities* tab and select your own.

### Package a DMG

```sh
pip install pillow          # used to draw the DMG background
scripts/build-dmg.sh 1.0.0  # writes dist/Auris-1.0.0.dmg
```

The script builds an Apple Silicon Release, signs it ad-hoc, and lays out a styled disk image. It drives Finder through AppleScript, so macOS may ask for permission to automate Finder the first time.

## Repository layout

```
Auris/        macOS app (SwiftUI): Auris.xcodeproj and sources
Auris-Web/    marketing, download and support site (Next.js)
scripts/      release tooling (DMG build)
```

Inside the app (`Auris/Auris/`):

```
Models/       Audiobook, Chapter, settings
Services/     TTS engine, speech normalizer, chunker, import and export, playback, queue
Views/        Library, Reader, Voices, Settings
DesignSystem/ Shared theme and components
```

The website has its own setup notes in [`Auris-Web/README.md`](Auris-Web/README.md).

## Privacy

Everything runs on your Mac. The only network access the app needs is the one-time voice model download from Hugging Face.

## Acknowledgements

- [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad (Apache-2.0)
- [mlx-audio-swift](https://github.com/Blaizzy/mlx-audio-swift) by Blaizzy (MIT)
- [MLX](https://github.com/ml-explore/mlx-swift) by Apple

## License

Released under the [MIT License](LICENSE).

---

<div align="center">
<sub>Made by Arpit Garg</sub>
</div>
