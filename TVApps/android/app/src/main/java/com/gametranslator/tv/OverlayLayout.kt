package com.gametranslator.tv

/**
 * How the game picture sits on this TV's panel. Many TVs crop the HDMI edges (overscan), and the user
 * can nudge the text up or down. Saved on the TV, changed from its screen.
 */
data class Calibration(
    /** Fraction cropped on each side; negative when the picture is smaller than the panel. */
    val overscan: Double = 0.0,
    /** Fraction of the height, positive moves down. */
    val offsetY: Double = 0.0,
) {
    fun withOverscan(step: Double) = copy(overscan = (overscan + step).coerceIn(-0.05, 0.1))
    fun withOffset(step: Double) = copy(offsetY = (offsetY + step).coerceIn(-0.3, 0.3))
}

/** Pure geometry for the overlay, so it is unit-tested without a screen. */
object OverlayLayout {
    data class Rect(val left: Float, val top: Float, val right: Float, val bottom: Float) {
        val width get() = right - left
        val height get() = bottom - top
        val centerX get() = (left + right) / 2
        fun union(other: Rect) = Rect(
            minOf(left, other.left), minOf(top, other.top), maxOf(right, other.right), maxOf(bottom, other.bottom),
        )
        fun inset(dx: Float, dy: Float) = Rect(left - dx, top - dy, right + dx, bottom + dy)
    }

    /** Where subtitles usually are, for text sent without a box (camera mode, tests). */
    val defaultBox = Box(0.1, 0.8, 0.8, 0.12)

    /** The original subtitle's place on this panel, in pixels. */
    fun target(box: Box?, width: Int, height: Int, calibration: Calibration): Rect {
        val b = box ?: defaultBox
        val zoom = 1 / (1 - 2 * calibration.overscan)
        fun x(value: Double) = ((0.5 + (value - 0.5) * zoom) * width).toFloat()
        fun y(value: Double) = ((0.5 + (value - 0.5) * zoom + calibration.offsetY) * height).toFloat()
        return Rect(x(b.x), y(b.y), x(b.x + b.width), y(b.y + b.height))
    }

    /**
     * Arabic is often longer than the English, so the text may use more width than the original box,
     * centered on it and kept on screen.
     */
    fun textWidth(target: Rect, screenWidth: Int): Float =
        maxOf(target.width, screenWidth * 0.6f).coerceAtMost(screenWidth * 0.92f)

    /** The mask must cover the original fully and the new text, with a little margin. */
    fun mask(mask: Style.Mask, original: Rect, text: Rect, screenWidth: Int, padding: Float): Rect? = when (mask) {
        Style.Mask.NONE -> null
        Style.Mask.FITTED -> original.union(text).inset(padding, padding / 2)
        Style.Mask.BAND -> original.union(text).inset(0f, padding / 2).copy(left = 0f, right = screenWidth.toFloat())
    }

    /** Keeps a rectangle of this width centered on `centerX` inside the screen. */
    fun clampedLeft(centerX: Float, width: Float, screenWidth: Int): Float =
        (centerX - width / 2).coerceIn(0f, maxOf(0f, screenWidth - width))
}
