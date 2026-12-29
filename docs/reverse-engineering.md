# Technical overview and research notes

## Architecture

The app is a native SwiftUI macOS application. `LiveArenaService` owns card data, OCR results, draft state, and score calculations. ScreenCaptureKit captures the Hearthstone window, then Vision recognizes text locally. `ArenaScreenRegions` separates the three central offer ribbons from the deck sidebar. User-edited offer fields and overlay badges share the same state.

Draft state can be corroborated from Hearthstone logs, a visible deck list, manual pick recording, and (optionally) HSTracker's local Arena history. When the game window is not available, the app retains the most recent offers. Manual overrides are released as a new offer set is detected.

## Rating inputs

The base score is a class-specific tier value parsed from HearthArena's public tier-list page. Card IDs and localized names come from HearthstoneJSON. Data is fetched at runtime and cached locally. The app does not contact HSReplay for ArenaSmith scores.

A local heuristic adjusts the tier score using mana-curve balance and matching card mechanics, races, and tags in the drafted deck. This is intentionally separate from ArenaSmith and does not claim model equivalence or win-rate calibration.

## HSTracker research

The live app only reads HSTracker's local Arena draft-history file when present. The optional lookup is used to corroborate a matching offer with prior picks. HSTracker need not be open for OCR, scoring, or overlay use.

For source-level research, see the public [HSTracker-Companion fork](https://github.com/agnostic-codemaster/HSTracker-Companion/tree/6c53084c239c8e6356c76fb6dae0a0191117882c). Its `ArenaStateWatcher`, request models, and pick helper provide examples of state tracking and score precedence. The installed HSTracker release was not established to be identical to that fork. No HSTracker implementation code is included here.

The original HSTracker project's public page describes it as a macOS Hearthstone deck tracker and says Hearthstone assets are Blizzard's copyright. [HSTracker](https://github.com/HearthSim/HSTracker)

## Limits

- OCR can miss or misidentify card names, especially when titles are small or layouts vary. Check the three editable fields before relying on a ranking.
- HearthArena's page format and availability can change. Ratings may be absent for some cards.
- Curve and synergy adjustments are heuristics, not win rates.
- No paid-service credentials, entitlement checks, game memory access, injection, or game-file changes are used.
- Public data and service content remain subject to their own terms and rights.
