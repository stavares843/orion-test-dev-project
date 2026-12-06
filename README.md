# orion-test-dev-project

A small take-home style demo: an iOS browser built with UIKit and WebKit that "installs" a Firefox add-on ([Top Sites Button](https://addons.mozilla.org/en-US/firefox/addon/top-sites-button/)) from addons.mozilla.org. The install is a mock, since WebKit cannot run Firefox extensions.

https://user-images.githubusercontent.com/29093946/228093990-c50815b2-0d1b-49ed-8999-bbb2c709789c.mov

## What it does

- Opens the add-on page in a `WKWebView` with a desktop Firefox user agent, so the site shows its "Add to Firefox" button.
- Injects a user script that relabels that button "+ Add to Orion" and sends the `.xpi` link to the app when tapped.
- Downloads the `.xpi` into `Application Support/Extensions` and shows a Top Sites page (a fixed list of 10 sites, not the real `topSites` API).
- Basic browser chrome: back, address bar (adds `https://` when missing), new tab, error alerts on failed loads.

<img width="486" alt="Screenshot of the Top Sites page" src="https://user-images.githubusercontent.com/29093946/228094133-255bf398-79f3-4217-8e96-ac86c8bb4c6a.png">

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

Unit tests cover URL normalization, the user agent, the injected script, message handler registration, view controller release (no retain cycle) and saving the downloaded file. UI tests (`OrionUITests`) check the browser chrome and run from Xcode. CI runs the unit tests on pushes to `main` and on pull requests.

## Limitations

- The add-on is downloaded but never executed, and the Top Sites list is hardcoded.
- The install button hook depends on addons.mozilla.org markup and may break if the site changes.
- Tabs are a navigation stack, not real tabs.
