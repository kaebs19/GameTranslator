package com.gametranslator.tv

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.StateListDrawable
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter

/**
 * The TV's own screen: permission, pairing code, test, and calibration. Opened once to set up;
 * afterwards the service keeps running while the user plays on the HDMI input.
 */
class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var phone: TextView
    private lateinit var qr: ImageView
    private lateinit var pin: TextView
    private lateinit var address: TextView
    private lateinit var permission: Button
    private lateinit var calibrationLabel: TextView
    private var shownQr: String? = null
    private val observer: (TVState.Snapshot) -> Unit = ::render

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(buildLayout())
    }

    override fun onResume() {
        super.onResume()
        OverlayService.start(this)
        OverlayService.instance?.refreshOverlay()
        TVState.observe(observer)
        permission.visibility = if (Settings.canDrawOverlays(this)) View.GONE else View.VISIBLE
        if (!Settings.canDrawOverlays(this)) permission.requestFocus()
        renderCalibration()
    }

    override fun onPause() {
        TVState.stopObserving(observer)
        super.onPause()
    }

    private fun render(snapshot: TVState.Snapshot) {
        status.text = getString(
            when {
                snapshot.failed -> R.string.status_failed
                !Settings.canDrawOverlays(this) -> R.string.status_needs_permission
                snapshot.isRunning -> R.string.status_ready
                else -> R.string.status_starting
            },
        )
        phone.text = snapshot.phone?.let { getString(R.string.phone_connected, it) } ?: getString(R.string.phone_none)
        pin.text = snapshot.pin.chunked(3).joinToString(" ")
        address.text = snapshot.address?.let { getString(R.string.address, it) } ?: getString(R.string.no_network)
        if (snapshot.qr != shownQr) {
            shownQr = snapshot.qr
            qr.setImageBitmap(snapshot.qr.takeIf { it.isNotEmpty() }?.let { qrBitmap(it, 420) })
        }
    }

    // MARK: Actions

    private fun askForOverlay() {
        val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
        try {
            startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            // Some TVs hide this screen; the README gives the one adb command that grants it.
            status.text = getString(R.string.permission_hidden)
        }
    }

    private fun changeCalibration(change: (Calibration) -> Calibration) {
        val next = change(CalibrationStore.load(this))
        OverlayService.instance?.setCalibration(next) ?: CalibrationStore.save(this, next)
        OverlayService.instance?.showTest(getString(R.string.test_line))
        renderCalibration()
    }

    private fun renderCalibration() {
        val calibration = CalibrationStore.load(this)
        calibrationLabel.text = getString(
            R.string.calibration_value, (calibration.overscan * 100).toInt(), (calibration.offsetY * 100).toInt(),
        )
    }

    // MARK: Layout

    private fun buildLayout(): View {
        val accent = Color.rgb(154, 140, 255)
        val left = column().apply {
            addView(text(getString(R.string.app_name), 34f, bold = true))
            addView(text(getString(R.string.tagline), 18f, color = SECONDARY).apply { setPadding(0, 8, 0, 24) })
            status = text("", 20f).also(::addView)
            phone = text("", 18f, color = SECONDARY).apply { setPadding(0, 6, 0, 18) }.also(::addView)
            permission = button(getString(R.string.allow_overlay)) { askForOverlay() }.also(::addView)
            addView(button(getString(R.string.test)) { OverlayService.instance?.showTest(getString(R.string.test_line)) })
            addView(text(getString(R.string.test_hint), 15f, color = SECONDARY).apply { setPadding(0, 4, 0, 18) })
            addView(text(getString(R.string.calibration), 18f, bold = true))
            calibrationLabel = text("", 15f, color = SECONDARY).also(::addView)
            addView(row(
                button(getString(R.string.bigger)) { changeCalibration { it.withOverscan(0.01) } },
                button(getString(R.string.smaller)) { changeCalibration { it.withOverscan(-0.01) } },
            ))
            addView(row(
                button(getString(R.string.up)) { changeCalibration { it.withOffset(-0.01) } },
                button(getString(R.string.down)) { changeCalibration { it.withOffset(0.01) } },
            ))
            addView(button(getString(R.string.forget)) { OverlayService.instance?.forgetPhones() })
        }
        val right = column().apply {
            gravity = Gravity.CENTER_HORIZONTAL
            addView(text(getString(R.string.scan), 20f, bold = true).apply { gravity = Gravity.CENTER })
            qr = ImageView(this@MainActivity).apply {
                background = GradientDrawable().apply { setColor(Color.WHITE); cornerRadius = 24f }
                setPadding(20, 20, 20, 20)
            }
            addView(qr, LinearLayout.LayoutParams(440, 440).apply { topMargin = 16; bottomMargin = 16 })
            addView(text(getString(R.string.or_code), 16f, color = SECONDARY).apply { gravity = Gravity.CENTER })
            pin = text("", 48f, bold = true, color = accent).apply {
                gravity = Gravity.CENTER
                typeface = Typeface.MONOSPACE
                textDirection = View.TEXT_DIRECTION_LTR
            }.also(::addView)
            address = text("", 15f, color = SECONDARY).apply { gravity = Gravity.CENTER }.also(::addView)
        }
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(64, 48, 64, 48)
            addView(left, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.2f))
            addView(right, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        }
        return ScrollView(this).apply {
            setBackgroundColor(Color.rgb(10, 16, 32))
            addView(content)
        }
    }

    private fun column() = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

    private fun row(vararg views: View) = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        views.forEach { addView(it, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)) }
    }

    private fun text(value: String, size: Float, bold: Boolean = false, color: Int = Color.WHITE) =
        TextView(this).apply {
            text = value
            textSize = size
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
        }

    /** Remote-friendly: the focused button is filled with the brand color, so it is clear which one OK presses. */
    private fun button(title: String, action: () -> Unit) = Button(this).apply {
        text = title
        isAllCaps = false
        textSize = 17f
        setTextColor(Color.WHITE)
        stateListAnimator = null
        background = StateListDrawable().apply {
            addState(intArrayOf(android.R.attr.state_focused), shape(FOCUSED, FOCUSED_EDGE))
            addState(intArrayOf(android.R.attr.state_pressed), shape(FOCUSED, FOCUSED_EDGE))
            addState(intArrayOf(), shape(NORMAL, NORMAL_EDGE))
        }
        setOnFocusChangeListener { view, hasFocus -> view.animate().scaleX(if (hasFocus) 1.03f else 1f).scaleY(if (hasFocus) 1.03f else 1f).setDuration(120).start() }
        setOnClickListener { action() }
    }

    private fun shape(fill: Int, edge: Int) = GradientDrawable().apply {
        setColor(fill)
        cornerRadius = 18f
        setStroke(4, edge)
    }

    companion object {
        private val SECONDARY = Color.rgb(167, 177, 207)
        private val NORMAL = Color.rgb(29, 39, 67)
        private val NORMAL_EDGE = Color.rgb(44, 56, 90)
        private val FOCUSED = Color.rgb(124, 77, 235)
        private val FOCUSED_EDGE = Color.WHITE

        fun qrBitmap(text: String, size: Int): Bitmap {
            val matrix = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, size, size, mapOf(EncodeHintType.MARGIN to 1))
            val pixels = IntArray(size * size) { if (matrix[it % size, it / size]) Color.BLACK else Color.WHITE }
            return Bitmap.createBitmap(pixels, size, size, Bitmap.Config.RGB_565)
        }
    }
}
