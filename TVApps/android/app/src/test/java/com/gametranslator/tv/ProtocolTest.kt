package com.gametranslator.tv

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.security.SecureRandom
import java.util.Base64

class WireTest {
    @Test fun readsWhatThePhoneSends() {
        // Exactly what `TVWire.Message.show` encodes on the iPhone.
        val json = """{"t":"show","g":7,"s":3,"lines":["احتمِ!"],"originals":["Take cover!"],"box":[0.1,0.8,0.8,0.1],"rtl":true,"ts":1234}"""
        val message = Message.parse(json)
        assertEquals("show", message.t)
        assertEquals(7, message.g)
        assertEquals(listOf("احتمِ!"), message.lines)
        assertEquals(Box(0.1, 0.8, 0.8, 0.1), message.box)
        assertEquals(true, message.rtl)
        assertEquals(1234L, message.ts)
    }

    @Test fun framesRoundTrip() {
        val bytes = ByteArrayOutputStream()
        Wire.write(DataOutputStream(bytes), Message(t = "hello", v = 1, id = "tv", name = "Living room", nonce = "AAAA"))
        val read = Wire.read(DataInputStream(ByteArrayInputStream(bytes.toByteArray())))
        assertEquals("hello", read.t)
        assertEquals("Living room", read.name)
    }

    @Test(expected = IOException::class) fun refusesHugeFrames() {
        val bytes = ByteArrayOutputStream()
        DataOutputStream(bytes).writeInt(Wire.MAX_FRAME + 1)
        Wire.read(DataInputStream(ByteArrayInputStream(bytes.toByteArray())))
    }

    @Test(expected = IOException::class) fun refusesGarbage() {
        Message.parse("not json")
    }

    @Test fun styleIsClampedAndDefaulted() {
        val style = Message.parse("""{"t":"style","s":1,"style":{"scale":9,"mask":"band"}}""").style
        assertEquals(2.5, style!!.scale, 0.0)
        assertEquals(Style.Mask.BAND, style.mask)
        assertEquals(Style.Mask.FITTED, Style.Mask.of("unknown"))
    }

    @Test fun limitsLines() {
        val many = (1..20).joinToString(",") { "\"line $it\"" }
        assertEquals(6, Message.parse("""{"t":"show","s":1,"g":1,"lines":[$many]}""").lines!!.size)
    }
}

class CryptoTest {
    private val nonce = ByteArray(16) { it.toByte() }

    /** Same vector as `TVWireTests.cryptoMatchesTVApp` on the iPhone. */
    @Test fun matchesPhone() {
        val proof = Crypto.pairingProof("123456", nonce, "phone-1")
        assertEquals("JIUGK7E068enXfqkamK+FuiTvTB4yoFV6gMfCwBI5HI=", Base64.getEncoder().encodeToString(proof))
        val secret = Crypto.sharedSecret("123456", nonce, "phone-1")
        val auth = Crypto.authProof(secret, nonce, "phone-1")
        assertEquals("5XCHw0C7lKJVvPi8CZFnnkq1+iYqgWVnqqMKKb+ZJr4=", Base64.getEncoder().encodeToString(auth))
    }
}

class PairingTest {
    private class MapStore : KeyValue {
        val map = mutableMapOf<String, String>()
        override fun get(key: String) = map[key]
        override fun put(key: String, value: String) { map[key] = value }
        override fun remove(key: String) { map.remove(key) }
        override fun keys() = map.keys.toSet()
    }

    private var now = 1_000L
    private val store = MapStore()
    private val pairing = Pairing(store, SecureRandom(), { now })
    private val nonce = ByteArray(16) { 7 }

    @Test fun pairsWithPinThenAuthenticates() {
        val pin = pairing.pin
        val result = pairing.pair("phone", "iPhone", Crypto.pairingProof(pin, nonce, "phone"), nonce)
        assertTrue(result is Pairing.Result.Paired)
        val secret = (result as Pairing.Result.Paired).secret
        assertArrayEquals(Crypto.sharedSecret(pin, nonce, "phone"), secret)
        val later = ByteArray(16) { 3 }
        assertTrue(pairing.authenticate("phone", Crypto.authProof(secret, later, "phone"), later))
        assertFalse(pairing.authenticate("other", Crypto.authProof(secret, later, "other"), later))
        assertEquals(listOf("iPhone"), pairing.phoneNames)
    }

    @Test fun pairsWithQrCode() {
        val result = pairing.pair("phone", null, Crypto.pairingProof(pairing.qrCode, nonce, "phone"), nonce)
        assertTrue(result is Pairing.Result.Paired)
    }

    @Test fun codesChangeAfterPairing() {
        val pin = pairing.pin
        pairing.pair("phone", null, Crypto.pairingProof(pin, nonce, "phone"), nonce)
        val again = pairing.pair("thief", null, Crypto.pairingProof(pin, nonce, "thief"), nonce)
        assertEquals(Pairing.Result.Refused, again)
    }

    @Test fun locksAfterFiveWrongCodes() {
        repeat(Pairing.MAX_FAILURES) {
            assertEquals(Pairing.Result.Refused, pairing.pair("p", null, Crypto.pairingProof("000000", nonce, "p"), nonce))
        }
        val right = Crypto.pairingProof(pairing.pin, nonce, "p")
        assertEquals(Pairing.Result.Locked, pairing.pair("p", null, right, nonce))
        now += Pairing.LOCK_MS
        assertTrue(pairing.pair("p", null, right, nonce) is Pairing.Result.Paired)
    }

    @Test fun forgetRemovesPhones() {
        val pin = pairing.pin
        val secret = (pairing.pair("phone", null, Crypto.pairingProof(pin, nonce, "phone"), nonce) as Pairing.Result.Paired).secret
        pairing.forgetAll()
        assertFalse(pairing.authenticate("phone", Crypto.authProof(secret, nonce, "phone"), nonce))
        assertNotNull(store.get("tvId"))
    }
}

class SubtitleOrderTest {
    @Test fun dropsOldAndRepeatedFrames() {
        val order = SubtitleOrder()
        assertTrue(order.accepts(Message(t = "show", s = 1, g = 1)))
        assertFalse(order.accepts(Message(t = "show", s = 1, g = 2)))
        assertTrue(order.accepts(Message(t = "show", s = 3, g = 3)))
        // A late result for an older subtitle never comes back.
        assertFalse(order.accepts(Message(t = "show", s = 4, g = 2)))
        assertTrue(order.accepts(Message(t = "clear", s = 5, g = 3)))
    }

    @Test fun newConnectionStartsOver() {
        val order = SubtitleOrder()
        order.accepts(Message(t = "show", s = 9, g = 9))
        order.newConnection()
        assertTrue(order.accepts(Message(t = "show", s = 1, g = 1)))
    }
}

class OverlayLayoutTest {
    @Test fun mapsBoxToPanel() {
        val rect = OverlayLayout.target(Box(0.1, 0.8, 0.8, 0.1), 1920, 1080, Calibration())
        assertEquals(192f, rect.left, 0.5f)
        assertEquals(864f, rect.top, 0.5f)
        assertEquals(1728f, rect.right, 0.5f)
    }

    @Test fun overscanPushesOutward() {
        val plain = OverlayLayout.target(Box(0.1, 0.8, 0.8, 0.1), 1920, 1080, Calibration())
        val cropped = OverlayLayout.target(Box(0.1, 0.8, 0.8, 0.1), 1920, 1080, Calibration(overscan = 0.025))
        assertTrue(cropped.left < plain.left)
        assertTrue(cropped.top > plain.top)
    }

    @Test fun maskCoversOriginalAndText() {
        val original = OverlayLayout.Rect(200f, 860f, 1700f, 960f)
        val text = OverlayLayout.Rect(300f, 840f, 1600f, 990f)
        val mask = OverlayLayout.mask(Style.Mask.FITTED, original, text, 1920, 10f)!!
        assertTrue(mask.left <= 200f && mask.right >= 1700f && mask.top <= 840f && mask.bottom >= 990f)
        val band = OverlayLayout.mask(Style.Mask.BAND, original, text, 1920, 10f)!!
        assertEquals(0f, band.left, 0f)
        assertEquals(1920f, band.right, 0f)
        assertEquals(null, OverlayLayout.mask(Style.Mask.NONE, original, text, 1920, 10f))
    }

    @Test fun textStaysOnScreen() {
        assertEquals(0f, OverlayLayout.clampedLeft(100f, 1000f, 1920), 0f)
        assertEquals(920f, OverlayLayout.clampedLeft(1900f, 1000f, 1920), 0f)
    }

    @Test fun calibrationIsBounded() {
        assertEquals(0.1, Calibration().withOverscan(5.0).overscan, 0.0)
        assertEquals(-0.3, Calibration().withOffset(-5.0).offsetY, 0.0)
    }
}
