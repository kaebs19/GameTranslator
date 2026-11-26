package com.gametranslator.tv

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager

/**
 * Keeps the overlay window and the phone link alive while the user is on another input (HDMI).
 * The window never takes focus or touches, so the remote and the controller stay with the game.
 */
class OverlayService : Service(), SubtitleServer.Listener {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var pairing: Pairing
    private var server: SubtitleServer? = null
    private var view: SubtitleView? = null
    private var nsd: NsdManager? = null
    private var registration: NsdManager.RegistrationListener? = null
    private val clearTest = Runnable { view?.clear() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        pairing = Pairing(PrefsStore.pairing(this))
        startForegroundNotice()
        addOverlay()
        startServer()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (view == null) addOverlay()
        return START_STICKY
    }

    override fun onDestroy() {
        instance = null
        server?.stop()
        registration?.let { runCatching { nsd?.unregisterService(it) } }
        view?.let { runCatching { windowManager().removeView(it) } }
        TVState.update { it.copy(isRunning = false, phone = null) }
        super.onDestroy()
    }

    // MARK: Overlay

    private fun windowManager() = getSystemService(WINDOW_SERVICE) as WindowManager

    private fun addOverlay() {
        if (!Settings.canDrawOverlays(this) || view != null) return
        val view = SubtitleView(this) { generation -> server?.shown(generation) }
        view.calibration = CalibrationStore.load(this)
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                passThroughFlag() or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply { gravity = Gravity.TOP or Gravity.START }
        windowManager().addView(view, params)
        this.view = view
    }

    /**
     * Android caps a window that lets touches through at 80% opacity, which leaves the English readable
     * under the mask. A TV has no touchscreen and the remote's keys go to the focused input anyway
     * (this window never takes focus), so on a TV the window is fully opaque where it draws.
     * Anywhere else (phones, tablets used for testing) touches must keep reaching the screen.
     */
    private fun passThroughFlag(): Int {
        val isTV = (getSystemService(UI_MODE_SERVICE) as UiModeManager).currentModeType ==
            Configuration.UI_MODE_TYPE_TELEVISION
        return if (isTV) WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL else WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
    }

    // MARK: Link

    private fun startServer() {
        val server = SubtitleServer(pairing, { Device.name(this) }, this)
        try {
            server.start()
        } catch (_: Exception) {
            TVState.update { it.copy(failed = true) }
            return
        }
        this.server = server
        advertise()
        publishCodes()
    }

    private fun advertise() {
        val manager = getSystemService(Context.NSD_SERVICE) as NsdManager
        val info = NsdServiceInfo().apply {
            serviceName = Device.name(this@OverlayService)
            serviceType = Wire.SERVICE_TYPE
            port = Wire.PORT
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {}
            override fun onRegistrationFailed(info: NsdServiceInfo, error: Int) {}
            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, error: Int) {}
        }
        manager.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
        nsd = manager
        registration = listener
    }

    private fun publishCodes() {
        val address = Device.localAddress()
        TVState.update {
            it.copy(isRunning = true, failed = false, pin = pairing.pin, qr = qrText(address), address = address)
        }
    }

    private fun qrText(address: String?): String {
        address ?: return ""
        val name = java.net.URLEncoder.encode(Device.name(this), "UTF-8").replace("+", "%20")
        return "gtsub://pair?h=$address&p=${Wire.PORT}&c=${pairing.qrCode}&n=$name"
    }

    override fun onShow(message: Message) = main.post {
        main.removeCallbacks(clearTest)
        view?.show(message.g ?: 0, message.lines.orEmpty(), message.originals, message.box, message.rtl ?: true)
        TVState.update { it.copy(lastLine = message.lines?.joinToString(" ")) }
    }.let {}

    override fun onClear() = main.post {
        view?.clear()
        TVState.update { it.copy(lastLine = null) }
    }.let {}

    override fun onStyle(style: Style) = main.post { view?.style = style }.let {}

    override fun onPhone(name: String?) = main.post { TVState.update { it.copy(phone = name) } }.let {}

    /** New codes right away: the old ones were used. */
    override fun onPaired(name: String) = main.post { publishCodes() }.let {}

    // MARK: From the TV screen

    fun showTest(text: String) {
        addOverlay()
        main.removeCallbacks(clearTest)
        view?.show(0, listOf(text), null, null, true)
        main.postDelayed(clearTest, 15_000)
    }

    fun setCalibration(calibration: Calibration) {
        CalibrationStore.save(this, calibration)
        view?.calibration = calibration
    }

    fun forgetPhones() {
        pairing.forgetAll()
        server?.stop()
        server = null
        registration?.let { runCatching { nsd?.unregisterService(it) } }
        registration = null
        startServer()
    }

    fun refreshOverlay() = addOverlay()

    // MARK: Foreground

    private fun startForegroundNotice() {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.notice_channel), NotificationManager.IMPORTANCE_MIN),
        )
        val notice = Notification.Builder(this, CHANNEL)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(getString(R.string.notice_text))
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(1, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(1, notice)
        }
    }

    companion object {
        private const val CHANNEL = "overlay"

        /** The running service, for the TV screen's buttons. Main thread only. */
        var instance: OverlayService? = null
            private set

        fun start(context: Context) {
            context.startForegroundService(Intent(context, OverlayService::class.java))
        }
    }
}
