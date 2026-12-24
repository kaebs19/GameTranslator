# Game Translator (مترجم ألعاب) — iOS

## What this app does
Translates on-screen text from games (e.g. GTA companion apps, any game) into Arabic using on-device OCR + translation.
No game files are modified. The app only reads what is visible on screen.

## Two modes (both required)
1. **Instant screenshot mode**
   - User takes a screenshot / picks the latest screenshot / uses a Shortcut (Back Tap or Action Button via App Intents) / Share Extension.
   - App runs OCR, translates, and renders the Arabic text over the original image (replace text in place using OCR bounding boxes).
2. **Live / scrolling mode**
   - ReplayKit Broadcast Upload Extension captures frames while the user plays or scrolls.
   - Frames are throttled (~1 fps), de-duplicated (perceptual hash / frame diff), OCR'd, and new lines are appended to a running translated transcript (de-duplicate lines already seen so scrolling does not repeat text).
   - Results are shown in the main app (transcript view), Live Activity, and optional local notifications.

## Hard platform constraints (do not try to work around these)
- iOS cannot draw a floating window over other apps. No overlay on top of the game.
- Broadcast Upload Extension memory limit is ~50 MB. Keep processing light: use Vision `.fast` recognition for live mode, downscale frames, never keep frame history in memory.
- Apple Translation framework (`TranslationSession`) needs a SwiftUI host (`.translationTask`) and does NOT run inside the extension. The extension must pass recognized text to the main app via App Group, and the main app translates.
- Broadcast extension and main app communicate through an **App Group** (shared container + Darwin notifications or shared UserDefaults/files).

## Tech stack
- Swift 6, SwiftUI, minimum iOS 18 (Translation framework). Check availability before using newer APIs.
- OCR: Vision `VNRecognizeTextRequest` (supports English; set `recognitionLanguages` from user setting).
- Translation: Apple Translation framework (on-device). Optional later: pluggable `Translator` protocol with a cloud API fallback (Google / LLM) behind a setting.
- Cache: translate each unique string once (in-memory + persisted dictionary).

## Targets
- `GameTranslator` (main app)
- `BroadcastExtension` (Broadcast Upload Extension)
- `ScreenshotIntents` (App Intents for Shortcuts / Back Tap) — can live in the main app target
- Shared Swift package or folder `Shared/` for models, OCR service, text-dedupe, App Group helpers

## Architecture (MVVM)
- `GameTranslator/App`: entry point, `AppRouter`, and `AppDependencies` (the only place that picks concrete services).
- `GameTranslator/Core`: UI-free services (Translation, Imaging, Photos, Errors).
- `GameTranslator/DesignSystem`: reusable views. Must not import anything from `Features`.
- `GameTranslator/Features/<Name>/{Models,ViewModels,Views}`: one folder per screen.
- `Shared/{Models,OCR,Text,Storage}`: code the broadcast extension also compiles. Mark types `nonisolated`.
- Views hold no business logic. View models are `@Observable`, receive services as protocols through `init`, and never import SwiftUI.
- `Shared/Live`: capture-independent live pipeline (`LumaImage` → `FrameFingerprint` → OCR → `TextDeduper` → `LiveChannel`). `BroadcastExtension` only feeds it frames; the app reads it through `LiveFeed`.
- `LiveActivityShared`: attributes, views and button intents compiled into the app and `LiveActivityExtension`. `LiveActions.handler` is set by `AppDependencies`, so buttons work when iOS launches the app in the background.
- In the background `TranslationService` uses a headless session (iOS 26+, main app only). Before iOS 26 pending text waits until the app is opened.
- UI: follows the system light/dark setting (2026-11-29): every `AppPalette` entry is an `AdaptiveColor` (light + dark); the camera and the game stream force dark. Views use `AppPalette` / `Color.app…`, `AppGradient`, `.card()`, `.buttonStyle(.primary/.secondary/.icon)`, never raw colors. `ThemeTests` checks contrast in both modes. Icons: `AppIcon("gt.name")` draws the designed icons (`Assets.xcassets/Icons`, template SVGs, `.fill` variants; tiles and selected tabs use fill); any other name is an SF Symbol. Play setup for beginners is `SetupGuideSheet` (TV choice first, one step per screen with a Lottie animation from `Resources/Animations`, played by `LottieView`, a small built-in renderer). The introduction (`OnboardingView`, 3 pages) follows `Docs/DESIGN_PROMPT.md` and the delivered design.
- Tabs (2026-11-29): Play (`PlayHomeScreen`: PlayStation → TV → start, history icon), Translate (`TranslateScreen`: Pro card, instant section — screen photo, picture, latest screenshot, free — and `LiveModesSection` — camera, phone games, 30 free minutes/day), My Devices, Settings. History is a `HistoryButton` (sheet `.history`). Sheets are `HomeSheet`. The introduction is three pages (`OnboardingView`).
- Interface language (system / Arabic / English) is `InterfaceLanguageModel`, applied with `.interfaceLanguage(_:)` on the root **and inside every sheet**; navigation stacks get `.id(language)` because an existing bar keeps its direction.
- Camera: `CameraFrameReader` sends `CameraEvent`s. A frozen picture is kept in memory only, and the image shown comes from the same frame that is read. `OverlayPlacement` keeps the full-screen translation off the box. `keepScreenOn` is on only while reading.
- The translation sits in `TranslationPanel`, a fixed-height place below the camera (beside it sideways, on the picture only in full screen): a changing height would resize the picture and move the box. Box presets live in Controls and Settings.
- Sharing: `SharedTranslation` → `ShareTranslationMenu` (text, or a picture drawn by `ShareCard`).
- `AppTabBar` replaces the system tab bar; each tab hides the system one.
- TV link (rebuilt 2026-11-26, phone → TV directly, no server): the TV app listens; the phone connects. `Shared/TVLink`: `TVWire` (4-byte length + JSON, port 47810, Bonjour `_gtsub._tcp`), `TVCrypto` (HMAC pairing and per-connection proof), `TVConnection` (one persistent TCP_NODELAY link, latest-wins, sequence + generation, ping every 2 s), `PairedTV`/`AppGroupPairedTVStore` (secret in the shared Keychain). Mirrored in `TVApps/android/.../Wire.kt` and `Crypto.kt`: change both sides together; `TVWireTests.cryptoMatchesTVApp` and `CryptoTest.kt` share one vector.
- `Core/TV/TVLink`: pairing (QR `gtsub://pair?...` or Bonjour + 6 digits), connection test, camera lines (`TVPresenting`), and the broadcast's `RemotePlayReport`.
- `Shared/Subtitles` (remote play, runs in the broadcast extension): `SubtitleReader` (crop the region in the ReplayKit callback → skip unchanged → fast OCR, careful only when unsure → 16:9 game coordinates), `SubtitleTracker` (generations; clears after 2 empty readings; `settles: true` holds a line being typed letter by letter until it stops growing for 0.2 s, at once if it ends like a sentence), `SubtitleTranslator` (`CorrectionStore` → `PhraseBook` from `GamePhrases.json` → shared `TranslationCache` → headless on-device model on iOS 26+ → server only if enabled; never a partial result), `SubtitleSession` (ties them to `TVConnection`, ~15 checks/s).
- `TVApps/android`: the only TV app (Samsung/LG/browser receivers were removed). Kotlin, no AndroidX; `SubtitleServer` (writes on one writer thread, never the main thread), `Pairing`, `SubtitleView` (StaticLayout, layout prepared before drawing), `OverlayService`. On a real TV the overlay drops FLAG_NOT_TOUCHABLE, because Android caps touch-through overlays at 80% opacity. See `TVApps/README.md`.
- LG TV (2026-12-24, untested on a real LG): no app. `subgg.app/lg` (in `~/Projects/subgg/web/public/lg`) shows HDMI inside the TV's browser and draws the Arabic. `TVRelayConnection` sends the same `TVWire.Message`s sealed (P-256 + AES-GCM) through the server's in-memory `TVRelay`; `PairedTV.relayRoom` marks an LG TV and `TVConnection.Endpoint.connection(mode:)` picks the link. Change it together with `lg/tv.js`. See `TVApps/README.md`.
- Camera text goes through `TextStabilizer`, which votes each frame against the last 5 with `TextFusion` (word alignment + majority) and may correct an accepted line twice. Measured on synthetic filmed-TV frames: word errors 9–15% for one frame, about 1–2% fused.
- `LineMerger` joins wrapped sentences before translation (images, camera, and up to 3 lines in live). It is careful on purpose: never join menu entries.
- `Core/Camera` reads only the box on screen; `CameraPreviewView` converts it to sensor coordinates. Frames are never stored.
- `ServerRefiner` (camera mode only, off by default, `settings.server`) sends text to the SubGG server (`SubGGClient`, anonymous device token in the Keychain) and replaces the instant translation with the server's. Debug builds use `http://localhost:8080` (simulator only), Release `https://api.subgg.app`. The server lives in `~/Projects/subgg`.
- **Builds** (2026-11-29, owner's decision): PlayStation and TV ship in the App Store build too; every configuration defines `REMOTE_PLAY` (the `#if REMOTE_PLAY` wrapping stays, to drop it again from Release if ever needed). AGPL obligations apply to the released app. See `Docs/APP_STORE_BUILD.md`.
- Remote Play inside the app (since 2026-11-27, chiaki-ng, AGPL-3.0, TestFlight only): `GameTranslator/Vendor/CChiaki.xcframework` is built by `Vendor/chiaki/build.sh` (pinned commits, mbedtls 2.28, home network only: the PSN holepunch part is stubbed). `Core/RemotePlay`: `ConsoleDiscovery` (unicast search of the subnet, no multicast entitlement; wake-up), `PSNAccount` (Sony sign-in → account ID only), `ConsoleRegistration` + `KeychainConsoleStore`, `RemotePlaySession` (video only, no audio, no controller input), `H264Decoder` (VideoToolbox, NV12), `StreamPipeline` (screen via `AVSampleBufferDisplayLayer`, ~15 frames/s to `SubtitleSession` → TV). UI: `ConsoleSetupSheet` (step 1), `StartSheet` → `StreamScreen` (step 3). Sony refuses sign-in from the simulator; paste-the-redirect-link fallback exists. The old path (official app + ReplayKit broadcast, `settings.remotePlay.sendsToTV`) still exists in the broadcast extension but the home screen no longer starts it.
- `CloudFallback` runs only after on-device translation failed, the user consented and entered a key. Anything claiming "nothing is uploaded" must follow `usesCloud`.
- `PrivacyPolicyView` and `Docs/privacy-policy.html` carry the same text. Update the privacy manifests when using a new required-reason API.
- ReplayKit broadcast is deprecated in iOS 27 (replaced by ScreenCaptureKit) but is the only option on iOS 18–26.
- `Core/Live/ScreenCapture` is an experimental iOS 27+ source (off by default, device only: the simulator SDK has no ScreenCaptureKit). It needs the `screen-capture` background mode.
- `MacApp/` (since 2026-11-28, **paused 2026-11-29 by the owner: iPhone only for now**; not released, not part of any iPhone build): Swift package, macOS 26+. Reads a game window (Remote Play, chiaki-ng, any game) with ScreenCaptureKit and draws the Arabic in a click-through `NSPanel` over it, which iOS cannot do. `Sources/GameTranslatorMac/Shared` holds **links** to `../Shared` files: change them with both apps in mind. Sandboxed. Optional server refinement (`ServerRefinement`, consent alert, own server-answer cache). `MacApp/build-app.sh [local|appstore|direct]`; release ships as bundle ID `com.gametranslator` (universal purchase with the iPhone record), local builds as `app.subgg.GameTranslatorMac`. See `MacApp/RELEASE.md`. Tested by `swift test`.
- AirPlay TV (2026-12-01, untested on a real TV): `Features/RemotePlay/External`. An external display gets its own scene (`ExternalSceneDelegate`, declared in Info.plist `UIApplicationSceneManifest`; a `UIApplicationDelegateAdaptor` scene config crashed SwiftUI). While `StreamScreen` shows, `ExternalStreamView` draws the stream from a second `FrameDisplay` mirror layer and `SubtitleOverlay` puts the Arabic over `RemotePlayReport.box` with the TV style. This is the Samsung/LG answer: no TV app.
- `CorrectionStore` (Shared, App Group file `corrections.json`): the user's own fixes, edited from the result list (swipe / long-press) and Settings → My Corrections. `TranslationService` applies them before the cache and engines; clearing the cache keeps them. The remote-play `SubtitleTranslator` applies them first too, and a corrected single name ("Ghost") also works inside sentences there.
- Subtitle timing (2026-12-24, after the first real LG TV): `SubtitleStay` keeps the Arabic up after its English left, as long as it came late and never less than it takes to read; the next line replaces it at once, and a line gone before its translation is ready is still shown. `SubtitleSession` translates during the 0.2 s settling wait and warms the model up at start. `TVRelayConnection` no longer holds lines back after one slow answer.
- `NameShield` (Shared/Subtitles, 2026-12-24): names that are also words (Hope, Hunter) are sent to Apple's model as X1, X2… and put back in Arabic spelling. The list comes from what the real model got wrong.
- `ServerRefinement` in remote play (2026-12-24): the server's translation replaces the instant one about a second later. Off by default, a separate choice (`server.refinesGames`), Pro only; the privacy text covers it. Its answers are kept in `server-cache-<style>.json`. The broadcast extension does not use it.
- Common problems (2026-12-02): `Features/Help` (`CommonProblem` + `CommonProblemsScreen`), from Settings, the setup guide, and console/stream errors (opens that error's fix). Same text on the site at `subgg.app/problems/` (generated from the `problems.*` strings): change both together. The subtitle box can be moved over the live picture (`RegionBox` in `StreamScreen`).
- Game screen tools (2026-12-02): `StreamScreen` has a screenshot button (`FrameDisplay.captureNext` → `StreamSnapshot` draws the Arabic over the English → Photos, only on tap), and a Tools panel: fill/fit (`FrameDisplay.setFills`; the box follows `StreamScreen.gameRect`), rotate, translation look, connection details. A tap on the picture hides the buttons. Rotation goes through `OrientationLock` + `AppDelegate.supportedInterfaceOrientationsFor` (the delegate only reports orientations; no scene configuration there). Setup example pictures open full screen with zoom (`ZoomableImageView`).
- Small window (2026-12-24, untested on a real iPhone): `GameWindow` puts the game's `AVSampleBufferDisplayLayer` in picture in picture when the user leaves `StreamScreen` (or from Tools). The open window is what keeps the app, and so the TV's Arabic, running; it needs the `audio` background mode. Closing it outside the app ends the session, and coming back starts it again. New sentences in the background need iOS 26+. `StreamViewModel.playID` drops late events of a stopped session.
- Logo and launch (2026-12-24, owner's design): the system launch screen is plain purple `LaunchBackground` (no image, because the logo draws itself from nothing); `SplashView` plays `launch-logo.json` once. `AppLogo` is the square logo for use inside the app. The Android TV app, the Mac app and the site files use the same logo (their published versions change only with the next release).
- Two lines at once (2026-12-24): when the English changes before the Arabic could be read, `SubtitleSession` keeps the old line above the new one (at most 3 s; never for a line that grew, was corrected or is repeated in the new text). `SubtitleStay.widened` widens long text. `SubtitleReader.withoutButtons` drops rows of button names; `LineMerger(isDialogue:)` joins two-line subtitles more freely than menus.
- Translation look while playing (2026-12-24): `StreamToolsPanel` (Tools button on `StreamScreen`): fill, size, position, background, darkness. `SubtitleOverlay` draws the same line on the phone as on an AirPlay TV, so the phone is the preview; `tv.style` is one setting for phone and TV. `TVSettings.Position` is turned into the line's box in `SubtitleSession`, so TV apps and the LG page need no change.
- Control Center buttons (`LiveActivityExtension/TranslateControls.swift`) open `gametranslator://screenshot` and `gametranslator://live` (scheme registered in Info.plist, handled in `RootView.onOpenURL`).
- `ReviewPrompt` asks for a rating once the app is a day old and helped twice (instant translation, or a game session that showed Arabic: asked when the stream closes), then again every 30 days. `ShareAppLink` (App Store link) is on the Play tab and in Settings. Subscriptions: weekly, monthly, yearly (`com.gametranslator.pro.yearly`); an eligible free introductory offer is shown automatically.
- Translation goes through `TranslationProviding`. `TranslationService` queues work for the single `.translationHost(_:)` at the app root.

## Conventions
- UI strings in Arabic first (RTL support), English second. Use String Catalogs.
- No game names, logos or trademarks in app name, icon, or metadata.
- No analytics or network calls by default. The TV link exists only after the user pairs a TV, text only: local only for the Android TV app, sealed through our server for an LG page. Everything on-device unless the user enables cloud translation.
- Privacy: images and frames are never stored unless the user saves a translated image. Text and translations are kept on device in the cache and in History (added on request; can be turned off and cleared).
- Keep functions small, add unit tests for text dedupe and line-merging logic.

## Build & run
- Open the `.xcodeproj` / `.xcworkspace` in Xcode; test on a **real iPhone** (broadcast does not work properly on the simulator).
- CLI build check: `xcodebuild -scheme GameTranslator -destination 'generic/platform=iOS' build`
- Signing and TestFlight upload are done manually by the developer in Xcode. Do not edit signing settings.

## App Store review notes (important)
- Broadcast use must be clearly explained in app description and review notes: "User explicitly starts a screen broadcast to translate on-screen text. Nothing is recorded or uploaded."
- Provide a short demo video for App Review.
- Privacy policy URL required. Data Safety / App Privacy answers must match behavior.
- The app's App Store Connect record already exists (name: مترجم الألعاب). Bundle ID must match it.

## Definition of done for each milestone
Builds without warnings, runs on device, behavior verified by the developer, short note of what changed.
