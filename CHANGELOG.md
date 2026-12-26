# Changelog

Versions follow [Semantic Versioning](https://semver.org). Until 1.0, anything can still change.

## 0.4.0 - 2026-12-26

### Added
- GitHub builds and tests every change automatically.

### Changed
- Nudge is now called Bumpling, because another Mac app already uses the old name. macOS sees it as a new app, so it asks for permissions again.

## 0.3.0 - 2026-12-26

### Added
- Keep Nudge on screen between requests, with the pin button or in Settings.
- A privacy page and this changelog.

### Changed
- The character uses far less power while it waits.
- A build that can't be signed no longer replaces the working app.

### Fixed
- Buttons on the panel work on the first click, even when another app is in front.

## 0.2.0 - 2026-12-25

### Added
- A new look, with a character that flies to what it's about to press.
- A Settings window, with a choice of talk key, browser and search engine.
- Spoken yes or no answers, off by default.
- A local signing certificate, so macOS keeps Nudge's permissions between builds.

### Changed
- Nudge starts straight away instead of waiting for you to press Start. Risky steps still ask.
- Web searches use your default browser.

### Fixed
- Typing a symbol with ⌥ no longer clears your request.
- Editing a plan and pressing Start no longer runs the old plan.
- Copy, paste and undo work in Nudge's text box.

## 0.1.0 - 2026-12-25

First version: hold a key, say what you want, check the plan, and Nudge does it.
