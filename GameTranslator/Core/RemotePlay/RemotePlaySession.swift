#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import CChiaki
import Foundation
import os

/// One Remote Play connection to a registered console, video only.
///
/// Watch-only by design: no audio is requested (the game is heard from the TV) and this class has no
/// way to send controller input. chiaki keeps its own idle feedback packets, which carry no button presses.
/// `@unchecked`: chiaki calls back on its own threads; the state they touch is behind `lock`.
nonisolated final class RemotePlaySession: @unchecked Sendable {
    enum Event: Sendable {
        case connected
        /// The console wants its own login PIN (set on the console's user); not supported yet.
        case needsLoginPIN
        case ended(reason: String, isError: Bool)
    }

    struct Quality: Sendable {
        var resolution: ChiakiVideoResolutionPreset = CHIAKI_VIDEO_RESOLUTION_PRESET_720p
        var fps: ChiakiVideoFPSPreset = CHIAKI_VIDEO_FPS_PRESET_60
    }

    enum Failure: Error, Equatable {
        case libraryUnavailable
        case couldNotStart(String)
    }

    /// Called on chiaki's video thread with one access unit (Annex B). Return false to ask for a new key frame.
    typealias VideoHandler = @Sendable (UnsafeBufferPointer<UInt8>, _ framesLost: Int32) -> Bool

    /// chiaki keeps these addresses and uses them from its threads, so they live in memory allocated
    /// here (never moved) until chiaki has finished; `&property` would only be valid during one call.
    private let session = UnsafeMutablePointer<ChiakiSession>.allocate(capacity: 1)
    private let log = UnsafeMutablePointer<ChiakiLog>.allocate(capacity: 1)
    private let onEvent: @Sendable (Event) -> Void
    private let onVideo: VideoHandler
    private let lock = NSLock()
    private var isRunning = false
    private var retained: Unmanaged<RemotePlaySession>?
    private var lines: [String] = []
    private static let logger = Logger(subsystem: "GameTranslator", category: "remote-play")

    /// chiaki's recent messages (no keys or video in them), for the diagnostics shown when connecting fails.
    var recentLog: [String] { lock.withLock { lines } }

    fileprivate func record(_ line: String) {
        lock.withLock {
            lines.append(line)
            if lines.count > 60 { lines.removeFirst(lines.count - 60) }
        }
    }

    init(onEvent: @escaping @Sendable (Event) -> Void, onVideo: @escaping VideoHandler) {
        self.onEvent = onEvent
        self.onVideo = onVideo
        session.initialize(to: ChiakiSession())
        log.initialize(to: ChiakiLog())
    }

    deinit {
        session.deinitialize(count: 1)
        session.deallocate()
        log.deinitialize(count: 1)
        log.deallocate()
    }

    func start(_ console: RegisteredConsole, quality: Quality = Quality()) throws {
        guard ChiakiLibrary.isReady else { throw Failure.libraryUnavailable }
        let user = Unmanaged.passRetained(self)
        retained = user
        chiaki_log_init(log, UInt32(CHIAKI_LOG_ERROR.rawValue | CHIAKI_LOG_WARNING.rawValue | CHIAKI_LOG_INFO.rawValue), { level, message, user in
            guard let message, let user else { return }
            let text = String(cString: message)
            let mark = level == CHIAKI_LOG_ERROR ? "E" : level == CHIAKI_LOG_WARNING ? "W" : "I"
            RemotePlaySession.logger.info("chiaki \(mark, privacy: .public): \(text, privacy: .public)")
            Unmanaged<RemotePlaySession>.fromOpaque(user).takeUnretainedValue().record("\(mark) \(text)")
        }, user.toOpaque())

        var info = ChiakiConnectInfo()
        info.ps5 = console.isPS5
        withUnsafeMutableBytes(of: &info.regist_key) { _ = console.registKey.prefix($0.count).copyBytes(to: $0) }
        withUnsafeMutableBytes(of: &info.morning) { _ = console.rpKey.prefix($0.count).copyBytes(to: $0) }
        withUnsafeMutableBytes(of: &info.psn_account_id) { _ = console.accountID.prefix($0.count).copyBytes(to: $0) }
        chiaki_connect_video_profile_preset(&info.video_profile, quality.resolution, quality.fps)
        info.video_profile.codec = CHIAKI_CODEC_H264
        info.video_profile_auto_downgrade = true
        info.audio_video_disabled = CHIAKI_AUDIO_DISABLED
        info.enable_keyboard = false
        info.enable_dualsense = false
        info.packet_loss_max = 0.05
        info.enable_idr_on_fec_failure = true

        let error = console.address.withCString { host -> ChiakiErrorCode in
            info.host = host
            // chiaki copies the host name in chiaki_session_init.
            return chiaki_session_init(session, &info, log)
        }
        guard error == CHIAKI_ERR_SUCCESS else {
            release()
            throw Failure.couldNotStart(ChiakiLibrary.message(error))
        }
        chiaki_session_set_event_cb(session, { event, user in
            guard let event, let user else { return }
            Unmanaged<RemotePlaySession>.fromOpaque(user).takeUnretainedValue().handle(event.pointee)
        }, user.toOpaque())
        chiaki_session_set_video_sample_cb(session, { buffer, size, lost, _, user in
            guard let buffer, let user else { return false }
            return Unmanaged<RemotePlaySession>.fromOpaque(user).takeUnretainedValue()
                .onVideo(UnsafeBufferPointer(start: buffer, count: size), lost)
        }, user.toOpaque())
        let started = chiaki_session_start(session)
        guard started == CHIAKI_ERR_SUCCESS else {
            chiaki_session_fini(session)
            release()
            throw Failure.couldNotStart(ChiakiLibrary.message(started))
        }
        lock.withLock { isRunning = true }
    }

    /// Ends the stream. Safe to call more than once; waits for chiaki's threads off the caller's thread.
    func stop() {
        let wasRunning = lock.withLock { () -> Bool in
            defer { isRunning = false }
            return isRunning
        }
        guard wasRunning else { return }
        chiaki_session_stop(session)
        DispatchQueue.global(qos: .utility).async { [self] in
            chiaki_session_join(session)
            chiaki_session_fini(session)
            release()
        }
    }

    /// After a decoder error: the next frame should be a key frame.
    func requestKeyFrame() {
        guard lock.withLock({ isRunning }) else { return }
        chiaki_session_request_idr(session)
    }

    private func handle(_ event: ChiakiEvent) {
        switch event.type {
        case CHIAKI_EVENT_CONNECTED:
            onEvent(.connected)
        case CHIAKI_EVENT_LOGIN_PIN_REQUEST:
            onEvent(.needsLoginPIN)
        case CHIAKI_EVENT_QUIT:
            let reason = event.quit.reason
            let text = event.quit.reason_str.map { String(cString: $0) } ?? String(cString: chiaki_quit_reason_string(reason))
            onEvent(.ended(reason: text, isError: chiaki_quit_reason_is_error(reason)))
        default:
            break
        }
    }

    private func release() {
        retained?.release()
        retained = nil
    }
}

#endif
