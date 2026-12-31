import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

enum GoogleAuthError: LocalizedError {
    case missingClientID
    case invalidClientIDFormat
    case cancelled
    case missingAuthCode
    case tokenExchangeFailed(String)
    case notSignedIn

    var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "Configura primero tu Google iOS Client ID en Ajustes."
        case .invalidClientIDFormat:
            return "El Client ID debe terminar en .apps.googleusercontent.com"
        case .cancelled:
            return "Inicio de sesión cancelado."
        case .missingAuthCode:
            return "Google no devolvió el código de autorización."
        case .tokenExchangeFailed(let msg):
            return "Error al autenticar con Google: \(msg)"
        case .notSignedIn:
            return "Debes iniciar sesión con Google Drive en Ajustes."
        }
    }
}

struct GoogleTokens: Codable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date
    let userEmail: String?
}

@MainActor
final class GoogleAuthService: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleAuthService()

    private let keychainAccount = "PhotoGallery.GoogleOAuthTokens"
    private let scope = "https://www.googleapis.com/auth/drive.file email profile"
    private var currentSession: ASWebAuthenticationSession?

    var cachedTokens: GoogleTokens? {
        loadTokensFromKeychain()
    }

    var isSignedIn: Bool {
        cachedTokens != nil
    }

    var signedInEmail: String? {
        cachedTokens?.userEmail
    }

    func signOut() {
        deleteTokensFromKeychain()
    }

    /// Launches native ASWebAuthenticationSession with PKCE (no external Google SDK needed).
    func signIn(clientID: String) async throws -> GoogleTokens {
        let trimmedClientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedClientID.isEmpty else { throw GoogleAuthError.missingClientID }
        guard let reversedScheme = reverseClientID(trimmedClientID) else {
            throw GoogleAuthError.invalidClientIDFormat
        }

        let redirectURI = "\(reversedScheme):/oauth2redirect/google"
        let (verifier, challenge) = generatePKCE()

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: trimmedClientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent")
        ]

        guard let authURL = components.url else {
            throw GoogleAuthError.invalidClientIDFormat
        }

        let code = try await startWebAuthSession(url: authURL, callbackScheme: reversedScheme)
        let tokens = try await exchangeCodeForTokens(
            code: code,
            clientID: trimmedClientID,
            redirectURI: redirectURI,
            codeVerifier: verifier
        )
        saveTokensToKeychain(tokens)
        return tokens
    }

    /// Returns a valid access token, automatically refreshing it if expired.
    func validAccessToken(clientID: String) async throws -> String {
        guard let tokens = cachedTokens else {
            throw GoogleAuthError.notSignedIn
        }
        // Still valid with 2-minute safety buffer
        if tokens.expiresAt > Date().addingTimeInterval(120) {
            return tokens.accessToken
        }
        guard let refreshToken = tokens.refreshToken else {
            throw GoogleAuthError.notSignedIn
        }
        let refreshed = try await refreshAccessToken(
            refreshToken: refreshToken,
            clientID: clientID.trimmingCharacters(in: .whitespacesAndNewlines),
            previousEmail: tokens.userEmail
        )
        saveTokensToKeychain(refreshed)
        return refreshed.accessToken
    }

    // MARK: - ASWebAuthenticationSession

    private func startWebAuthSession(url: URL, callbackScheme: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackScheme
            ) { [weak self] callbackURL, error in
                Task { @MainActor in
                    self?.currentSession = nil
                }
                if let error = error as? ASWebAuthenticationSessionError,
                   error.code == .canceledLogin {
                    continuation.resume(throwing: GoogleAuthError.cancelled)
                    return
                }
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let callbackURL,
                      let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                    continuation.resume(throwing: GoogleAuthError.missingAuthCode)
                    return
                }
                continuation.resume(returning: code)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.currentSession = session
            session.start()
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return keyWindow
        }
        return ASPresentationAnchor()
    }

    // MARK: - Token Requests

    private func exchangeCodeForTokens(
        code: String,
        clientID: String,
        redirectURI: String,
        codeVerifier: String
    ) async throws -> GoogleTokens {
        let params: [String: String] = [
            "client_id": clientID,
            "code": code,
            "code_verifier": codeVerifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI
        ]
        return try await performTokenRequest(params: params, fallbackRefreshToken: nil, fallbackEmail: nil)
    }

    private func refreshAccessToken(
        refreshToken: String,
        clientID: String,
        previousEmail: String?
    ) async throws -> GoogleTokens {
        let params: [String: String] = [
            "client_id": clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        return try await performTokenRequest(
            params: params,
            fallbackRefreshToken: refreshToken,
            fallbackEmail: previousEmail
        )
    }

    private func performTokenRequest(
        params: [String: String],
        fallbackRefreshToken: String?,
        fallbackEmail: String?
    ) async throws -> GoogleTokens {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(params)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "HTTP error"
            throw GoogleAuthError.tokenExchangeFailed(body)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let accessToken = json?["access_token"] as? String else {
            throw GoogleAuthError.tokenExchangeFailed("Respuesta sin access_token")
        }

        let expiresIn = (json?["expires_in"] as? Double) ?? 3600
        let refreshToken = (json?["refresh_token"] as? String) ?? fallbackRefreshToken
        var email = fallbackEmail

        if email == nil {
            email = await fetchUserEmail(accessToken: accessToken)
        }

        return GoogleTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(expiresIn),
            userEmail: email
        )
    }

    private func fetchUserEmail(accessToken: String) async -> String? {
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/oauth2/v2/userinfo")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json["email"] as? String
    }

    // MARK: - PKCE & Helpers

    private func reverseClientID(_ clientID: String) -> String? {
        let parts = clientID.components(separatedBy: ".")
        guard parts.count >= 4 else { return nil }
        return parts.reversed().joined(separator: ".")
    }

    private func generatePKCE() -> (verifier: String, challenge: String) {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = base64URLEncode(Data(bytes))
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = base64URLEncode(Data(digest))
        return (verifier, challenge)
    }

    private func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func formEncode(_ params: [String: String]) -> Data? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=")
        let joined = params.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
        return joined.data(using: .utf8)
    }

    // MARK: - Keychain

    private func saveTokensToKeychain(_ tokens: GoogleTokens) {
        guard let data = try? JSONEncoder().encode(tokens) else { return }
        deleteTokensFromKeychain()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private func loadTokensFromKeychain() -> GoogleTokens? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(GoogleTokens.self, from: data)
    }

    private func deleteTokensFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
