import Foundation

enum GoogleDriveError: LocalizedError {
    case apiError(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .apiError(let msg): return "Google Drive: \(msg)"
        case .invalidResponse: return "Respuesta inválida de Google Drive."
        }
    }
}

struct DriveUploadedFile {
    let id: String
    let webViewLink: String
}

struct DriveEventFolders {
    let eventFolderId: String
    let originalsFolderId: String
    let framedFolderId: String
    let framedFolderURL: String
}

final class GoogleDriveService {
    static let shared = GoogleDriveService()

    private let driveBaseURL = "https://www.googleapis.com/drive/v3/files"
    private let uploadBaseURL = "https://www.googleapis.com/upload/drive/v3/files"

    /// Ensures the event folder structure exists inside Google Drive:
    /// `rootAppFolderName / eventName / Originales`
    /// `rootAppFolderName / eventName / Con Marco` (set to public reader so guests can scan Event QR)
    func ensureEventFolders(
        rootAppFolderName: String,
        eventName: String,
        accessToken: String
    ) async throws -> DriveEventFolders {
        let appRootId = try await findOrCreateFolder(
            name: rootAppFolderName,
            parentId: nil,
            accessToken: accessToken
        )
        let eventFolderId = try await findOrCreateFolder(
            name: eventName,
            parentId: appRootId,
            accessToken: accessToken
        )
        let originalsId = try await findOrCreateFolder(
            name: "Originales",
            parentId: eventFolderId,
            accessToken: accessToken
        )
        let framedId = try await findOrCreateFolder(
            name: "Con Marco",
            parentId: eventFolderId,
            accessToken: accessToken
        )

        // Make "Con Marco" folder readable by anyone with the link (for Full Event QR & guest downloads)
        try await makePublicReadable(fileId: framedId, accessToken: accessToken)

        return DriveEventFolders(
            eventFolderId: eventFolderId,
            originalsFolderId: originalsId,
            framedFolderId: framedId,
            framedFolderURL: "https://drive.google.com/drive/folders/\(framedId)"
        )
    }

    /// Uploads a JPEG file using Drive API v3 multipart upload.
    func uploadJPEG(
        data: Data,
        fileName: String,
        folderId: String,
        makePublic: Bool,
        accessToken: String
    ) async throws -> DriveUploadedFile {
        let boundary = "Boundary-\(UUID().uuidString)"
        let url = URL(string: "\(uploadBaseURL)?uploadType=multipart&fields=id,webViewLink")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let metadata: [String: Any] = [
            "name": fileName,
            "parents": [folderId]
        ]
        let metadataJSON = try JSONSerialization.data(withJSONObject: metadata)

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json; charset=UTF-8\r\n\r\n".data(using: .utf8)!)
        body.append(metadataJSON)
        body.append("\r\n--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: respData, encoding: .utf8) ?? "Error al subir archivo"
            throw GoogleDriveError.apiError(errText)
        }

        guard let json = try JSONSerialization.jsonObject(with: respData) as? [String: Any],
              let id = json["id"] as? String else {
            throw GoogleDriveError.invalidResponse
        }

        if makePublic {
            try await makePublicReadable(fileId: id, accessToken: accessToken)
        }

        let webViewLink = (json["webViewLink"] as? String) ?? "https://drive.google.com/file/d/\(id)/view"
        return DriveUploadedFile(id: id, webViewLink: webViewLink)
    }

    // MARK: - Folder & Permission Helpers

    private func findOrCreateFolder(
        name: String,
        parentId: String?,
        accessToken: String
    ) async throws -> String {
        if let existingId = try await findFolder(name: name, parentId: parentId, accessToken: accessToken) {
            return existingId
        }
        return try await createFolder(name: name, parentId: parentId, accessToken: accessToken)
    }

    private func findFolder(
        name: String,
        parentId: String?,
        accessToken: String
    ) async throws -> String? {
        let escapedName = name.replacingOccurrences(of: "'", with: "\\'")
        var query = "mimeType='application/vnd.google-apps.folder' and name='\(escapedName)' and trashed=false"
        if let parentId {
            query += " and '\(parentId)' in parents"
        }

        var components = URLComponents(string: driveBaseURL)!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "fields", value: "files(id,name)"),
            URLQueryItem(name: "pageSize", value: "1")
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "Error buscando carpeta"
            throw GoogleDriveError.apiError(errText)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = json["files"] as? [[String: Any]],
              let firstId = files.first?["id"] as? String else {
            return nil
        }
        return firstId
    }

    private func createFolder(
        name: String,
        parentId: String?,
        accessToken: String
    ) async throws -> String {
        var request = URLRequest(url: URL(string: "\(driveBaseURL)?fields=id")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var payload: [String: Any] = [
            "name": name,
            "mimeType": "application/vnd.google-apps.folder"
        ]
        if let parentId {
            payload["parents"] = [parentId]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "Error creando carpeta"
            throw GoogleDriveError.apiError(errText)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? String else {
            throw GoogleDriveError.invalidResponse
        }
        return id
    }

    func makePublicReadable(fileId: String, accessToken: String) async throws {
        let url = URL(string: "\(driveBaseURL)/\(fileId)/permissions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: Any] = [
            "role": "reader",
            "type": "anyone"
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "Error dando permiso público"
            throw GoogleDriveError.apiError(errText)
        }
    }
}
