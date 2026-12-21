# Mi Light

[![macOS Build and Release](https://github.com/Manchey/mi-light/actions/workflows/macos.yml/badge.svg)](https://github.com/Manchey/mi-light/actions/workflows/macos.yml)

A native macOS menu bar app for Xiaomi Home devices, with WidgetKit widgets and App Intents. No Home Assistant or additional runtime is required.

[简体中文](README.md)

## Preview

The following illustrations are rendered from the actual SwiftUI views with synthetic devices.

<img src="docs/screenshots/standalone-panel.png" width="950" alt="Mi Light standalone device panel">

<img src="docs/screenshots/menu-panel.png" width="440" alt="Mi Light device panel">
<img src="docs/screenshots/widget.png" width="340" alt="Mi Light medium widget">

## Features

- Open a resizable standalone device panel or a compact menu bar popover. Menu bar visibility and click behavior are saved across launches. On macOS 26, the menu bar popover uses the native Liquid Glass surface and controls.
- Sign in with a Xiaomi Home QR code, discover homes, rooms and devices, and refresh cloud state.
- Control power, brightness, color temperature, climate mode and target temperature, and purifier modes and speed when exposed by the device's MIoT specification.
- Star favorite devices for small, medium and large widgets on the desktop or in Notification Center. Power controls run in the background and show distinct on/off tiles.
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

1. Open the light bulb icon in the menu bar.
2. Select your Xiaomi Home region and scan the login QR code using Xiaomi Home.
3. Star the devices you want in widgets.
4. Open Notification Center using the date and time in the menu bar, choose **Edit Widgets**, search for Mi Light and add your preferred size. You can also use the desktop's Edit Widgets command.
5. On macOS 26 or later, open Control Center, choose Edit Controls, search for **Mi Light · 米家设备开关** and select a device for each power control. If the controls gallery has not refreshed after installation, open and close the desktop or Notification Center widget gallery once, then reopen Edit Controls. Small circular controls display only a symbol. Mi Light automatically distinguishes common light fixtures and room switches; edit a control and choose from 102 preset icons, or enter any available SF Symbols system name in the Custom SF Symbol field. A valid custom name overrides the preset; otherwise the preset or inferred icon is used. Control-click a control and select Medium or Large to show the device name.

Use the panel’s **…** menu to hide or restore the Mi Light menu bar icon and choose whether clicking it opens the standalone panel. You can also right-click the menu bar icon to open the standalone panel. When the icon is hidden, reopen Mi Light from Finder or Spotlight. Closing the window keeps background controls available.

Use the standalone sidebar to navigate all devices, favorites, active devices, rooms, and account settings. Device properties are directly editable on the cards. In the menu bar panel, favorites appear first, with the remaining devices grouped by room. Filter by room or status, and click the disclosure arrow to expand controls in place.

Click a device icon in the standalone panel to select a preset or enter a custom SF Symbol. Saving it updates the icon across the device panel, widgets and Control Center, including previously configured controls. Select Automatic to restore the inferred symbol.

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
