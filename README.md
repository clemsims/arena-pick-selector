# Arena Pick Selector

![Arena Pick Selector running in a French Hearthstone Arena draft](docs/screenshots/arena-overlay-fr.png)

A native macOS overlay for Hearthstone Arena drafts. It reads the three visible offers, displays public tier ratings, and adjusts each score using the drafted deck's curve and card tags. The app supports English and French card names, three editable live offer fields, and a cost-grouped deck view.

**This project is independent and unofficial.** Hearthstone, its artwork, card names, and related marks belong to Blizzard Entertainment. The app does not modify the game, inject code, automate picks, access game memory, or bypass paid services.

## Features

- Live overlay positioned over the three Arena offers.
- Local OCR using Apple's Vision and ScreenCaptureKit frameworks.
- French/English title matching and automatically detected display language.
- Three per-card editable fields that share state with the overlay.
- Public class-specific HearthArena tier scores with local cache and refresh warnings.
- Deck-aware curve and tag adjustments, explicitly heuristic and not win-rate estimates.
- Draft state from the visible deck, Hearthstone logs when available, manual picks, and optional HSTracker draft-history corroboration.
- Manual class selection, language selection, and deck viewer.

## Requirements

- macOS 14 or newer
- Swift 6 toolchain and Xcode command-line tools to build
- Hearthstone open to use live OCR and overlay
- Screen Recording permission for Arena Pick Selector Live
- Internet access for the latest card metadata and tier list. Cached data may be used offline.

HSTracker is optional. Its local history file is only used as corroborating context when present. The selector does not require HSTracker to be running.

## Build and test

```sh
bash tools/build-app.sh
swift run ArenaPickCoreChecks
python3 -m unittest discover -s tests -v
```

The build script installs an ad-hoc signed app at `~/Applications/Arena Pick Selector Live.app`. macOS may require Screen Recording permission to be granted again after rebuilding an ad-hoc signed app. For source-only builds:

```sh
swift build --product ArenaPickSelector
```

## Data and scoring

- Card metadata and localized names are downloaded from [HearthstoneJSON](https://hearthstonejson.com/), English and French endpoints.
- Base ratings are parsed from the publicly displayed [HearthArena tier list](https://www.heartharena.com/tierlist). The app caches the page and reports the fetch date. Availability and page structure may change.
- The local deck adjustment uses curve and tag heuristics. It is not ArenaSmith, a win-rate model, or a reproduction of any proprietary scoring service.
- The app does not request HSReplay paid ratings or bypass authorization.
- No Hearthstone card database or individual card-art files are bundled. The example screenshot above contains visible Hearthstone game UI and card art, which remain Blizzard Entertainment content.

See [technical overview and research notes](docs/reverse-engineering.md), [score import format](docs/ratings-format.md), and the [visual project journal](docs/progress.html).

## Privacy and permissions

Screen content is processed locally for OCR. The app reads Hearthstone log files and optional HSTracker history from local disk when available. It downloads card data and the public tier-list page. It does not send screenshots or local logs to a server. It does not change game files or settings.

## Credits and licensing

The original source code in this repository is licensed under the MIT License. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for project and data-source notices.

## Contributing

Issues and pull requests are welcome. Please do not include proprietary card assets, private game logs, credentials, or personal account data in contributions.
