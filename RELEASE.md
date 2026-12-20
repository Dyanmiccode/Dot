**Fixes partial hiding after upgrading Dot.** Previous versions could leave a gap between the invisible spacer and the hollow ring. Icons in that gap stayed visible. Dot now checks for a split layout and brings its hidden controls together near the clock.

1. Right-click Dot and choose **Quit**.
2. Download **Dot-0.1.3-macOS.zip**, unzip it, replace **Dot.app** in Applications and open it.
3. Click **●** to hide the group. Click **○** to show it again.

If any app icons remain, right-click the dot or ring and choose **Hide All App Icons**. This moves Dot’s boundary towards the clock. To keep specific icons visible, use **Arrange Icons** and ⌘-drag them to the right of the arrow. Some macOS controls and indicators can remain visible.

The universal app supports Apple silicon and Intel on macOS 13 and later. It requires no Accessibility or Screen Recording permissions. It is ad hoc signed and has no Apple notarisation. If macOS blocks it, the README explains how to build from source.
