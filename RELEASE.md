**Dot puts one small control in front of the apps you want to hide.** Click it to clear room in your menu bar, then click again to bring the icons back.

### Install

The universal build targets **macOS 13 Ventura and later** on Apple silicon and Intel.

- **Prebuilt app** — Download **Dot-0.1.0-macOS.zip** under Assets, unzip it and move Dot to Applications. The ZIP and its SHA-256 file are attached automatically once the Mac build and launch check pass.
- **Build locally** — Download **Source code (zip)**, unzip it and open **Dot.xcodeproj** in Xcode. Select My Mac and press ⌘R. If you have only Apple’s Command Line Tools, run `bash "Build Dot.command"` from the unzipped project folder and Finder will reveal the app.

The prebuilt app is ad hoc signed and has no Apple notarisation. If macOS blocks it, you can build from source with Xcode. The matching SHA-256 file lets you check the download.

### First use

1. Right-click the dot and choose **Arrange Icons**.
2. Hold **⌘** and drag the icons you want to hide between the dot and the temporary arrow.
3. Click the arrow to finish. Click the dot to hide or reveal the group.

Right-click for **Auto-hide after 5 seconds**, **Launch at Login** or **Quit**. Dot has no Dock icon and requests no Accessibility or Screen Recording permission.

The spacer hides everything to its left. Put items you want to keep visible to the right of the arrow. If an app’s menus or a notch crowd out the dot, open Dot again from Spotlight to reach its controls.
