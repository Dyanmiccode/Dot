**Fixes a macOS 27 bug where clicking the filled dot left the icons visible.** When macOS restored the controls in a different order, Dot could reset them on every click. Dot now uses their positions to keep the reveal button on the clock side. A normal click never opens setup.

### Install

1. Right-click the old dot and choose **Quit**.
2. Download **Dot-0.1.2-macOS.zip**, unzip it and replace **Dot.app** in Applications.
3. Open Dot. Click **●** to hide the icons and **○** to show them again.

You can keep your existing arrangement. If the circle changes and no icons move, right-click **Arrange Icons**. Hold **⌘** and drag a movable app icon between the dot and the temporary arrow. Click the dot to hide it straight away. Some system icons have fixed positions.

The universal app supports Apple silicon and Intel, macOS 13 and later. It runs in the App Sandbox without Accessibility or Screen Recording permission. It is ad hoc signed and has no Apple notarisation. If macOS blocks it, you can build from source using the instructions in the README.
