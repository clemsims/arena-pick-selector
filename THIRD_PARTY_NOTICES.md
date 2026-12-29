# Third-party notices

This project does not vendor third-party source libraries. It uses Apple system frameworks, including AppKit, SwiftUI, Vision, and ScreenCaptureKit, supplied by macOS.

## Runtime data and services

- **HearthstoneJSON / HearthSim** — Card metadata and localized card names are fetched at runtime from `api.hearthstonejson.com`. HearthstoneJSON states that its site is CC0, while the JSON contains game data copyrighted by Blizzard Entertainment. No card database or artwork is redistributed here. [Project/API](https://hearthstonejson.com/)
- **HearthArena** — The app reads the publicly displayed class tier list at runtime. The list is third-party content and is not included in this repository. No ownership or relicensing of HearthArena ratings is claimed. [Tier list](https://www.heartharena.com/tierlist)
- **Hearthstone / Blizzard Entertainment** — Hearthstone names, game data, card artwork, and trademarks belong to Blizzard Entertainment. The README's example screenshot is a user-provided gameplay capture and includes visible Hearthstone UI/card art. It is included to demonstrate the app and is not relicensed by this project. This project is unofficial and unaffiliated with Blizzard. [HearthstoneJSON notice](https://hearthstonejson.com/)

## HSTracker interoperability and research

HSTracker is an optional separate application. This project can read its locally written Arena draft history as an input when available. It does not bundle HSTracker code, assets, or binaries. Research links and behavioral comparisons are documented in [reverse-engineering.md](docs/reverse-engineering.md). No source files from HSTracker are included in this project.

A public HSTracker companion fork was consulted as a behavioral reference. Its code remains governed by its own license and is not copied into this repository: [HSTracker-Companion at the referenced commit](https://github.com/agnostic-codemaster/HSTracker-Companion/tree/6c53084c239c8e6356c76fb6dae0a0191117882c).

The project license applies only to original files in this repository. It does not grant rights to third-party services, game data, trademarks, or content.
