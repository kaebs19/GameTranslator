#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import Foundation

/// Gets the PlayStation account ID that registration needs. The user signs in on Sony's own page in an
/// in-app browser; the app never sees the password. Only the account ID is kept; the tokens are dropped.
///
/// Same flow and public client values as chiaki-ng (`gui/include/psnaccountid.h`). They identify the
/// official Remote Play client to Sony, which is a risk under Sony's terms (see DEVELOPMENT_STATUS.md).
nonisolated enum PSNAccount {
    static let redirect = "https://remoteplay.dl.playstation.net/remoteplay/redirect"
    private static let clientID = "ba495a24-818c-472b-b12d-ff231c1b5745"
    private static let clientSecret = "mvaiZkRsAsI1IBkY"
    private static let scope = "psn:clientapp referenceDataService:countryConfig.read pushNotification:webSocket.desktop.connect sessionManager:remotePlaySession.system.update"
    private static let tokenURL = URL(string: "https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/token")!

    enum Failure: Error, Equatable {
        case noCode, rejected, unexpectedReply
    }

    static var signInURL: URL {
        var components = URLComponents(string: "https://auth.api.sonyentertainmentnetwork.com/2.0/oauth/authorize")!
        components.queryItems = [
            .init(name: "service_entity", value: "urn:service-entity:psn"),
            .init(name: "response_type", value: "code"),
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirect),
            .init(name: "scope", value: scope),
            .init(name: "request_locale", value: Locale.current.language.languageCode?.identifier == "ar" ? "ar" : "en_US"),
            .init(name: "ui", value: "pr"),
            .init(name: "service_logo", value: "ps"),
            .init(name: "layout_type", value: "popup"),
            .init(name: "smcid", value: "remoteplay"),
            .init(name: "prompt", value: "always"),
            .init(name: "PlatformPrivacyWs1", value: "minimal"),
        ]
        return components.url!
    }

    /// The one-time code Sony puts on the redirect after sign-in; `nil` for any other page.
    static func code(fromRedirect url: URL) -> String? {
        guard url.absoluteString.hasPrefix(redirect) else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code" }?.value
    }

    /// What Mobile Safari sends; Sony's sign-in rejects the shorter default of an in-app browser.
    static let browserUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// The code from a pasted redirect address (signed in with Safari), with or without spaces around it.
    static func code(fromPasted text: String) -> String? {
        URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap(code(fromRedirect:))
    }

    /// The 8-byte account ID (little-endian user ID), as registration takes it.
    static func accountID(fromUserID userID: String) -> Data? {
        guard let value = UInt64(userID) else { return nil }
        return withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    /// Exchanges the code for a token, then asks who it belongs to. The token is not stored.
    static func accountID(code: String, session: URLSession = URLSession(configuration: .ephemeral)) async throws -> Data {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue(basicAuth, forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            .init(name: "grant_type", value: "authorization_code"), .init(name: "code", value: code),
            .init(name: "scope", value: scope), .init(name: "redirect_uri", value: redirect),
        ]
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)
        struct Token: Decodable { let access_token: String }
        let token: Token = try await load(request, session: session)

        var info = URLRequest(url: tokenURL.appending(path: token.access_token))
        info.setValue(basicAuth, forHTTPHeaderField: "Authorization")
        struct Owner: Decodable { let user_id: String }
        let owner: Owner = try await load(info, session: session)
        guard let id = accountID(fromUserID: owner.user_id) else { throw Failure.unexpectedReply }
        return id
    }

    private static var basicAuth: String {
        "Basic " + Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()
    }

    private static func load<T: Decodable>(_ request: URLRequest, session: URLSession) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.rejected }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw Failure.unexpectedReply }
    }
}

#endif
