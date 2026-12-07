# Texthyper for Android

The native client for a Texthyper server on Android phones, tablets and foldables: offline reading, highlights and notes, a share target, sync. Kotlin, Jetpack Compose, Android 10 (API 29) and up.

## Setup

You need JDK 21 and the Android SDK. With Homebrew:

```sh
brew install openjdk@21 android-commandlinetools
export JAVA_HOME=/opt/homebrew/opt/openjdk@21 ANDROID_HOME=$HOME/Library/Android/sdk
yes | sdkmanager --sdk_root=$ANDROID_HOME "platform-tools" "emulator" "cmdline-tools;latest" \
  "platforms;android-36" "system-images;android-36;google_apis_playstore;arm64-v8a"
$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager create avd -n texthyper \
  -k "system-images;android-36;google_apis_playstore;arm64-v8a" -d pixel_8
```

Gradle downloads the rest (compile SDK 37, build tools) on the first build. Android Studio works too: open `android/`.

```sh
cd android
./gradlew :app:assembleDebug          # app/build/outputs/apk/debug/app-debug.apk
./gradlew :app:installDebug           # onto the running emulator or a USB device
./gradlew :app:testDebugUnitTest      # unit tests (Robolectric, no device needed)
./gradlew :app:assembleRelease        # minified; debug-signed unless the upload key is set
bin/bundle-release                    # the Play upload bundle, signed with the upload key from 1Password
```

The Play Store screenshots and graphics are in `store/`.

### Against the local Rails app

Debug builds default to `http://app.localhost:3000`, the app host of `bin/dev`. Forward the port from the device to the Mac once per emulator boot or USB connection:

```sh
adb reverse tcp:3000 tcp:3000
```

Without it, or with Rails stopped, the app says "Couldn't reach app.localhost:3000" and keeps saved links and edits queued until the server answers.

The app resolves any `*.localhost` name to the device's loopback (`LocalhostDns`), so API calls, images and the Active Storage proxy all reach the Mac. Debug builds allow plain HTTP (`src/debug/res/xml/network_security_config.xml`); release builds don't, and default to `https://app.texthyper.com`. The server address can be changed on the sign-in screen.

Sign-in codes land in letter_opener (`tmp/letter_opener/`), or print one with `bin/rails runner 'puts LoginCode.generate_for(User.find_by!(email_address: "me@example.com"))'`.

To share a link into the app from the command line:

```sh
adb shell am start -a android.intent.action.SEND -t text/plain \
  --es android.intent.extra.TEXT "https://example.com/post" -n com.texthyper.app/.share.ShareActivity
```

### The reader module

The reader is a WebView running the shared `reader/reader.js` and `reader.css` from the repo root, unchanged. A Gradle task (`copyReaderAssets`) copies them, with Literata, Geist and Instrument Serif from `vendor/fonts/`, into the APK's assets at build time. Pages load from `https://appassets.androidplatform.net` through `WebViewAssetLoader`: `/assets/` serves those files, `/bridge/bridge.js` the glue between `Reader` and Kotlin, and `/articles/<id>/images/` the offline images (fetched and kept on first view if the sync hasn't downloaded them yet).

## Layout

- `api/` the `/api/v1` client (OkHttp, kotlinx.serialization) and its DTOs.
- `data/` the offline store: Room entities and DAO, `ArticleStorage` (bodies and images as files), `LocalChanges` (the outbox), `Merge` and `SyncEngine`. Same rules as the iOS kit: queued local edits win for the fields they touch, local deletes are not resurrected, tombstones cascade, `local-` ids are swapped on upload.
- `auth/Session` the server address and the token, encrypted with a Keystore key.
- `ui/` Compose screens: sign-in, library (sections drawer, list, sheets), reader, notes, settings. At 840dp and wider the app shows sections, list and reader side by side.

No screen loads the whole library. Room re-runs a query whenever its table changes, and a sync or a saved reading position changes `articles` often, so with an Instapaper-sized library (7,000 articles) anything that reads every row stalls the app. The list asks for a window that grows as it scrolls (`ArticleListQuery`: section, search and sort in SQL), the drawer's counts are counted by SQLite (`libraryCounts`), and Notes joins the titles it needs.
- `share/ShareActivity` the share target and its Saved card.
- `AppContainer` wires it up; sync runs on launch and foreground, after edits (debounced), hourly through WorkManager, and once the network is back after an offline failure.
