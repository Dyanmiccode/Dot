**Fix for clicks that appeared to do nothing on macOS 27.** Dot now uses smaller spacers that fit within the system’s menu bar limits. It recalculates their widths when a screen is added or removed. Earlier macOS versions retain the original behaviour.

### Update

1. Quit the old copy of Dot from its right-click menu.
2. Download **Dot-0.1.1-macOS.zip** below, unzip it and replace Dot in Applications.
3. Open Dot. Right-click the dot and choose **Arrange Icons**. Hold **⌘** and drag an app icon between the dot and the temporary arrow. Click the arrow to finish.
4. Click **●** to collapse the group and **○** to reveal it. On macOS 27 some icons may appear in the system overflow menu.

If the old arrangement has left the controls together, choose **Reset Dot Positions**. This resets only Dot’s items. Open Dot again from Spotlight if you need the menu and the dot is out of sight.

The universal app targets macOS 13+ on Apple silicon and Intel. It is ad hoc signed and has no Apple notarisation. If macOS blocks it, you can build it from source. Dot requires no Accessibility or Screen Recording permission.
