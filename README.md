<p align="center">
  <img src="Dot/Assets.xcassets/AppIcon.appiconset/dot-128@2x.png" width="112" height="112" alt="Dot app icon">
</p>

<h1 align="center">Dot</h1>

<p align="center">
  Hide menu bar icons behind a single dot. Click again to bring them back.
</p>
<p align="center">
  <a href="https://github.com/Dyanmiccode/Dot/releases/latest">Download the latest release</a>
  &nbsp; · &nbsp; <a href="#arrange-your-icons">Set up your menu bar</a>
  &nbsp; · &nbsp; <a href="#build-from-source">Build from source</a>
</p>

![Diagram of the menu bar with the dot ahead of three app icons when expanded, and directly before Wi-Fi when collapsed](docs/menu-bar.svg)

Dot is a small, native menu bar manager for **macOS 13 Ventura and later**. It puts an 11-point dot at the left edge of your group and leaves the icons you use most on the right. There’s no permanent divider, Dock icon or settings window.

## Install

1. Open [Releases](https://github.com/Dyanmiccode/Dot/releases) and download the macOS ZIP under **Assets**.
2. Double-click the ZIP in Finder. Drag **Dot.app** to **Applications**.
3. Open Dot. Look for a small dot in the menu bar.

The release build targets Apple silicon and Intel. It uses an ad hoc signature and is not notarised by Apple. If Gatekeeper stops the download from opening, you can [build it locally with Xcode](#build-from-source).

To verify the downloaded ZIP, save its matching SHA-256 file to the same folder. For the first release, run this from that folder in Terminal.

```sh
shasum -a 256 -c Dot-0.1.0-macOS.zip.sha256
```

## Arrange your icons

1. **Right-click the dot** and choose **Arrange Icons**. A temporary left-pointing arrow appears. Auto-hide pauses.
2. **Hold ⌘ and drag** each icon you want to hide into the space between the dot and the arrow. Keep the dot at the far left of the group. Move anything you always want visible to the right of the arrow.
3. **Click the arrow or the dot** to finish arranging. The arrow disappears.
4. **Click the dot** to hide the group. Click it again to reveal the icons in place.

The temporary arrow marks the right edge of the hidden area. **Everything to its left can be pushed off screen**, including any icons further left than the dot. Some system items have fixed positions.

## Controls

| Gesture or menu item | What happens |
| --- | --- |
| Click the dot | Hide or reveal your icons. The dot moves with the group. |
| Right-click or Control-click | Open the menu. |
| Arrange Icons | Show the temporary placement guide. Click it when finished. |
| Auto-hide after 5 seconds | Start a five-second timer when you reveal the icons. The timer pauses while Dot’s menu is open or you’re arranging icons. |
| Launch at Login | Ask macOS to open Dot when you sign in. A dash means macOS is waiting for your approval. Select it again to open Login Items in System Settings. |
| Quit | Remove Dot and its spacer so macOS can show the icons again. |

### If you can’t see the dot

Open Dot again from **Spotlight** or **Applications**. Its menu will appear at the pointer. From there you can hide or show the group, enter arrangement mode or quit. Switching to Finder can also free space when an app has long menus.

A display notch limits how many icons macOS can fit. If a group is too wide, some icons may remain out of sight even when expanded. Try a smaller group or a display with more room. If a click hides nothing, use **Arrange Icons** to check where the icons sit.

## How it works

Dot uses Swift, AppKit and Service Management. It has three native status items and draws only one dot at a time. In the expanded state the leading item displays the dot. On collapse a blank spacer expands to 10,000 points, pushing items on its left out of view. The control to its right then displays the dot so you can reopen the group.

Dot changes the widths in one pass to avoid repeatedly shifting the menu bar. It leaves spacing and placement to macOS, which can change between system versions. The spacer technique relies on menu bar layout behaviour. Apps continue running while their icons are hidden.

## Privacy

The app runs in the App Sandbox with no network entitlement, analytics, screen capture or Accessibility permission. It saves the auto-hide preference locally and uses named status items so macOS can remember their positions. Launch at Login uses `SMAppService.mainApp`.

## Build from source

**With Apple’s Command Line Tools** you can build a native copy for your Mac without installing the full Xcode app. In Terminal, go to the downloaded project folder and run the following command. If you need the tools, install them with `xcode-select --install` first.

```sh
bash "Build Dot.command"
```

Finder will reveal the resulting **Dot.app**. Drag it to Applications.

**With Xcode 15 or newer**, follow these steps. There are no external packages to fetch.

1. Clone or download this repository and open **Dot.xcodeproj**.
2. Select the **Dot** scheme and **My Mac**.
3. Press **⌘R**. The menu bar dot is the app’s interface.

For a universal release build, run the following from the project folder.

```sh
bash scripts/build.sh
```

The script runs the Swift state tests, builds with Xcode, verifies the two processor architectures and signature, and writes the ZIP and checksum to `dist/`. To run just the state tests with a Swift toolchain, use `bash scripts/test.sh`.

## Remove Dot

Turn off **Launch at Login**, choose **Quit** and move Dot from Applications to the Bin. No background helper needs to be removed.
