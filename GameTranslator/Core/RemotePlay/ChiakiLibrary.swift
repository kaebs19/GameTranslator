#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import CChiaki

/// chiaki-ng (AGPL-3.0), built for the home network only by `Vendor/chiaki/build.sh`.
nonisolated enum ChiakiLibrary {
    /// Once per process, before any other chiaki call.
    /// Refuses to run if Swift's view of chiaki's structs differs from the compiled library:
    /// chiaki would then write past the memory Swift gave it.
    static let isReady: Bool = layoutMatches && chiaki_lib_init() == CHIAKI_ERR_SUCCESS

    static var layoutMatches: Bool {
        MemoryLayout<ChiakiSession>.size == gt_chiaki_session_size()
            && MemoryLayout<ChiakiRegist>.size == gt_chiaki_regist_size()
            && MemoryLayout<ChiakiLog>.size == gt_chiaki_log_size()
            && MemoryLayout<ChiakiConnectInfo>.size == gt_chiaki_connect_info_size()
    }

    static func message(_ error: ChiakiErrorCode) -> String {
        String(cString: chiaki_error_string(error))
    }
}

#endif
