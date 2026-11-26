package com.gametranslator.tv

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.view.View

/**
 * Draws the Arabic over the original subtitle. Android shapes and orders Arabic itself (StaticLayout),
 * so strings are never reversed by hand. Text and mask change together in one frame: no fades, no blank box.
 */
class SubtitleView(context: Context, private val onShown: (Int) -> Unit) : View(context) {
    private data class Content(val generation: Int, val lines: List<String>, val originals: List<String>?, val box: Box?, val rtl: Boolean)

    private var content: Content? = null
    var style = Style()
        set(value) {
            field = value
            prepare()
        }
    var calibration = Calibration()
        set(value) {
            field = value
            prepare()
        }

    private val textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }
    private val outlinePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.BLACK
        style = Paint.Style.STROKE
        strokeJoin = Paint.Join.ROUND
        typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }
    private val originalPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(200, 205, 225) }
    private val maskPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK }

    init {
        // Never focusable: the remote and the controller stay with the game.
        isFocusable = false
        isClickable = false
    }

    /** Everything onDraw needs, built once per subtitle so drawing is only drawing. */
    private class Prepared(val mask: RectF?, val radius: Float, val left: Float, val top: Float,
                           val original: StaticLayout?, val gap: Float, val outline: StaticLayout?, val text: StaticLayout)

    private var prepared: Prepared? = null

    fun show(generation: Int, lines: List<String>, originals: List<String>?, box: Box?, rtl: Boolean) {
        content = Content(generation, lines, originals, box, rtl)
        prepare()
        postOnAnimation { onShown(generation) }
    }

    fun clear() {
        if (content == null) return
        content = null
        prepare()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        prepare()
    }

    private fun prepare() {
        prepared = content?.takeIf { width > 0 && height > 0 }?.let(::build)
        invalidate()
    }

    private fun build(content: Content): Prepared {
        val target = OverlayLayout.target(content.box, width, height, calibration)
        val size = height * 0.045f * style.scale.toFloat()
        textPaint.textSize = size
        outlinePaint.textSize = size
        outlinePaint.strokeWidth = size * 0.14f
        originalPaint.textSize = size * 0.55f

        val textWidth = OverlayLayout.textWidth(target, width).toInt()
        val joined = content.lines.joinToString("\n")
        val text = layout(joined, textPaint, textWidth, content.rtl)
        val outline = if (style.mask == Style.Mask.NONE) layout(joined, outlinePaint, textWidth, content.rtl) else null
        val original = content.originals?.takeIf { style.showsOriginal }?.let {
            layout(it.joinToString("\n"), originalPaint, textWidth, false)
        }
        val gap = size * 0.2f
        val blockHeight = text.height + (original?.height?.plus(gap) ?: 0f)
        // Centered on the original; grows up and down evenly when the Arabic needs more lines.
        val top = ((target.top + target.bottom) / 2 - blockHeight / 2).coerceIn(0f, maxOf(0f, height - blockHeight))
        val left = OverlayLayout.clampedLeft(target.centerX, textWidth.toFloat(), width)
        val textRect = OverlayLayout.Rect(left, top, left + textWidth, top + blockHeight)
        val mask = OverlayLayout.mask(style.mask, target, textRect, width, size * 0.5f)?.let {
            RectF(it.left, it.top, it.right, it.bottom)
        }
        maskPaint.alpha = (style.maskOpacity * 255).toInt()
        return Prepared(mask, size * 0.3f, left, top, original, gap, outline, text)
    }

    override fun onDraw(canvas: Canvas) {
        val prepared = prepared ?: return
        prepared.mask?.let { canvas.drawRoundRect(it, prepared.radius, prepared.radius, maskPaint) }
        canvas.save()
        canvas.translate(prepared.left, prepared.top)
        prepared.original?.let {
            it.draw(canvas)
            canvas.translate(0f, it.height + prepared.gap)
        }
        prepared.outline?.draw(canvas)
        prepared.text.draw(canvas)
        canvas.restore()
    }

    private fun layout(text: String, paint: TextPaint, width: Int, rtl: Boolean): StaticLayout =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, maxOf(width, 1))
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setTextDirection(if (rtl) TextDirectionHeuristics.ANYRTL_LTR else TextDirectionHeuristics.FIRSTSTRONG_LTR)
            .setLineSpacing(0f, 1.1f)
            .setMaxLines(4)
            .build()
}
