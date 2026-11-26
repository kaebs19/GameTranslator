package com.gametranslator.tv

import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.Base64
import java.util.concurrent.Executors

/**
 * Latest wins: frames must have a higher sequence than the last one on this connection, and a
 * subtitle older than the one on screen is never drawn. Pure logic, so it is unit-tested.
 */
class SubtitleOrder {
    private var lastSequence = 0
    private var generation = 0

    /** A new connection starts its own sequence; generations only grow within one phone session. */
    fun newConnection() {
        lastSequence = 0
        generation = 0
    }

    fun accepts(message: Message): Boolean {
        val sequence = message.s ?: return message.t == "ping"
        if (sequence <= lastSequence) return false
        lastSequence = sequence
        val g = message.g ?: return true
        if (g < generation) return false
        generation = g
        return true
    }
}

/**
 * Listens for the phone on the home network. One phone draws at a time: a newly authenticated
 * connection replaces the previous one. Callbacks come on the server's own threads.
 */
class SubtitleServer(
    private val pairing: Pairing,
    private val tvName: () -> String,
    private val listener: Listener,
    private val port: Int = Wire.PORT,
) {
    interface Listener {
        fun onShow(message: Message)
        fun onClear()
        fun onStyle(style: Style)
        /** The phone drawing now, or null when none is connected. */
        fun onPhone(name: String?)
        fun onPaired(name: String)
    }

    private var serverSocket: ServerSocket? = null
    /** Every write goes through here: never on the main thread, and in the order given. */
    private val writer = Executors.newSingleThreadExecutor { Thread(it, "gtsub-write").apply { isDaemon = true } }
    @Volatile private var active: Connection? = null
    @Volatile private var running = false

    val isRunning: Boolean get() = running

    fun start() {
        if (running) return
        val socket = ServerSocket().apply {
            reuseAddress = true
            bind(InetSocketAddress(port))
        }
        serverSocket = socket
        running = true
        Thread({ acceptLoop(socket) }, "gtsub-accept").apply { isDaemon = true }.start()
    }

    fun stop() {
        running = false
        try {
            serverSocket?.close()
        } catch (_: IOException) {
        }
        serverSocket = null
        active?.close()
        active = null
    }

    /** Tells the phone the subtitle is on screen, so it can measure the whole trip. */
    fun shown(generation: Int) {
        active?.send(Message(t = "shown", g = generation))
    }

    private fun acceptLoop(server: ServerSocket) {
        while (running) {
            val socket = try {
                server.accept()
            } catch (_: IOException) {
                break
            }
            Thread({ Connection(socket).run() }, "gtsub-phone").apply { isDaemon = true }.start()
        }
    }

    private inner class Connection(private val socket: Socket) {
        private val order = SubtitleOrder()
        private lateinit var output: DataOutputStream

        fun run() {
            try {
                socket.tcpNoDelay = true
                socket.soTimeout = Wire.SILENCE_MS
                val input = DataInputStream(BufferedInputStream(socket.getInputStream()))
                output = DataOutputStream(BufferedOutputStream(socket.getOutputStream()))
                val name = handshake(input) ?: return
                active?.takeIf { it !== this }?.close()
                active = this
                order.newConnection()
                listener.onPhone(name)
                while (running) handle(Wire.read(input))
            } catch (_: IOException) {
                // Closed, timed out or garbled: the phone reconnects on its own.
            } finally {
                close()
                if (active === this) {
                    active = null
                    listener.onClear()
                    listener.onPhone(null)
                }
            }
        }

        /** @return the phone's name once it proved it may draw here, or null. */
        private fun handshake(input: DataInputStream): String? {
            val nonce = pairing.newNonce()
            send(Message(t = "hello", v = Wire.VERSION, id = pairing.tvId, name = tvName(), nonce = encode(nonce)))
            val reply = Wire.read(input)
            if (reply.v != Wire.VERSION) return refuse("version")
            val phoneId = reply.id?.takeIf { it.isNotEmpty() } ?: return refuse("auth")
            val mac = reply.mac?.let(::decode)
            val name = reply.name ?: "iPhone"
            when (reply.t) {
                "auth" -> if (!pairing.authenticate(phoneId, mac, nonce)) return refuse("auth")
                "pair" -> when (pairing.pair(phoneId, name, mac, nonce)) {
                    is Pairing.Result.Paired -> listener.onPaired(name)
                    Pairing.Result.Locked -> return refuse("locked")
                    Pairing.Result.Refused -> return refuse("auth")
                }
                else -> return refuse("auth")
            }
            send(Message(t = "ok", id = pairing.tvId, name = tvName()))
            return name
        }

        private fun handle(message: Message) {
            if (!order.accepts(message)) return
            when (message.t) {
                "ping" -> send(Message(t = "pong", ts = message.ts))
                "show" -> if (!message.lines.isNullOrEmpty()) listener.onShow(message) else listener.onClear()
                "clear" -> listener.onClear()
                "style" -> message.style?.let(listener::onStyle)
            }
        }

        private fun refuse(code: String): String? {
            send(Message(t = "err", code = code))
            return null
        }

        fun send(message: Message) {
            writer.execute {
                try {
                    Wire.write(output, message)
                } catch (_: IOException) {
                    close()
                }
            }
        }

        fun close() {
            try {
                socket.close()
            } catch (_: IOException) {
            }
        }
    }

    private fun encode(bytes: ByteArray) = Base64.getEncoder().encodeToString(bytes)

    private fun decode(text: String): ByteArray? = try {
        Base64.getDecoder().decode(text)
    } catch (_: IllegalArgumentException) {
        null
    }
}
