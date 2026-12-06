# CLAUDE.md

A demo iOS browser (UIKit + WebKit) that mock-installs a Firefox add-on from addons.mozilla.org. The Xcode project `Orion.xcodeproj` is checked in. Scheme `Orion`, iOS 15+.

## Run the tests

CI (`.github/workflows/tests.yml`, workflow `Tests`) runs on macos-26 for pushes to main and pull requests. It picks the first available iPhone simulator and runs only the unit tests:

```
xcodebuild test -project Orion.xcodeproj -scheme Orion \
  -destination "platform=iOS Simulator,id=<UDID>" \
  -only-testing:OrionTests CODE_SIGNING_ALLOWED=NO
```

UI tests (`OrionUITests`) are not run in CI.

## Screenshots

The README images in `docs/` come from `OrionUITests/ScreenshotTests`, run by the manual `Screenshots` workflow (workflow_dispatch). It writes `Screenshots.xcresult`, extracts the images with `xcrun xcresulttool export attachments` and uploads them as the `screenshots` artifact.

## Rules

- When testing a loaded URL, compare scheme and host, not the full URL. WebKit adds a trailing slash.
- The address field test must put the web view in a window, or the system can suspend it and the test flakes.
- The install is a mock. The `.xpi` is downloaded but never run.
- SwiftLint runs as a build phase only if it is installed. Config is `.swiftlint.yml`.
