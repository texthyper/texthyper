# Texthyper for iOS and iPadOS

The native client for a Texthyper server: offline reading, highlights and notes, a share extension, sync. SwiftUI, Swift 6, iOS/iPadOS 26.

## Setup

You need Xcode 27 (iOS 26 SDK) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
cd ios
xcodegen generate        # writes Texthyper.xcodeproj from project.yml (the project file is gitignored)
open Texthyper.xcodeproj
```

Pick the `Texthyper` scheme and an iPhone or iPad simulator and run. On a device, signing is automatic under the team in `project.yml`; change `DEVELOPMENT_TEAM` and the `com.texthyper` bundle id prefix to your own, and keep the app and the share extension on the same app group (`group.com.texthyper`), which is where they share the token and the local store.

`project.yml` is the source of truth. Edit it, not the project in Xcode, and run `xcodegen generate` again.

### The reader module

The highlight anchoring code is shared with the web app and lives at the repo root in `reader/` (`reader.js`, `reader.css`). A build phase copies it into `Texthyper/Generated/reader/` so the app ships the same JavaScript the web reader runs.

### The Safari extension

Safari gets the same browser extension as Chrome and Firefox: `extensions/web/` at the repo root. No copy lives here. A build phase (`TexthyperSafari/copy-web-extension.sh`) copies those files into the extension bundle at build time and adds the `nativeMessaging` permission, which only Safari gets. Set `WEB_EXTENSION_DIR` to use another folder, such as a copy whose `DEFAULT_SERVER` in `api.js` points at a dev server:

```sh
cp -R ../extensions/web /tmp/web && sed -i '' 's#https://app.texthyper.com#http://localhost:3000#' /tmp/web/api.js
xcodebuild -scheme Texthyper -destination 'platform=iOS Simulator,name=iPhone 17 Pro' WEB_EXTENSION_DIR=/tmp/web build
```

It ships in two places:

- **iPhone and iPad**: `TexthyperSafari` is embedded in the app. Turn it on under Settings → Apps → Safari → Extensions; the app's Settings shows whether it is on and links there (iOS 26.2+). The extension sits in Safari's page menu, left of the address. Its native half (`SafariWebExtensionHandler`, answering through `SafariExtensionReply` in TexthyperKit) hands it the app's token from the shared keychain, so signing in to the app signs in the extension too. Logging out in the extension only forgets that token; it does not revoke it. Safari on iOS shows no extension items in its context menus, so "Save link" is Mac only.
- **Mac**: `TexthyperMac` is a one-window app that only carries `TexthyperSafariMac` (same files, same handler) and opens Safari's settings to turn it on. It has the iOS app's bundle id, so both share one App Store record (universal purchase). There is no app account on the Mac, so the extension logs in with its own emailed code. Run it from the `TexthyperMac` scheme; to load an unsigned build, use Safari → Settings → Developer → Allow unsigned extensions.

`SafariExtensionUITests` turns the extension on in the simulator's Settings, logs in from its page, saves example.com and tags it. It needs a dev server and an extension build pointed at it; see the comment in the test.

### The highlights widget

`TexthyperWidget` shows one of your highlights at random on the home or lock screen, a new one every three hours, and reloads whenever the app finishes a sync. It reads the local store in the app group, so it works offline and needs no token. It lays each candidate out at the widget's size and picks passages that show whole, down to 75% of the text size; when there are too few, the shortest of the rest are cut with an ellipsis. Tapping it opens `texthyper://articles/<id>?highlight=<id>`, which opens the article at that passage.

### Siri, Spotlight and Apple Intelligence

- **Spotlight and Siri**: articles and highlights are App Intents entities (`App/Intents/LibraryEntities.swift`) indexed with `indexAppEntities` after every sync (`SpotlightIndexer`, which keeps what it indexed in `spotlight-index.json` in the app group so only changes are sent). Tapping a result runs `OpenArticleIntent` / `OpenHighlightIntent`. The reader marks its article with `appEntityIdentifier`, and `ArticleEntity` exports its text, so Siri can act on the article on screen.
- **Shortcuts**: "Save to Texthyper" (a URL), "Read My Next Article", "Read Article Aloud" and "Open Article", with Siri phrases in `TexthyperShortcuts`.
- **Key points and Ask** (`Features/Intelligence`): Foundation Models makes 3 to 5 key points, shown above the text (outside `#article`, so highlights don't shift) and cached in `Articles/<id>/keypoints.json` per content version. Articles that fit the on-device context run there; longer ones run on Private Cloud Compute (iOS 27, needs the `com.apple.developer.private-cloud-compute` entitlement, which is in `Texthyper.entitlements` and on the App ID) and otherwise use the article's opening. Without the entitlement the framework traps, so don't remove it while that code path exists. Settings → Reading turns key points off.
- **Listen** (`Features/Listen`): `ArticleSpeaker` reads a paragraph at a time, with Now Playing and remote commands for the Lock Screen, Control Center and CarPlay. Background audio is on in `Info.plist`. It speaks through a `SpeechEngine`: `NaturalSpeech` for English articles once a natural voice is downloaded (Settings → Reading), else `SystemSpeech` (`AVSpeechSynthesizer`) in the best installed voice for the article's language, or the user's Personal Voice.
- **Natural voices** are on trial: only TestFlight and debug builds offer them, and one will stay. Both run on the Neural Engine and CPU through [FluidAudio](https://github.com/FluidInference/FluidAudio), because iOS doesn't allow the GPU with the screen locked, and are downloaded from Hugging Face into Application Support (`TexthyperVoice` in the TexthyperKit package). Teddy is [Phonon 31m](https://huggingface.co/FluidInference/pocket-tts-coreml/tree/main/phonon/phonon-31m-en) (Gradium, Apache 2.0), at the revision pinned in `Phonon`. Heart is [Kokoro 82M](https://huggingface.co/FluidInference/kokoro-82m-coreml) (hexgrad, Apache 2.0), from iOS 27 on: Core ML crashes with it on iOS 26. Update FluidAudio or a model only after trying it on a real iPhone.
- **Translate**: the reader's menu offers it when the article isn't in one of the user's languages; the Translation framework translates paragraph by paragraph on the device. It doesn't run in the simulator (Apple's limit), and the on-device model may report "not ready" for a minute or two after a simulator boots.

## Running it

### Against a Rails server

Start the Rails app (`bin/dev` in the repo root, see its README). The sign-in screen names the server in a small "Server: …" button under the form: debug builds start at `http://localhost:3000`, release builds at `https://app.texthyper.com`. Tap it to type another address, such as your own server's (a bare host gets `https://`; plain `http://` only works for localhost, `.local` names and IP addresses, which is all App Transport Security allows). The address is kept after signing out, and the share extension and the Safari extension use it too. Enter your email; the six-digit code from the login email (in development, the letter opener) signs you in and creates the account if it is new. The token is stored in the keychain, shared with the share extension.

### Without a server

Debug builds have a "Bundled fixtures" data source on the sign-in screen (also `--fixtures` as a launch argument): a demo account with nine articles, folders, tags, highlights and notes that lives in the app's process. Its articles are public-domain texts taken from Standard Ebooks and Wikisource (Thoreau, William James, Muir, Butler, Crane, Morris and Walker, Seneca in Gummere's translation, Fannie Farmer's cookbook), so no publisher's text is in the repo. Everything works against it, including the share extension (its saves queue locally and appear after the app's next sync), so the app can be developed and demoed with nothing else running.

Launch arguments in debug builds: `--fixtures` (`--fixtures screenshots` for the screenshot account, see below; `--fixtures large` for those essays cloned into a 7,000-article library, the size of an Instapaper import, with a quarter-second round trip per sync page so `--reset` shows a first sync as it looks against the server), `--server <url>`, `--reset` (wipe the local store and downloaded articles), `--sign-out`, `--open <article id>`, `--hitches` (log main-thread stalls, see Performance).

## Layout

```
ios/
  project.yml              XcodeGen spec: app, share extension, tests
  Texthyper/               the app (SwiftUI)
    Fonts/                 Literata and Instrument Serif, with their licenses
    App/                   AppModel (sign-in, sync, actions), root and split views
    Features/              SignIn, Sections, Articles, Reader, Notes, Settings
  TexthyperShare/          share extension: ShareExtension.js reads the page, SavedSheetView is the card
  TexthyperSafari/         Safari web extension: native handler, plists, the script that copies extensions/web in
  TexthyperMac/            the Mac app that carries the Safari extension on macOS
  TexthyperWidget/         home and lock screen widget: a random highlight, read from the shared store
  TexthyperKit/            local Swift package used by both targets
    API/                   DTOs, APIClient protocol, HTTPAPIClient, FixtureAPIClient (+ Fixtures/account.json)
    Auth/                  keychain, ServerSettings
    Store/                 SwiftData models, ArticleStorage (article HTML and images on disk)
    Sync/                  LocalChanges (outbox), Merge (server → store), SyncEngine
  TexthyperTests/          app tests (reader page, the JS bridge in a real WKWebView)
  TexthyperUITests/        the loops: reading flow, share sheet from Safari, against a real server
```

How sync works: every local edit is applied to the store at once and queued as a `PendingChange`. `SyncEngine.sync()` pushes the queue in order (`POST`/`PATCH`/`DELETE`), then pulls `GET /sync?since=<cursor>` until `has_more` is false and merges: the server owns every field except the ones a still-queued local change touched; records deleted locally are not resurrected; tombstones cascade. Article bodies and images are downloaded after the pull (and on open) so reading works offline. Records created offline get a `local-…` id that is swapped for the server's when the upload succeeds.

## Tests

```sh
# unit tests: TexthyperKit (merge rules, sync engine, DTOs) and the app (reader page, bridge)
xcodebuild -scheme Texthyper -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

# UI tests against the bundled fixtures, including the share extension from Safari
xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

# the same, plus the loops against a running Rails server (sign in, read, highlight, save a link; highlight offline, upload when back).
# TH_CODE must be a code the server accepts: set app_review.email/code in the Rails development credentials and use that account.
TEST_RUNNER_TH_SERVER=http://localhost:3000 TEST_RUNNER_TH_EMAIL=me@example.com TEST_RUNNER_TH_CODE=123456 \
  xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Run `ReadingFlowUITests` on an iOS 26 simulator as well as the newest one before a release: the app supports iOS 26, and SwiftUI behaves differently there. 1.3.2 and 1.3.3 froze on every article on iOS 26 and worked on iOS 27.

The UI tests attach screenshots; export them with `xcrun xcresulttool export attachments --path <result bundle> --output-path <dir>`.

## Performance

A large library is where the app gets slow: anything that reads the whole library in a view body runs again on the main thread every time any article is saved, and a sync or scrolling an article saves often. So views don't: the sidebar counts in the background after saves (`LibraryCounts`), the article list fetches a page at a time and searches in the store, and the reader saves progress when scrolling pauses.

`PerformanceUITests` scrolls an article in the `large` fixture account during the first sync and again once the library is in, with `--hitches` on, which logs every five seconds how long the main thread stalled. The numbers go to the log, not the test result; build with optimization so they're close to a release build:

```sh
xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' SWIFT_OPTIMIZATION_LEVEL=-O build-for-testing
xcrun simctl spawn booted log stream --predicate 'category == "hitches"' &
xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
  -only-testing:TexthyperUITests/PerformanceUITests/testScrollDuringFirstSync test-without-building
```

About a minute of scrolling stalled the main thread for 35 to 40 seconds before this work (TXT-25) and 1 to 3 seconds after; the steady one or two stalls of under 100 ms every five seconds that remain are XCTest reading the screen to drive the swipes. To see where the time goes, attach the Time Profiler while the test runs (`xcrun xctrace record --template 'Time Profiler' --device <simulator id> --attach Texthyper --time-limit 15s`).

## Screenshots

The App Store listing and the homepage use the same shots, from `ScreenshotUITests` against a second fixture account, `Fixtures/screenshots.json`: public-domain essays (Thoreau, Emerson, Bennett, Woolf, Stevenson, from Standard Ebooks and Project Gutenberg) with highlights and notes, so no publisher's text ends up in marketing. The thumbnails are Unsplash photos served by picsum.photos, as in the demo account.

```sh
scripts/screenshots                     # iPhone 18 Pro Max and iPad Pro 13-inch (M5), light and dark
scripts/screenshots "iPhone 18 Pro"     # any other simulator
```

The script sets the simulator to US English, pins the status bar to 9:41 with full bars, shoots iPads in landscape and writes `build/screenshots/<simulator>/<light|dark>/`. Uninstall the app from the simulator first: reader settings left by other tests show in the shots. The share shot is Safari's share sheet; Safari can take minutes to go idle, and the test sometimes fails at its Share button.

The shots the App Store images are drawn from are committed in `AppStore/screenshots/`. `AppStore/store-images/store-images.mjs` draws the images: framed iPhone (1320×2868), iPad (2752×2064) and iPhone Duo screenshots, the product page header (3840×1646) and its 10-second video, and a search results image (3840×2560).

```sh
cd AppStore/store-images && npm i --no-save puppeteer-core && node store-images.mjs   # writes out/; needs Google Chrome and ffmpeg
```

The iPhone Duo has its own simulator runtime, which `xcodebuild -downloadPlatform iOS` installs beside the other one. It boots folded; Device Hub's Closed and Open buttons (under the device) fold and unfold it. Unfolded, `scripts/screenshots "iPhone Duo"` shoots the inner display. Folded, the test shoots the wrong display, so shoot the cover from outside: `xcrun simctl io <udid> screenshot --display=LCD`, with `--open <id>` to start in an article. Its Safari has no reachable Share button, so the share test skips there. App Store Connect takes 1398×2034 for the cover and 2853×2007 for the inner display.

## TestFlight

App Store Connect app `6827296855` (Texthyper, `com.texthyper.app`, SKU `texthyper-ios`). GitHub Actions builds the iOS app and the Mac app and uploads both to TestFlight on every push to main that changes the apps: anything in `ios/` (except docs, `AppStore/` and the screenshots script), `reader/` or `extensions/web/`. The workflow is "iOS TestFlight" (`ios-testflight.yml`); it is not part of the public copy of the code. The "Internal Testers" group has access to all builds, so a build is installable once Apple has processed it.

- **Version**: `MARKETING_VERSION` in `project.yml`. When Apple has already approved that version it takes no more builds, so the run builds the next patch version instead (`1.1.0` approved: `1.1.1`). `scripts/ci-check-version-open.sh <version>` is that check.
- **Build number**: the commit count, the same for iOS and Mac. Each upload also gets a tag, `ios-build-<version>-<build>`, so a build in App Store Connect leads back to its commit.
- **Releases**: a commit whose message starts with `Release iOS v` is skipped; push the tag `ios-v<version>` on it and that builds exactly that version. The same workflow can be started by hand with a version and build number.
- **Beta builds**: builds from main and manual runs are for testers (`RELEASE_CHANNEL=Beta`). They carry `AppIconBeta`, show a welcome sheet once, and have a Send Feedback button above the articles and in Settings that emails hello@texthyper.com (`Features/Beta`). `--beta` shows all but the icon in a debug build.
- **Never submit a beta build to the App Store**, Apple rejects them. Push an `ios-v<version>` tag on the same commit, which builds it with the normal icon and no beta notice.
- **Test notes**: `asc builds test-notes create --build-id <id> --locale en-US --whats-new "..."`.

Signing is manual, so no run mints certificates. Release signs with the "Texthyper App Store", "Texthyper Share App Store" and "Texthyper Safari App Store" profiles (one Apple Distribution certificate, all three profiles carry `group.com.texthyper`), and the Mac app with "Texthyper Mac App Store" and "Texthyper Safari Mac App Store" (Mac App Store profiles on the same certificate). The Mac app goes to the same App Store record as a `.pkg`, signed with a "3rd Party Mac Developer Installer" identity (the Mac Installer Distribution certificate); `scripts/ci-macos-build.sh` does that part. Its App Store screenshots are the 1280×800 extension shots in `extensions/store/`.

The certificates, the profiles and the App Store Connect API key are repository secrets. When a profile is regenerated or a certificate renewed, the `testflight-secrets.sh` script beside the workflow sets them again.

To archive on a Mac instead, `asc profiles download` + `asc profiles local install` puts the profiles there; then it is the same `xcodebuild archive` and `-exportArchive` with `ExportOptions.plist` (iOS, scheme `Texthyper`) or `ExportOptionsMac.plist` (Mac, scheme `TexthyperMac`) that the workflow runs.

### Screen sizes

The layout branches only on the horizontal size class, never on the device or the orientation, so it adapts to whatever window it gets: a column split with a sidebar and an inspector where the width is regular (iPad, iPhone Duo open), a stack with bottom-bar tools and half-height sheets where it is compact (iPhone, iPhone Duo closed). The reader keeps the text clear of the side safe-area insets so a vertical bar or rail never covers it. There is no iPhone Duo simulator in Xcode 27.0 (it ships with 27.1); the iPad mini is the closest stand-in for the inner display.

Where the reader is at least 700 points wide, 500 tall and wider than tall (the iPhone Duo open, an iPad in landscape; not an iPhone on its side), it can show the article as two pages side by side, turned with a swipe or a tap on a page's edge: "Two Pages" in Text Settings, on by default on the iPhone Duo and off on an iPad, with "Page Turn Animation" beside it. The list steps aside when an article opens and the bars hide, status bar included, so the pages have the whole window, one either side of the Duo's fold (the middle of the window; UIKit's `UIHingeInteraction` reports the hinge's angle, not where it is). A tap on the middle of the pages brings the bars back over them (they don't move the text; `barBacking` blanks the paper under them), and the next tap hides them. The pages are CSS columns in the reader's own page (`ReaderPage`), so highlights and the reading position work as in one column. In two pages a sideways slide turns the page instead of highlighting; a long press still selects.

The page-turn animation is UIKit's page curl: `PageTurner` keeps a `UIPageViewController` (spine in the middle, double-sided) over the web view, hidden except while a page turns, and gives it pictures of the web view as its pages. The pictures of the pair showing and of the pairs before and after it are taken ahead of time, the neighbours while the picture of the current pair covers the web view (`texthyper.peek` shows another pair without going there), and again whenever the pages change (`laidOut` from the page, a highlight painted or removed). The curl's drag recognizer sits on the web view; when the pictures aren't ready, or the animation is off, a swipe slides the next pair in instead. `TwoPagesUITests` covers the layout (it skips where there is no room, so run it on an iPad or an open Duo; unfold a Duo simulator with `axe hinge set open`).

`LayoutUITests` walks the list, the reader, the highlights panel and Text Settings in both orientations and checks every panel opens and closes. XCTest's own screenshots come out rotated in landscape, so to look at the screens hold each one and shoot from outside:

```sh
TEST_RUNNER_TH_PAUSE=4 xcodebuild -scheme TexthyperUITests -destination 'platform=iOS Simulator,name=iPad mini (A17 Pro)' \
  -only-testing:TexthyperUITests/LayoutUITests test &
while sleep 1; do xcrun simctl io booted screenshot "shot-$(date +%s).png"; done
```
