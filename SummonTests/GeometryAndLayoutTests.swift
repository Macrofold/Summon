import XCTest
@testable import Summon

final class GeometryAndLayoutTests: XCTestCase {
    // A06 & §5.2: Shift-to-grid 16-pt snapping
    func testShiftToGridSnapping() {
        XCTAssertEqual(GeometryAdapter.snapToGrid(CGPoint(x: 7, y: 9)), CGPoint(x: 0, y: 16))
        XCTAssertEqual(GeometryAdapter.snapToGrid(CGPoint(x: 23, y: 31)), CGPoint(x: 16, y: 32))
        XCTAssertEqual(GeometryAdapter.snapToGrid(CGPoint(x: 48, y: 64)), CGPoint(x: 48, y: 64))
    }

    // A05 & §5.4: Smaller display non-destructively clamps position & oversized size; large display restores exact frame
    func testDisplaySizeAdaptationIsNonDestructive() {
        let stored = CGRect(x: 1400, y: 850, width: 500, height: 400)
        let smallDisplay = CGSize(width: 1024, height: 640)
        let largeDisplay = CGSize(width: 2560, height: 1440)

        let adaptedSmall = GeometryAdapter.adaptedCardFrame(stored: stored, usableSize: smallDisplay)
        XCTAssertLessThanOrEqual(adaptedSmall.maxX, smallDisplay.width - GeometryAdapter.screenMargin)
        XCTAssertLessThanOrEqual(adaptedSmall.maxY, smallDisplay.height - GeometryAdapter.screenMargin)
        XCTAssertGreaterThanOrEqual(adaptedSmall.minX, GeometryAdapter.screenMargin)
        XCTAssertGreaterThanOrEqual(adaptedSmall.minY, GeometryAdapter.screenMargin)

        // Oversized card temporarily shrinks to fit tiny display
        let huge = CGRect(x: 20, y: 20, width: 1200, height: 900)
        let adaptedTiny = GeometryAdapter.adaptedCardFrame(stored: huge, usableSize: CGSize(width: 600, height: 400))
        XCTAssertLessThanOrEqual(adaptedTiny.width, 600 - GeometryAdapter.screenMargin * 2)
        XCTAssertLessThanOrEqual(adaptedTiny.height, 400 - GeometryAdapter.screenMargin * 2)

        // Returning to large display restores exact original coordinates
        let restored = GeometryAdapter.adaptedCardFrame(stored: stored, usableSize: largeDisplay)
        XCTAssertEqual(restored, stored)
    }

    // §5.3: Minimum card size (64 × 48) and master list minimum (260 × 200)
    func testMinimumDimensionsEnforced() {
        let tiny = GeometryAdapter.adaptedCardFrame(
            stored: CGRect(x: 20, y: 20, width: 10, height: 10),
            usableSize: CGSize(width: 1440, height: 900)
        )
        XCTAssertEqual(tiny.size, Card.minimumSize)

        let tinyMaster = GeometryAdapter.adaptedMasterListFrame(
            stored: CGRect(x: 20, y: 20, width: 80, height: 80),
            usableSize: CGSize(width: 1440, height: 900)
        )
        XCTAssertEqual(tinyMaster.size, Profile.minimumMasterListSize)
    }

    // A08 & §6.2: Description popover appears below card normally and flips above near bottom screen edge
    func testDescriptionPopoverFlipsAtBottomEdge() {
        let usable = CGSize(width: 1280, height: 800)
        let topCard = CGRect(x: 100, y: 100, width: 240, height: 120)
        let belowRect = GeometryAdapter.floatingDescriptionFrame(
            cardFrame: topCard,
            preferredSize: CGSize(width: 260, height: 90),
            usableSize: usable
        )
        XCTAssertGreaterThan(belowRect.minY, topCard.maxY)

        let bottomCard = CGRect(x: 1100, y: 660, width: 240, height: 120)
        let aboveRect = GeometryAdapter.floatingDescriptionFrame(
            cardFrame: bottomCard,
            preferredSize: CGSize(width: 260, height: 90),
            usableSize: usable
        )
        XCTAssertLessThan(aboveRect.maxY, bottomCard.minY)
        XCTAssertLessThanOrEqual(aboveRect.maxX, usable.width - GeometryAdapter.screenMargin)
    }

    // §6.2: 32 user-perceived grapheme limit never splits composed Unicode or emoji ZWJ sequences
    func testUnicodeGraphemeDisplayLimit() {
        let exact32 = String(repeating: "a", count: 32)
        XCTAssertEqual(UnicodeDisplayLimiter.truncate(exact32), exact32)

        let composed = String(repeating: "e\u{0301}", count: 35) // 35 composed é graphemes
        let truncated = UnicodeDisplayLimiter.truncate(composed, maxGraphemes: 32)
        XCTAssertEqual(truncated.count, 32)
        XCTAssertTrue(truncated.hasSuffix("…"))

        let emojis = String(repeating: "👨‍👩‍👧‍👦", count: 34)
        let truncEmoji = UnicodeDisplayLimiter.truncate(emojis, maxGraphemes: 32)
        XCTAssertEqual(truncEmoji.count, 32)
        XCTAssertTrue(truncEmoji.hasSuffix("…"))
    }

    // §6.4: Curated palette presets & WCAG contrast checks
    func testCuratedPalettePresetsAndContrast() {
        XCTAssertEqual(ColorPalette.presets.count, 10)
        XCTAssertEqual(ColorPalette.porcelain.backgroundHex, "#F5F2EC")
        XCTAssertEqual(ColorPalette.porcelain.foregroundHex, "#332F2A")
        XCTAssertEqual(ColorPalette.midnight.backgroundHex, "#242A38")
        XCTAssertEqual(ColorPalette.midnight.foregroundHex, "#F2F4F8")

        for preset in ColorPalette.presets {
            let ratio = ColorPalette.contrastRatio(foregroundHex: preset.foregroundHex, backgroundHex: preset.backgroundHex)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "Preset \(preset.name) should meet WCAG AA 4.5:1 contrast")
        }

        XCTAssertTrue(ColorPalette.isLowContrast(foregroundHex: "#CCCCCC", backgroundHex: "#DDDDDD"))
    }

    // Native macOS 8-edge/corner window resizing anchors opposite edges & enforces minimum bounds
    func testEightEdgeWindowResizing() {
        let usable = CGSize(width: 1280, height: 800)
        let start = CGRect(x: 200, y: 200, width: 240, height: 140)

        // Top-left drag inward shrinks width/height while pinning bottom-right corner (440, 340)
        let tlShrink = GeometryAdapter.resizedRect(
            from: start,
            edge: .topLeft,
            delta: CGSize(width: 40, height: 30),
            minSize: Card.minimumSize,
            usableSize: usable
        )
        XCTAssertEqual(tlShrink, CGRect(x: 240, y: 230, width: 200, height: 110))

        // Dragging top-left far past minimum size stops cleanly at minimumSize with bottom-right anchored
        let tlClamp = GeometryAdapter.resizedRect(
            from: start,
            edge: .topLeft,
            delta: CGSize(width: 500, height: 500),
            minSize: Card.minimumSize,
            usableSize: usable
        )
        XCTAssertEqual(tlClamp.size, Card.minimumSize)
        XCTAssertEqual(tlClamp.maxX, start.maxX)
        XCTAssertEqual(tlClamp.maxY, start.maxY)

        // Bottom-right drag expands cleanly while pinning top-left corner
        let brExpand = GeometryAdapter.resizedRect(
            from: start,
            edge: .bottomRight,
            delta: CGSize(width: 60, height: 50),
            minSize: Card.minimumSize,
            usableSize: usable
        )
        XCTAssertEqual(brExpand, CGRect(x: 200, y: 200, width: 300, height: 190))

        // Left edge drag clamps to screenMargin without crossing 0
        let leftClamp = GeometryAdapter.resizedRect(
            from: start,
            edge: .left,
            delta: CGSize(width: -400, height: 0),
            minSize: Card.minimumSize,
            usableSize: usable
        )
        XCTAssertEqual(leftClamp.minX, GeometryAdapter.screenMargin)
        XCTAssertEqual(leftClamp.maxX, start.maxX)

        // Shift + Drag resize snaps moving edges to 16-pt grid while anchoring opposite edges
        let snapped = GeometryAdapter.resizedRect(
            from: CGRect(x: 192, y: 192, width: 240, height: 144),
            edge: .bottomRight,
            delta: CGSize(width: 23, height: 39),
            minSize: Card.minimumSize,
            usableSize: usable,
            snapToGrid: true
        )
        XCTAssertEqual(snapped.maxX.truncatingRemainder(dividingBy: GeometryAdapter.gridSpacing), 0)
        XCTAssertEqual(snapped.maxY.truncatingRemainder(dividingBy: GeometryAdapter.gridSpacing), 0)
        XCTAssertEqual(snapped.minX, 192)
        XCTAssertEqual(snapped.minY, 192)
    }

    func testBrowserURLNormalizationAndExpandedFrame() {
        XCTAssertEqual(BrowserSession.normalizedURLString("google.com"), "https://google.com")
        XCTAssertEqual(BrowserSession.normalizedURLString("localhost:3000"), "http://localhost:3000")
        XCTAssertEqual(BrowserSession.normalizedURLString("https://github.com/Macrofold/Summon"), "https://github.com/Macrofold/Summon")
        XCTAssertEqual(BrowserSession.resolvedNavigationURL(from: "swift term").host, "www.google.com")

        let expanded = GeometryAdapter.adaptedBrowserExpandedFrame(stored: nil, usableSize: CGSize(width: 1280, height: 800))
        XCTAssertGreaterThanOrEqual(expanded.width, Card.minimumBrowserExpandedSize.width)
        XCTAssertLessThanOrEqual(expanded.maxX, 1280 - 12)
    }

    func testUniversalSnapGridAlignsDifferentCardSizesIdentically() {
        let usable = CGSize(width: 1440, height: 900)
        let smallCard = CGSize(width: 185, height: 95)
        let wideCard = CGSize(width: 342, height: 210)

        // Near left/top edge: both cards snap cleanly onto exact 16-pt multiple (16, 16) rather than off-grid margin 8
        let pSmallEdge = GeometryAdapter.clampedSnappedOrigin(CGPoint(x: 4, y: 6), size: smallCard, usableSize: usable, snapToGrid: true)
        let pWideEdge = GeometryAdapter.clampedSnappedOrigin(CGPoint(x: 10, y: 12), size: wideCard, usableSize: usable, snapToGrid: true)
        XCTAssertEqual(pSmallEdge, CGPoint(x: 16, y: 16))
        XCTAssertEqual(pWideEdge, CGPoint(x: 16, y: 16))

        // Mid-canvas: identical raw target produces identical 16-pt coordinates regardless of card dimensions
        let pSmallMid = GeometryAdapter.clampedSnappedOrigin(CGPoint(x: 247, y: 183), size: smallCard, usableSize: usable, snapToGrid: true)
        let pWideMid = GeometryAdapter.clampedSnappedOrigin(CGPoint(x: 247, y: 183), size: wideCard, usableSize: usable, snapToGrid: true)
        XCTAssertEqual(pSmallMid, pWideMid)
        XCTAssertEqual(pSmallMid.x.truncatingRemainder(dividingBy: GeometryAdapter.gridSpacing), 0)
        XCTAssertEqual(pSmallMid.y.truncatingRemainder(dividingBy: GeometryAdapter.gridSpacing), 0)

        // Near right/bottom edge: clamped coordinates remain exact 16-pt multiples
        let pRight = GeometryAdapter.clampedSnappedOrigin(CGPoint(x: 1400, y: 880), size: smallCard, usableSize: usable, snapToGrid: true)
        XCTAssertEqual(pRight.x.truncatingRemainder(dividingBy: GeometryAdapter.gridSpacing), 0)
        XCTAssertEqual(pRight.y.truncatingRemainder(dividingBy: GeometryAdapter.gridSpacing), 0)
        XCTAssertLessThanOrEqual(pRight.x + smallCard.width, usable.width - GeometryAdapter.screenMargin)
        XCTAssertLessThanOrEqual(pRight.y + smallCard.height, usable.height - GeometryAdapter.screenMargin)
    }

    func testContextualEditorFramePrefersRightThenLeftThenBelowThenAbove() {
        let usable = CGSize(width: 1440, height: 900)
        let editorSize = CGSize(width: 500, height: 580)
        let gap: CGFloat = 14

        // 1. Card near left → editor opens cleanly on the RIGHT with 14-pt gap
        let leftCard = CGRect(x: 80, y: 120, width: 220, height: 140)
        let rightResult = GeometryAdapter.contextualEditorFrame(near: leftCard, preferredSize: editorSize, usableSize: usable, gap: gap)
        XCTAssertEqual(rightResult.minX, leftCard.maxX + gap, accuracy: 0.5)
        XCTAssertEqual(rightResult.minY, leftCard.minY, accuracy: 0.5)
        XCTAssertFalse(rightResult.intersects(leftCard))

        // 2. Card near right edge → right doesn't fit, so editor opens cleanly on the LEFT
        let rightCard = CGRect(x: 1120, y: 120, width: 240, height: 140)
        let leftResult = GeometryAdapter.contextualEditorFrame(near: rightCard, preferredSize: editorSize, usableSize: usable, gap: gap)
        XCTAssertEqual(leftResult.maxX, rightCard.minX - gap, accuracy: 0.5)
        XCTAssertFalse(leftResult.intersects(rightCard))

        // 3. Wide card spanning center near top → neither side fits, so editor opens BELOW
        let topWideCard = CGRect(x: 320, y: 40, width: 800, height: 120)
        let belowResult = GeometryAdapter.contextualEditorFrame(near: topWideCard, preferredSize: editorSize, usableSize: usable, gap: gap)
        XCTAssertEqual(belowResult.minY, topWideCard.maxY + gap, accuracy: 0.5)
        XCTAssertFalse(belowResult.intersects(topWideCard))

        // 4. Wide card spanning center near bottom → below doesn't fit, so editor opens ABOVE
        let bottomWideCard = CGRect(x: 320, y: 740, width: 800, height: 120)
        let aboveResult = GeometryAdapter.contextualEditorFrame(near: bottomWideCard, preferredSize: editorSize, usableSize: usable, gap: gap)
        XCTAssertEqual(aboveResult.maxY, bottomWideCard.minY - gap, accuracy: 0.5)
        XCTAssertFalse(aboveResult.intersects(bottomWideCard))
    }
}
