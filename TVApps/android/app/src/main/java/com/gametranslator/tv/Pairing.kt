package com.gametranslator.tv

import java.security.SecureRandom
import java.util.Base64

/** Small persistent store; SharedPreferences on the TV, a map in tests. */
interface KeyValue {
    fun get(key: String): String?
    fun put(key: String, value: String)
    fun remove(key: String)
    fun keys(): Set<String>
}

/**
 * Who may draw on this TV. A phone pairs once with the code in the QR (128 bits) or the 6 digits on
 * screen, and then proves the shared secret on every connection. Both codes change after each pairing.
 * Five wrong codes lock pairing for a minute.
 */
class Pairing(
    private val store: KeyValue,
    private val random: SecureRandom = SecureRandom(),
    private val clock: () -> Long = System::currentTimeMillis,
) {
    sealed interface Result {
        data class Paired(val secret: ByteArray) : Result
        data object Refused : Result
        data object Locked : Result
    }

    val tvId: String = store.get(KEY_TV_ID) ?: randomHex(8).also { store.put(KEY_TV_ID, it) }
    var pin: String = newPin()
        private set
    var qrCode: String = randomHex(16)
        private set

    private var failures = 0
    private var lockedUntil = 0L

    val isLocked: Boolean get() = clock() < lockedUntil

    val phoneNames: List<String>
        get() = store.keys().filter { it.startsWith(PREFIX) && it.endsWith(NAME) }.mapNotNull { store.get(it) }

    @Synchronized
    fun pair(phoneId: String, name: String?, mac: ByteArray?, nonce: ByteArray): Result {
        if (isLocked) return Result.Locked
        val code = listOf(qrCode, pin).firstOrNull { Crypto.matches(Crypto.pairingProof(it, nonce, phoneId), mac) }
        if (code == null) {
            failures += 1
            if (failures >= MAX_FAILURES) {
                failures = 0
                lockedUntil = clock() + LOCK_MS
            }
            return Result.Refused
        }
        failures = 0
        val secret = Crypto.sharedSecret(code, nonce, phoneId)
        trimPhones()
        store.put(PREFIX + phoneId, Base64.getEncoder().encodeToString(secret))
        store.put(PREFIX + phoneId + NAME, (name ?: "iPhone").take(40))
        // A code that was seen once is not reused.
        pin = newPin()
        qrCode = randomHex(16)
        return Result.Paired(secret)
    }

    fun authenticate(phoneId: String, mac: ByteArray?, nonce: ByteArray): Boolean {
        val secret = store.get(PREFIX + phoneId)?.let { Base64.getDecoder().decode(it) } ?: return false
        return Crypto.matches(Crypto.authProof(secret, nonce, phoneId), mac)
    }

    fun forgetAll() {
        store.keys().filter { it.startsWith(PREFIX) }.forEach(store::remove)
    }

    fun newNonce(): ByteArray = ByteArray(16).also(random::nextBytes)

    private fun trimPhones() {
        val ids = store.keys().filter { it.startsWith(PREFIX) && !it.endsWith(NAME) }
        if (ids.size < MAX_PHONES) return
        ids.take(ids.size - MAX_PHONES + 1).forEach {
            store.remove(it)
            store.remove(it + NAME)
        }
    }

    private fun newPin() = (random.nextInt(900_000) + 100_000).toString()

    private fun randomHex(bytes: Int) = ByteArray(bytes).also(random::nextBytes).joinToString("") { "%02x".format(it) }

    companion object {
        private const val KEY_TV_ID = "tvId"
        private const val PREFIX = "phone."
        private const val NAME = ".name"
        const val MAX_FAILURES = 5
        const val LOCK_MS = 60_000L
        const val MAX_PHONES = 4
    }
}
