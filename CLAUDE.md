# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Before Starting Any Work

**IMPORTANT**: Always read and review `ARCHITECTURE.md` before beginning any development work. This file contains:
- Established patterns and conventions
- Preferred coding styles and approaches
- Common utilities and extensions
- Testing patterns
- Code organization principles

For watchOS development, also review `WATCH_ARCHITECTURE.md` which documents:
- Application context sync patterns (iOS → Watch)
- Direct messaging patterns (Watch → iOS)
- Offline queue patterns for unreliable connectivity
- UserDefaults.group usage

Following these patterns ensures consistency across the codebase and prevents architectural drift.

## Project Overview

Bloom is a comprehensive health and wellness ecosystem consisting of:
- **iOS App**: Main health tracking app with nutrition, sleep, workouts, habits, and AI chat (iOS 26.0+ minimum)
- **watchOS App**: Companion app for workout tracking and health metrics
- **macOS App (Gardener)**: Admin tool for food item management and data verification
- **Backend**: Vapor-based API with PostgreSQL, Redis, WebSocket support, and OpenAI integration

## Branches, Builds & Deploys

- Work lands on `develop`, the default branch. Never commit to `main`: `ff-develop-into-main.yml` fast-forwards it to `develop` daily (04:00 UTC, often starting hours late), and fails if the two diverge.
- **A push to `main` ships.** Xcode Cloud archives the iOS/watchOS app and uploads it to TestFlight, and the backend deploys to Heroku, running new migrations as it starts (`Procfile`, `--auto-migrate`).
- `localization.yml` runs on every push to `develop` and `main`: see "CI gates" in ARCHITECTURE.md. Nothing on GitHub compiles the app or runs its tests.
- This repository is public. Don't add workflows for a self-hosted runner, which would run whatever a fork's pull request asks, and keep secrets and internal details out of commits.
- Adding a capability takes two steps: enable it on the App ID in the developer portal, then add the entitlement. An entitlement the App ID lacks can fail the signed TestFlight build, though simulator builds still pass.

## Essential Commands

### iOS/watchOS Development
```bash
# Open the workspace (always use workspace, not xcodeproj)
open Bloom.xcworkspace

# Run SwiftLint
./Apps/Bloom/Scripts/swiftlint.sh

# Fastlane commands (from project root)
bundle exec fastlane ios setupMatch    # Setup certificates
bundle exec fastlane ios registerDevices # Register new devices
```

### Backend Development
```bash
# Navigate to backend
cd Backend/Bloom-Backend

# Local development with Docker
docker-compose build
docker-compose up app

# Local development without Docker
swift run   # Requires Redis: brew install redis && brew services start redis

# Database operations
./revert.sh  # Revert last migration
```

### Testing
- Run tests through Xcode (⌘U) or Xcode Cloud
- Backend tests: `swift test` in Backend/Bloom-Backend directory
- App tests from the command line: use the `Bloom` scheme. `Bloom [Dev]` builds the app, but can't run tests: `TEST_HOST` expects `Bloom.app`, and the Dev app is `Bloom [Dev].app`
- Every simulator is the same RevenueCat customer, `simulator` (`Purchases+Helpers.swift`), so test runs don't count as new customers. A sandbox purchase made on one simulator can therefore show as Bloom Plus on the others until it expires
- **Note**: You may build the iOS app, from the command line (`xcodebuild` with the workspace) or through Xcode (e.g. rendering a preview), when you want to confirm a change compiles or looks right. You don't have to build after every change - the build is slow, so save it for changes where it's worth checking.
- **Simulator against the local backend** (no Sign in with Apple needed):
  - Start Postgres (`brew services start postgresql@17`) and Redis, create `bloom-db-dev` once (`createdb bloom-db-dev`), then `swift run App serve --hostname 127.0.0.1 --port 8080` in Backend/Bloom-Backend. Migrations run on boot.
  - Make a throwaway user: insert a row into `users` and one into `user_tokens` (tokens are plain text).
  - Write settings into the app's own containers with `xcrun simctl spawn <udid> defaults write <path-without-.plist> ...`. Writing to a bare domain name (`defaults write group.com.lotus-labs.bloom.dev ...`) goes to the simulator's shared prefs, which the app ignores.
    - App Group plist (`simctl get_app_container <udid> com.lotus-labs.bloom.dev groups` → `Library/Preferences/group.com.lotus-labs.bloom.dev`): `APIHost.overrideEnabled` = true, `APIHost.base` = `http://127.0.0.1:8080`, `APIHost.wsBase` = `ws://127.0.0.1:8080`, `simulator_auth_token`, `simulator_user_identifier`.
    - App plist (`get_app_container ... data` → `Library/Preferences/com.lotus-labs.bloom.dev`): `hasShownOnboardingV3` = true, `FeatureFlag.bypassPaywall` = true.
    - To start signed out and sign in from the app, set `simulator_sign_in_token` (App Group) instead of the auth token and identifier.
  - Then in the app: turn on Chat with Bud, and grant Health access from Settings → Grant New Permissions (logging food fails without it). `axe` drives the UI; the system Health sheet only takes coordinate taps.
- **Note**: SwiftLint will crash when run via command line - don't run it during development. The Xcode build process handles linting automatically

## Architecture Highlights

### Data Flow
1. **SwiftData Models**: Located in `DataContainer/SwiftData/Schema/` - local persistence layer. `Aliases/ModelTypaliases.swift` says which version of each model is current; never edit a shipped version
2. **Shared Models**: `Shared/BloomModel/` - models shared between client and server
3. **HealthKit Integration**: `CoreHealth/` framework handles all health data operations
4. **Backend Communication**: The `CoreNetwork/` framework: URLSession with endpoints in `URLRequests/URLRequest+Endpoints.swift`, and WebSockets for chat

### Key Architectural Decisions
- **Modular Frameworks**: BloomFoundation (utilities), BloomUI (views shared with widgets), CoreHealth (HealthKit), CoreNetwork (API), DataContainer (SwiftData), ScreenControl (Family Controls)
- **App Extensions**: DeviceActivityMonitor, DeviceActivityReport, ShieldAction, ShieldConfiguration for Screen Time features
- **Strict Concurrency**: Swift 5 language mode with complete concurrency checking (`SWIFT_STRICT_CONCURRENCY = complete`)
- **WebSocket Support**: Real-time communication for chat and live updates. Read `CHAT_ARCHITECTURE.md` before changing chat
- **AI models**: a budget decision; see "AI Model Selection & Cost Control" in ARCHITECTURE.md before choosing or switching one
- **Crash reporting**: goes to our own backend, not a third-party SDK. Gardener still uses BugSnag

### Important Patterns
- **ViewModels**: Suffix with `ViewModel`, use `@Observable` macro
- **Actors**: Model actors in `DataContainer/SwiftData/ModelActors/` for thread-safe data access
- **Networking**: All API endpoints defined in `URLRequest+Endpoints.swift`
- **Error Handling**: Consistent error types per module

## Development Guidelines

### When Working with Health Data
- All HealthKit operations go through `HealthManager`
- Use `CoreHealth` framework types, not raw HKTypes
- Respect privacy - never log personal health data
- Apple never says whether *read* access was granted, only that the sheet was answered. Don't wait for "authorized"; handle having no data

### Permission Prompts & Onboarding
- The button before a system permission prompt says "Continue" or "Next", never "Allow": App Review rejected 3.3 over an "Allow Access" button (guideline 5.1.1(iv)). Say why the data is needed in the text above it, and don't add a "Not now" that skips the system prompt.
- Onboarding is `OnboardingRootViewTreatment`. See "Onboarding" in ARCHITECTURE.md before adding, moving or removing a step

### When Adding New Features
1. Check if similar functionality exists in the codebase first
2. Follow existing patterns for ViewModels, networking, and data persistence
3. Add appropriate telemetry events using TelemetryDeck
4. Consider watch app implications for health-related features
5. Signing in is optional. A feature that calls the backend asks for an account first: see "Optional Sign-In" in ARCHITECTURE.md

### Configuration
- Development/Production configs in `Configuration/` directory
- API endpoints and keys configured via .xcconfig files
- Backend config via environment variables (see `Application+Keys.swift`)

### Common Pitfalls
- Always use the workspace file, not individual xcodeproj files
- SwiftData migrations must be carefully planned - no automatic rollback
- Watch connectivity requires proper session handling
- Family Controls APIs have strict entitlement requirements

### Localization
- User-facing text ships through String Catalogs (`Localizable.xcstrings`), one per target
- SwiftUI literals (`Text("…")`, `Button("…")`, `.navigationTitle("…")`) are extracted automatically - leave them alone
- Anything else - `String` display names, UIKit strings - uses `String(localized:comment:)`
- From a framework, pass its bundle: `String(localized: "…", bundle: Bundle.coreHealth)`
- Never let a localized string reach analytics, the backend, or persistence - use `canonicalName`/`rawValue` there
- See the "Localization" section in ARCHITECTURE.md before adding strings

### Preview Development
- ALWAYS wrap #Preview content in PreviewEnvironment {}. This exposes all the environment objects to the preview.
- This is required for any preview in the app - don't forget it!

### ScrollView Guidelines
- Use BloomScrollView for any scrollviews in the app. It adds padding on every edge; pass `padding:` to choose which.

### List View Development
- Whenever you're building a cell in a list, use .cardContainer() to wrap it properly. You don't need to add padding, the view modifier will take care of that.

### Navigation
- Present and push via the type-erased `AnyView?` pattern: a `@State ... : AnyView?` binding + `.asAny`, using AppUI's `.sheet($)`, `.fullScreenCover($)`, and `.navigationDestination($)` overloads. Push with `binding = SomeView().asAny`, pop by setting it to `nil`. Don't hand-roll `NavigationLink`. For multi-level pushes, each pushed view owns its own binding + `.navigationDestination($)`. See the "Navigation & Presentation" section in ARCHITECTURE.md.

## Release Notes

When asked to generate or publish release notes, follow the process in `RELEASE_NOTES.md`. This covers:
- Writing "What's New" text in Bud's voice
- Publishing to App Store Connect via the `asc` CLI
- The app ID, platform, and locale to use

## Release Process

After a new version is live on the App Store, follow the process in `RELEASE_PROCESS.md`. This covers:
- Creating a GitHub release tied to the release commit
- Bumping the version (patch increment)
- Committing and pushing to prevent TestFlight version collisions

## Documentation Guidelines

When you discover new patterns, conventions, or important details about the codebase:
1. **Update CLAUDE.md** - Add project-specific instructions, commands, or guidelines
2. **Update ARCHITECTURE.md** - Document architectural patterns, conventions, and best practices
3. Always document learnings to help maintain consistency and knowledge across sessions
