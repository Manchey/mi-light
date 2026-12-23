# Mi Light

<img src="App/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" height="112" alt="Mi Light logo">

[![macOS Build and Release](https://github.com/Manchey/mi-light/actions/workflows/macos.yml/badge.svg)](https://github.com/Manchey/mi-light/actions/workflows/macos.yml)

A native macOS menu bar app for Xiaomi Home devices, with WidgetKit widgets and App Intents. No Home Assistant or additional runtime is required.

[简体中文](README.md)

## Preview

The following illustrations are rendered from the actual SwiftUI views with synthetic devices.

<img src="docs/screenshots/standalone-panel.png" width="950" alt="Mi Light standalone device panel">

<img src="docs/screenshots/menu-panel.png" width="440" alt="Mi Light device panel">
<img src="docs/screenshots/widget.png" width="340" alt="Mi Light medium widget">
<img src="docs/screenshots/widget-single.png" width="158" alt="Mi Light single-device widget">

<img src="docs/screenshots/environment.png" width="760" alt="Environmental trends with synthetic sample data">

<img src="docs/screenshots/scene-editor.png" width="440" alt="Custom scene editor">

<img src="docs/screenshots/standalone-panel-dark.png" width="950" alt="Mi Light dark mode">

<img src="docs/screenshots/device-icons.png" width="540" alt="Device icon picker">

## Features

- Open a resizable standalone device panel or a compact menu bar popover. Menu bar visibility, click behavior, compact display, and color or monochrome icon preferences are saved across launches. The colored icon lights up orange when a device is on. The standalone window uses a native search and refresh toolbar. On macOS 26, the menu bar popover uses a native Regular Liquid Glass window surface and system controls.
- Sign in with a Xiaomi Home QR code, discover homes, rooms and devices, and refresh cloud state. Room assignments refresh every minute and the full device list is synchronized every five minutes.
- Control power, brightness, color temperature, climate mode and target temperature, and purifier modes and speed when exposed by the device's MIoT specification.
- Compatible televisions and TV boxes support volume, mute, input selection, and shutdown where the MIoT specification exposes these controls.
- Create local scenes that combine devices across rooms, specify their desired power states, and run manual Xiaomi Home scenes.
- View current environmental readings and 24-hour trends. Readings refresh every minute and history is sampled locally every five minutes.
- Use favorites widgets or individually configurable device widgets on the desktop or in Notification Center. Power controls run in the background and show distinct on/off states.
- On macOS 26 or later, add a configurable device power control to Control Center or the menu bar.
- Toggle or set device power with App Intents and Shortcuts.
- Credentials are stored in the macOS Keychain. Widgets read a local device-state snapshot from the shared app group. Background controls submit requests to the menu bar agent through the same group and await the cloud read-back.

Device support varies by firmware and region. The first release focuses on cloud control for lights, air conditioners, air purifiers, smart plugs and compatible switches. Widgets show the last synchronized state, and macOS schedules periodic reloads. A widget command also triggers a refresh after the app completes it.

## Build and install

Download `MiLight-<version>-universal.dmg` from [GitHub Releases](https://github.com/Manchey/mi-light/releases/latest), open the disk image, and drag Mi Light.app into Applications. The universal bundle supports Apple Silicon and Intel Macs and requires no installer. The current build is ad-hoc signed and has not been notarized; macOS may require approval in System Settings → Privacy & Security on first open. Each release includes a SHA-256 checksum.


Requires macOS 14 or newer and Xcode 26. The checked-in Xcode project can be opened directly. To regenerate it from the project specification, install XcodeGen using Homebrew.

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project MiLight.xcodeproj -scheme MiLight -configuration Debug -derivedDataPath build build
mkdir -p ~/Applications
ditto build/Build/Products/Debug/MiLight.app ~/Applications/MiLight.app
open ~/Applications/MiLight.app
```

The local build is ad-hoc signed. Mi Light uses an unofficial Xiaomi cloud client API, and the MIoT device model does not itself grant authorization to use or redistribute that API. See the [Xiaomi Home terms](https://g.home.mi.com/views/user-terms.html?locale=zh-CN&type=userLicense) and [third-party notices](THIRD_PARTY_NOTICES.md). For distribution, configure a Developer ID signing identity, a registered app group and matching entitlements, sign the embedded extension and app, then notarize and staple the distribution. A Homebrew Cask is planned.

1. Open the Mi Light icon in the menu bar.
2. Select your Xiaomi Home region and scan the login QR code using Xiaomi Home.
3. Star the devices you want in favorites widgets, or choose individual devices when editing a selected-devices widget.
4. Open Notification Center using the date and time in the menu bar, choose **Edit Widgets**, search for Mi Light and add your preferred size. You can also use the desktop's Edit Widgets command.
5. On macOS 26 or later, open Control Center, choose Edit Controls, search for **Mi Light · 米家设备开关** and select a device for each power control. If the controls gallery has not refreshed after installation, open and close the desktop or Notification Center widget gallery once, then reopen Edit Controls. Small circular controls display only a symbol. The device picker uses the names and icons configured in the main Mi Light window. Control-click a control and select Medium or Large to show the device name.

Use the panel’s **…** menu to hide or restore the Mi Light menu bar icon and choose whether clicking it opens the standalone panel. You can also right-click the menu bar icon to open the standalone panel. When the icon is hidden, reopen Mi Light from Finder or Spotlight. Closing the window keeps background controls available.

Use the standalone sidebar to navigate all devices, favorites, active devices, rooms, and account settings. Device properties are directly editable on the cards. In the menu bar panel, favorites appear first, with the remaining devices grouped by room. Filter by room or status, and click the disclosure arrow to expand controls in place.

Use Command-F to search, Command-Comma for settings, and the device card context menu to move a favorite to the top. Adjust brightness and color temperature continuously with sliders. Click a device icon in the standalone panel to select a preset or enter a custom SF Symbol. Saving it updates the icon across the device panel, widgets and Control Center, including previously configured controls. Select Automatic to restore the inferred symbol.

## Local diagnostics

Open the diagnostic log folder from Settings. Rolling, local-only logs record startup, navigation, refreshes, scene and widget operations, and app responsiveness. A prolonged main-thread stall triggers a process sample. Structured events omit Xiaomi account credentials, tokens, device names and device IDs.

## Verification

GitHub Actions runs tests on Apple Silicon and Intel runners and builds a universal DMG on pushes to `main` and pull requests. A new app version on `main` is automatically published to GitHub Releases; subsequent builds of that version remain available as workflow artifacts. Update the version and build numbers in `project.yml`, regenerate the project with XcodeGen, and push to release a new version. Run `scripts/build-dmg.sh` to package locally.


```sh
xcodebuild -project MiLight.xcodeproj -scheme MiLight -configuration Debug -derivedDataPath build test
```

The tests cover favorite ordering, default widget device selection, snapshot serialization and backward compatibility, background control acknowledgement and failure, and the QR login handshake with synthetic responses. To also verify the real Xiaomi QR-ticket endpoint and decode the generated QR image, run:

```sh
TEST_RUNNER_MILIGHT_LIVE_LOGIN=1 xcodebuild -project MiLight.xcodeproj -scheme MiLight -configuration Debug -derivedDataPath build test
```

The live check does not scan the code or access an account. For UI validation, run the MiLightWidget scheme to inspect timelines in Apple's WidgetKit Simulator. A test shortcut can use the Set smart device power action to check control and read-back.

Check how many Mi Light widgets and controls are currently configured by macOS using the Debug build:

```sh
build/Build/Products/Debug/MiLight.app/Contents/MacOS/MiLight --widget-status
```

## Architecture

- `App/` contains the SwiftUI menu bar panel, account management and native cloud device coordinator.
- `Shared/` contains the widget snapshot, common presentation and App Intents.
- `Widget/` implements the WidgetKit timeline and families.
- `Controls/` implements the dedicated macOS 26 Control Center extension with a configurable device power toggle.
- `Vendor/MijiaCore/` is the pinned MIT-licensed MenuBarHome core. Mi Light uses its QR session, cloud client, discovery, MIoT spec cache and property API. The upstream source and license are retained.

No credentials, private device IDs or real household screenshots belong in this repository. Documentation previews use synthetic data, and the release build excludes development-only diagnostics.

## License

Mi Light is an independent, unofficial project for learning and technical exchange, licensed under the MIT License. See [LICENSE](LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md). Xiaomi Home is a third-party service.

### Rights-holder contact

We respect third-party intellectual property and service terms. If a rights holder believes that material in this project affects its legitimate rights, please contact the maintainer through GitHub Issues with details. We will promptly review the concern and immediately remove the relevant content or take appropriate takedown measures once the issue is confirmed.
