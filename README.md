# orion-test-dev-project

A small take-home style demo: an iOS browser built with UIKit and WebKit that "installs" a Firefox add-on ([Top Sites Button](https://addons.mozilla.org/en-US/firefox/addon/top-sites-button/)) from addons.mozilla.org. The install is a mock, since WebKit cannot run Firefox extensions.

<p>
  <img width="260" alt="Browser showing the Top Sites Button add-on page with the + Add to Orion button" src="docs/screenshot-browser.png">
  <img width="260" alt="Install sheet asking to add Top Sites Button, with Cancel and Install buttons" src="docs/screenshot-install-sheet.png">
  <img width="260" alt="Native Top Sites grid with the add-on installed banner" src="docs/screenshot-top-sites.png">
</p>

## What it does

- Opens the add-on page in a `WKWebView` with a desktop Firefox user agent, so the site shows its "Add to Firefox" button.
- Injects a user script that relabels that button "+ Add to Orion" and sends the `.xpi` link and add-on name to the app when tapped.
- Asks first in a bottom sheet (name, source, file size, download progress, Cancel and Install). Install downloads the `.xpi` into `Application Support/Extensions`.
- Then shows a native Top Sites grid (a fixed list of 10 sites, not the real `topSites` API) with a banner to remove the add-on. Tapping a site opens it in the browser.
- Browser chrome is a floating bar at the bottom: back, an address field that shows the host until you edit it (adds `https://` when missing, searches otherwise), and new tab. Light and dark mode.

## Requirements

- Xcode 15 or later
- iOS 15.0 or later (simulator or device)
- Optional: [SwiftLint](https://github.com/realm/SwiftLint), run as a build phase if installed

## Build and run

Open `Orion.xcodeproj`, pick the `Orion` scheme and an iPhone simulator, then Run. To run on a device, choose your own team under Signing & Capabilities.

## Tests

```sh
xcodebuild test -project Orion.xcodeproj -scheme Orion \
  -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:OrionTests
```

Unit tests cover URL normalization, host display, search fallback, the user agent, the injected script, install message parsing, message handler registration, view controller release (no retain cycle), saving the downloaded file, the install sheet text and the Top Sites grid. UI tests (`OrionUITests`) check the browser chrome and run from Xcode. The README screenshots come from `ScreenshotTests`, run by the manual Screenshots workflow. CI runs the unit tests on pushes to `main` and on pull requests.

## Limitations

- The add-on is downloaded but never executed, and the Top Sites list is hardcoded.
- The install button hook depends on addons.mozilla.org markup and may break if the site changes.
- Tabs are a navigation stack, not real tabs.
