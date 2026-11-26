package com.gametranslator.tv

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.provider.Settings
import java.net.Inet4Address
import java.net.NetworkInterface

/** What the TV screen shows about the service. Changed on the main thread only. */
object TVState {
    data class Snapshot(
        val isRunning: Boolean = false,
        val phone: String? = null,
        val pin: String = "",
        val qr: String = "",
        val address: String? = null,
        val lastLine: String? = null,
        val failed: Boolean = false,
    )

    var snapshot = Snapshot()
        private set
    private val listeners = mutableSetOf<(Snapshot) -> Unit>()

    fun update(change: (Snapshot) -> Snapshot) {
        snapshot = change(snapshot)
        listeners.toList().forEach { it(snapshot) }
    }

    fun observe(listener: (Snapshot) -> Unit) {
        listeners += listener
        listener(snapshot)
    }

    fun stopObserving(listener: (Snapshot) -> Unit) {
        listeners -= listener
    }
}

class PrefsStore(private val prefs: SharedPreferences) : KeyValue {
    override fun get(key: String): String? = prefs.getString(key, null)
    override fun put(key: String, value: String) = prefs.edit().putString(key, value).apply()
    override fun remove(key: String) = prefs.edit().remove(key).apply()
    override fun keys(): Set<String> = prefs.all.keys

    companion object {
        fun pairing(context: Context) = PrefsStore(context.getSharedPreferences("pairing", Context.MODE_PRIVATE))
    }
}

object CalibrationStore {
    private fun prefs(context: Context) = context.getSharedPreferences("calibration", Context.MODE_PRIVATE)

    fun load(context: Context) = Calibration(
        overscan = prefs(context).getFloat("overscan", 0f).toDouble(),
        offsetY = prefs(context).getFloat("offsetY", 0f).toDouble(),
    )

    fun save(context: Context, calibration: Calibration) {
        prefs(context).edit()
            .putFloat("overscan", calibration.overscan.toFloat())
            .putFloat("offsetY", calibration.offsetY.toFloat())
            .apply()
    }
}

object Device {
    /** The name people gave the TV, for the phone's list. */
    fun name(context: Context): String =
        Settings.Global.getString(context.contentResolver, "device_name")?.takeIf { it.isNotBlank() } ?: Build.MODEL

    /** This TV's address on the home network, for the QR code. */
    fun localAddress(): String? = try {
        NetworkInterface.getNetworkInterfaces().toList()
            .filter { it.isUp && !it.isLoopback && !it.isVirtual }
            .sortedBy { if (it.name.startsWith("eth")) 0 else 1 }
            .flatMap { it.inetAddresses.toList() }
            .firstOrNull { it is Inet4Address && it.isSiteLocalAddress }
            ?.hostAddress
    } catch (_: Exception) {
        null
    }
}
