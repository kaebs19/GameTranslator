import CoreGraphics

/// Converts between the window list's coordinates (top-left origin, main display) and AppKit's
/// (bottom-left origin), and places the subtitle region inside a window. Pure, tested.
nonisolated enum OverlayGeometry {
    /// A rectangle from the window list, in AppKit screen coordinates.
    static func appKitRect(fromWindowList rect: CGRect, mainScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: mainScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The region (normalized, top-left origin) inside a window given in window-list coordinates.
    static func region(_ region: CGRect, in window: CGRect) -> CGRect {
        CGRect(
            x: window.minX + region.minX * window.width, y: window.minY + region.minY * window.height,
            width: region.width * window.width, height: region.height * window.height
        )
    }

    /// A box found in the window (normalized) as a fraction of the region, for drawing inside the overlay.
    static func box(_ box: CGRect, relativeTo region: CGRect) -> CGRect {
        guard region.width > 0, region.height > 0 else { return .zero }
        return CGRect(
            x: (box.minX - region.minX) / region.width, y: (box.minY - region.minY) / region.height,
            width: box.width / region.width, height: box.height / region.height
        )
    }

    /// Keeps a region usable: inside the window and not too small to read.
    static func clamped(_ region: CGRect) -> CGRect {
        let width = min(max(region.width, 0.1), 1)
        let height = min(max(region.height, 0.05), 1)
        return CGRect(
            x: min(max(region.minX, 0), 1 - width), y: min(max(region.minY, 0), 1 - height),
            width: width, height: height
        )
    }
}
