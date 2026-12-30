# Developing Make It Sound Natural

Guide for setting up a local environment, running the macOS Flutter app, and
contributing changes. End-user documentation lives in [README.md](README.md).
Code style and architecture expectations are in [AGENTS.md](AGENTS.md).

## Contents

- [Prerequisites](#prerequisites)
  - [Required](#required)
  - [Recommended](#recommended)
- [Getting started](#getting-started)
  - [Clone and install dependencies](#clone-and-install-dependencies)
  - [Run the app](#run-the-app)
  - [Configuration](#configuration)
- [Development workflow](#development-workflow)
  - [Branching and pull requests](#branching-and-pull-requests)
  - [Formatting and analysis](#formatting-and-analysis)
  - [Testing](#testing)
  - [Building](#building)
  - [IDE and debugging](#ide-and-debugging)
- [Common tasks](#common-tasks)
  - [Make targets](#make-targets)
  - [Native macOS workspace](#native-macos-workspace)
  - [Release-related commands](#release-related-commands)
- [Troubleshooting](#troubleshooting)
- [Additional resources](#additional-resources)

## Prerequisites

### Required

- **Mac with Apple silicon** — Debug and release builds are `arm64` only (see
  `macos/Runner/Configs/`).
- **macOS** — Target runtime is macOS 12+ (see `macos/Podfile` `platform :osx`).
- **Xcode** — Current Xcode for your macOS version, with Command Line Tools
  (`xcode-select --install` if needed).
- **Flutter (stable)** — CI pins **Flutter 3.38.0** stable
  (`.github/workflows/test.yml`). Use the same version locally to match analysis,
  tests, and formatting checks on pull requests.
  - Recommended: install [FVM](https://fvm.app/) and run `fvm install` from the
    repo root. The project version is pinned in `.fvmrc`.
  - The `Makefile` uses `fvm flutter` / `fvm dart` automatically when FVM is
    installed, and falls back to global `flutter` / `dart` otherwise.
- **CocoaPods** — Required for `macos/` native dependencies. Install the
  [recommended way](https://guides.cocoapods.org/using/getting-started.html)
  for your setup (often `gem install cocoapods` or via Bundler in `macos/`).

**Dart SDK** — Declared in `pubspec.yaml` as `>=3.8.0 <4.0.0`; the Dart
version is the one bundled with your Flutter SDK.

### Recommended

- **SwiftLint** — Used by `make lint-swift` and CI (`brew install swiftlint`).
- **Ruby + Bundler** — For Fastlane/CocoaPods in `macos/` when running
  `make fastlane-setup` or Fastlane lanes (see `macos/Gemfile`).

## Getting started

### Clone and install dependencies

```bash
git clone <repository-url>
cd desktop   # or your clone folder name
fvm install
fvm flutter pub get
cd macos && pod install && cd ..
```

If `fvm` is not on your `PATH` after installing it with Dart, add:

```bash
export PATH="$PATH":"$HOME/.pub-cache/bin"
```

After changing Flutter plugins or the macOS embedding, run `pod install` again
under `macos/`.

### Run the app

```bash
make start
# To use the saved diagnostics setting:
# flutter run -d macos --no-pub
```

`make start` sets `MISN_SAVE_SCREENSHOT_CONTEXT=1` and
`MISN_SAVE_ACCESSIBILITY_CONTEXT=1`. In debug builds, either variable enables
local records for every request from the global shortcut and the Rewrite
screen. You can enable the same records in any build under **Settings ›
Advanced › Diagnostic logs**.

The newest 20 requests are kept in
`~/Library/Logs/Make It Sound Natural/requests/`.

- `<timestamp>-<source>.json` contains app and request metadata, the final
  system prompt, the user's text, and the model's full answer, the error, or
  both.
  When App context was read, the record includes available field and nearby
  text. A shortcut that pasted a variant also records the pasted text.
- `<timestamp>-<source>.jpg` contains the screenshot when the request sent one.
  It is removed together with its JSON record when that record ages out.

The source is `shortcut` or `rewrite`. The timestamp uses UTC with
milliseconds and hyphens in place of colons, as in
`2026-11-24T10-15-02.123Z-shortcut.json`. In a debug build, set
`MISN_DIAGNOSTICS_DIR` to use a different diagnostics root for `requests/`
and the app log files.

The app writes `app.log` in `~/Library/Logs/Make It Sound Natural/` only
while **Diagnostic logs** is on. The `MISN_SAVE_*` variables enable request
records only. Each log line uses `<ISO-8601 time> [<category>] <message>`
with a UTC timestamp in milliseconds, such as `2026-11-24T10:15:02.123Z`.
Once `app.log` reaches 1 MB, the next write moves it to `app.1.log`,
replacing the previous copy, and starts a fresh `app.log`.

Use one `AppLog` per Swift type. Use `log` for facts such as counts,
timings, and error codes. Use `debugOnly` for user text, model output,
keys, and provider messages. Use `notice` for a line that must be readable
after a restart even with the switch off: macOS keeps it in the unified log
and shows it unredacted. Use `getLogger` in Dart. Its records reach the same
`app.log` on macOS.

The old `DebugAccessibilityContext` and `DebugScreenshotContext` folders under
`~/Library/Application Support/Make It Sound Natural/` hold only historical
captures and can be deleted by hand.

`make start` also copies its console output to
`~/Library/Logs/Make It Sound Natural/start-<YYYYMMDD-HHMMSS>.log`, one file
per run; `start-latest.log` in the same folder points at the newest one. In
debug builds that output includes the model's variants, so it holds the
rewritten text too. Old logs are not removed.

The Makefile notes that **"Failed to foreground app; open returned 1"** can
appear for agent-style (`LSUIElement`) apps; it is usually harmless.

### Configuration

There is no committed `.env` file. Configure an **OpenAI, OpenRouter, or
Anthropic API key** and shortcuts in the in-app **Settings** UI after launch.
Grant **Accessibility** permission, or global shortcuts and text injection will
not work: click **Grant** in onboarding or under **Settings → Permissions**,
drag the app into the list of System Settings and turn it on. macOS shows its
own prompt only when a rewrite shortcut is used without the permission.

With a build started from a terminal, macOS may ask to allow **Terminal** or
**iTerm** instead of the app. Grant that launcher, or open the built `.app`
directly.

## Development workflow

### Branching and pull requests

The default branch is **`master`** (`origin/HEAD` → `master`). CI runs on pushes
and pull requests targeting **`master`** (see `.github/workflows/test.yml`).

Typical flow:

1. Create a branch from `master`.
2. Run the [checks for your changes](AGENTS.md#contribution-instructions).
   Dart-only changes need `make lint-flutter` and
   `make test-flutter test-release`. Changes to `macos/`, `lib/l10n/*.arb`,
   native plugins or dependencies, or the build need `make lint`, `make test`
   and a debug build.
3. Open a PR against `master` and ensure the **Test** workflow passes.

### Formatting and analysis

- **Format (matches CI)—run before every PR:**

  ```bash
  make format-check
  # same as:
  dart format --output=none --set-exit-if-changed .
  ```

  To apply formatting:

  ```bash
  make format
  # same as: dart format .
  ```

- **Analyze Dart/Flutter** — `make lint-flutter` runs **`format-check` first**,
  then `flutter analyze`, using rules from `analysis_options.yaml` (extends
  [`very_good_analysis`](https://pub.dev/packages/very_good_analysis)).

- **Lint Swift** — `make lint-swift` runs `swiftlint lint --config .swiftlint.yml`.

- **Both stacks** — `make lint`.

Detailed conventions: [AGENTS.md](AGENTS.md).

### Testing

| Command | Purpose |
|--------|---------|
| `make test` | Release policy, Flutter unit/widget tests and macOS XCTest |
| `make test-release` | Nightly release policy tests only |
| `make test-flutter` | `flutter test --no-pub` only |
| `make test-macos` | `xcodebuild … test` on `Runner.xcworkspace` |

Native XCTest requires a successful **`cd macos && pod install`** at least once.

### Building

| Command | Purpose |
|--------|---------|
| `make build` | `flutter build macos --no-pub` (release-mode app bundle under `build/`) |
| `make clean` | `flutter clean`, DMG cleanup under build dir, and project DerivedData cleanup |
| `make clean-xcode-derived` | Removes this project’s `Runner-*` DerivedData only |

### IDE and debugging

- **VS Code / Cursor / Android Studio** — Use the Flutter and Dart plugins;
  start with `make start` or the IDE’s Run/Debug for **macos**.
- **Native Swift** — Open `macos/Runner.xcworkspace` in Xcode to debug
  `macos/Runner` code, method channels, and XCTest.

## Common tasks

### Make targets

Run **`make help`** for the canonical list. Summary:

**Development:** `start`, `build`, `clean`, `clean-xcode-derived`, `lint`,
`lint-flutter`, `lint-swift`, `test`, `test-flutter`, `test-macos`,
`readme-images` (draws `docs/images/` again after a change of the design).

**Setup:** `fastlane-setup` (Bundler gems in `macos/`, see printed next steps).

**Release / signing:** `release`, `notarize`, `dmg`, `sign-dmg`, `full-release`,
`verify`, `version`, `bump-version`. These need Apple signing credentials;
high-level automation and secrets are described in
[docs/ci-cd-setup.md](docs/ci-cd-setup.md).

### Native macOS workspace

- Always use **`macos/Runner.xcworkspace`**, not `Runner.xcodeproj`, when
  working in Xcode (CocoaPods).
- Minimum deployment target is aligned with **macOS 12** in the Podfile.

### Release-related commands

Signing, notarization, and GitHub Actions secrets are **not** duplicated here.
Use [DEPLOYMENT.md](DEPLOYMENT.md) and
[docs/ci-cd-setup.md](docs/ci-cd-setup.md) for pipeline and release
maintenance.

## Troubleshooting

| Issue | What to try |
|-------|-------------|
| **`pod install` fails** | Run `flutter pub get` from the repo root first; ensure CocoaPods is up to date; delete `macos/Pods` and `macos/Podfile.lock` only if you know the impact, then `pod install` again. |
| **Xcode “Stale file … outside allowed root”** | Run `make clean` or `make clean-xcode-derived` (see comments in the `Makefile`). |
| **`make test-macos` fails** | Run `cd macos && pod install`; open workspace and confirm **Runner** scheme builds. |
| **CI passes locally but fails on GitHub** | Align Flutter to **3.38.0** stable; run `dart format --output=none --set-exit-if-changed .` and `make lint` / `make test`. |
| **SwiftLint not found** | `brew install swiftlint` (PATH must include the binary for `make lint-swift`). |

## Additional resources

| Document | Purpose |
|----------|---------|
| [README.md](README.md) | Product overview, installation, and usage |
| [AGENTS.md](AGENTS.md) | Project layout, Dart/Swift conventions, testing notes |
| [DEPLOYMENT.md](DEPLOYMENT.md) | Production distribution and runtime configuration |
| [docs/ci-cd-setup.md](docs/ci-cd-setup.md) | GitHub Actions, secrets, release workflow details |
| [.github/workflows/test.yml](.github/workflows/test.yml) | Exact CI steps and Flutter version |

There is no `CHANGELOG.md` in this repository at the time of writing; release
notes may live in GitHub Releases.
