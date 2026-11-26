package com.gametranslator.tv

import java.security.MessageDigest
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Proof of pairing without sending a secret. Mirrors `Shared/TVLink/TVCrypto.swift`.
 * - pairing: HMAC(code, "pair" + nonce + phoneId); both keep HMAC(code, "secret" + nonce + phoneId)
 * - later:   HMAC(secret, "auth" + nonce + phoneId), with a new nonce every connection
 */
object Crypto {
    fun pairingProof(code: String, nonce: ByteArray, phoneId: String) = mac(code.toByteArray(), "pair", nonce, phoneId)

    fun sharedSecret(code: String, nonce: ByteArray, phoneId: String) = mac(code.toByteArray(), "secret", nonce, phoneId)

    fun authProof(secret: ByteArray, nonce: ByteArray, phoneId: String) = mac(secret, "auth", nonce, phoneId)

    /** Constant time, so the time taken says nothing about how much matched. */
    fun matches(expected: ByteArray, given: ByteArray?) = given != null && MessageDigest.isEqual(expected, given)

    private fun mac(key: ByteArray, label: String, nonce: ByteArray, phoneId: String): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        mac.update(label.toByteArray())
        mac.update(nonce)
        mac.update(phoneId.toByteArray())
        return mac.doFinal()
    }
}
