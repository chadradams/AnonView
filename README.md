# AnonView

AnonView is a personal, unofficial reader for [4chan](https://www.4chan.org/) on iPhone, iPad, and macOS. It uses 4chan as its source of boards, threads, posts, and media and is not affiliated with 4chan. The project includes a native macOS app alongside its universal iPhone and iPad app.

The app provides access to 4chan's boards, including non-work-safe content. In its current form, it is unlikely to pass App Store review because of the content available through it. It is intended to be built and run locally for personal use.

## Screenshots

### iOS

<img src="docs/screenshots/ios.png" alt="AnonView showing the animals and nature board on iOS" width="300">

### iPadOS

<img src="docs/screenshots/ipados.png" alt="AnonView showing the food and cooking board on iPadOS" width="600">

## Local setup

### Requirements
- Xcode 16+ (for running the app on iOS/macOS)
- Swift 6.1+ toolchain (for command-line build/test)

### Run locally (Xcode)
1. Open `AnonView.xcodeproj` in Xcode (from the root of your local clone).
2. Choose either `AnonView iOS` (simulator/device) or `AnonView macOS`.
3. Run the selected app target.

### CLI build with Xcode project (macOS host)
```bash
xcodebuild -project AnonView.xcodeproj -scheme "AnonView iOS" -destination "generic/platform=iOS" build
xcodebuild -project AnonView.xcodeproj -scheme "AnonView macOS" -destination "generic/platform=macOS" build
```

### Build and test locally (CLI)
From the root of your local clone:

```bash
swift build
swift test
```

## Configuration

- The Xcode app targets use `Info-iOS.plist` and `Info-macOS.plist` in `Sources/AnonView/App`; their bundle identifiers and versions come from Xcode build settings. The separate `Info.plist` is embedded by the Swift package executable and must be updated separately when its metadata changes.
- No API keys or environment variables are required.
- The app uses the public 4chan JSON API (`https://a.4cdn.org`), so outbound network access is required.
- NSFW image blurring is enabled by default and can be toggled in **Settings → Blur NSFW Images**. It is based on board and post metadata and is not a comprehensive content filter.
- Cached data can be cleared in **Settings → Clear Cache**.
