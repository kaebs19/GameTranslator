package com.gametranslator.tv

import org.json.JSONArray
import org.json.JSONObject
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException

/**
 * The phone ↔ TV protocol, version 1. Same format as `Shared/TVLink/TVWire.swift` on the iPhone:
 * change both together.
 *
 * Each frame is a 4-byte big-endian length followed by UTF-8 JSON. The TV speaks first (`hello`),
 * the phone answers `auth` or `pair`, and after `ok` sends `show` / `clear` / `style` / `ping`.
 */
object Wire {
    const val VERSION = 1
    const val PORT = 47810
    const val SERVICE_TYPE = "_gtsub._tcp."
    const val MAX_FRAME = 16 * 1024
    /** The phone pings every 2 s; this much silence means it is gone. */
    const val SILENCE_MS = 7000

    fun read(input: DataInputStream): Message {
        val length = input.readInt()
        if (length <= 0 || length > MAX_FRAME) throw IOException("frame size $length")
        val body = ByteArray(length)
        input.readFully(body)
        return Message.parse(String(body, Charsets.UTF_8))
    }

    fun write(output: DataOutputStream, message: Message) {
        val body = message.toJson().toByteArray(Charsets.UTF_8)
        synchronized(output) {
            output.writeInt(body.size)
            output.write(body)
            output.flush()
        }
    }
}

/** How the phone wants the text drawn. */
data class Style(
    val scale: Double = 1.0,
    val mask: Mask = Mask.FITTED,
    val maskOpacity: Double = 0.85,
    val showsOriginal: Boolean = false,
) {
    enum class Mask(val wire: String) {
        FITTED("fitted"), BAND("band"), NONE("none");

        companion object {
            fun of(value: String?) = entries.firstOrNull { it.wire == value } ?: FITTED
        }
    }

    fun toJson(): JSONObject = JSONObject()
        .put("scale", scale).put("mask", mask.wire).put("maskOpacity", maskOpacity).put("showsOriginal", showsOriginal)

    companion object {
        fun parse(json: JSONObject?): Style? = json?.let {
            Style(
                scale = it.optDouble("scale", 1.0).coerceIn(0.5, 2.5),
                mask = Mask.of(it.optString("mask")),
                maskOpacity = it.optDouble("maskOpacity", 0.85).coerceIn(0.0, 1.0),
                showsOriginal = it.optBoolean("showsOriginal", false),
            )
        }
    }
}

/** Normalized rectangle in the game picture, top-left origin. */
data class Box(val x: Double, val y: Double, val width: Double, val height: Double)

/** One frame. Fields a kind does not use are null. */
data class Message(
    val t: String,
    val v: Int? = null,
    val id: String? = null,
    val name: String? = null,
    val nonce: String? = null,
    val mac: String? = null,
    val code: String? = null,
    val g: Int? = null,
    val s: Int? = null,
    val lines: List<String>? = null,
    val originals: List<String>? = null,
    val box: Box? = null,
    val rtl: Boolean? = null,
    val style: Style? = null,
    val ts: Long? = null,
) {
    fun toJson(): String {
        val json = JSONObject().put("t", t)
        v?.let { json.put("v", it) }
        id?.let { json.put("id", it) }
        name?.let { json.put("name", it) }
        nonce?.let { json.put("nonce", it) }
        mac?.let { json.put("mac", it) }
        code?.let { json.put("code", it) }
        g?.let { json.put("g", it) }
        s?.let { json.put("s", it) }
        ts?.let { json.put("ts", it) }
        lines?.let { json.put("lines", JSONArray(it)) }
        style?.let { json.put("style", it.toJson()) }
        return json.toString()
    }

    companion object {
        /** @throws IOException for anything that is not a valid frame. */
        fun parse(text: String): Message {
            val json = try {
                JSONObject(text)
            } catch (error: Exception) {
                throw IOException("not JSON")
            }
            val kind = json.optString("t").ifEmpty { throw IOException("no kind") }
            return Message(
                t = kind,
                v = json.optIntOrNull("v"),
                id = json.optStringOrNull("id")?.take(64),
                name = json.optStringOrNull("name")?.take(64),
                nonce = json.optStringOrNull("nonce"),
                mac = json.optStringOrNull("mac"),
                code = json.optStringOrNull("code"),
                g = json.optIntOrNull("g"),
                s = json.optIntOrNull("s"),
                lines = json.optStrings("lines"),
                originals = json.optStrings("originals"),
                box = json.optJSONArray("box")?.takeIf { it.length() == 4 }?.let {
                    Box(it.getDouble(0), it.getDouble(1), it.getDouble(2), it.getDouble(3))
                },
                rtl = if (json.has("rtl")) json.optBoolean("rtl") else null,
                style = Style.parse(json.optJSONObject("style")),
                ts = if (json.has("ts")) json.optLong("ts") else null,
            )
        }

        private fun JSONObject.optIntOrNull(key: String) = if (has(key)) optInt(key) else null
        private fun JSONObject.optStringOrNull(key: String) = if (has(key) && !isNull(key)) optString(key) else null

        /** At most 6 lines of 300 characters: a subtitle, not a document. */
        private fun JSONObject.optStrings(key: String): List<String>? = optJSONArray(key)?.let { array ->
            (0 until minOf(array.length(), 6)).map { array.optString(it).take(300) }
        }
    }
}
