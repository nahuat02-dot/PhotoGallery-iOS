import Foundation
import UIKit

final class EventStore {
    static let shared = EventStore()

    private let fm = FileManager.default
    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()
    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var framesDirectory: URL {
        let url = documentsURL.appendingPathComponent("Frames", isDirectory: true)
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    var capturesDirectory: URL {
        let url = documentsURL.appendingPathComponent("Captures", isDirectory: true)
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var eventsFileURL: URL {
        documentsURL.appendingPathComponent("events.json")
    }

    private var settingsFileURL: URL {
        documentsURL.appendingPathComponent("settings.json")
    }

    // MARK: - Events

    func loadEvents() -> [PhotoEvent] {
        guard let data = try? Data(contentsOf: eventsFileURL),
              let events = try? decoder.decode([PhotoEvent].self, from: data) else {
            return []
        }
        return events
    }

    func saveEvents(_ events: [PhotoEvent]) {
        guard let data = try? encoder.encode(events) else { return }
        try? data.write(to: eventsFileURL, options: .atomic)
    }

    // MARK: - Settings

    func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsFileURL),
              let settings = try? decoder.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    func saveSettings(_ settings: AppSettings) {
        guard let data = try? encoder.encode(settings) else { return }
        try? data.write(to: settingsFileURL, options: .atomic)
    }

    // MARK: - Frame PNG Storage

    func saveFramePNGData(_ data: Data, for eventId: UUID) throws -> String {
        let fileName = "frame_\(eventId.uuidString).png"
        let destination = framesDirectory.appendingPathComponent(fileName)
        try data.write(to: destination, options: .atomic)
        return fileName
    }

    func loadFrameImage(fileName: String?) -> UIImage? {
        guard let fileName else { return nil }
        let url = framesDirectory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func deleteFrame(fileName: String?) {
        guard let fileName else { return }
        let url = framesDirectory.appendingPathComponent(fileName)
        try? fm.removeItem(at: url)
    }

    // MARK: - Captured Photos Local Cache

    func saveCaptureData(_ data: Data, fileName: String) throws -> String {
        let destination = capturesDirectory.appendingPathComponent(fileName)
        try data.write(to: destination, options: .atomic)
        return fileName
    }

    func loadCaptureImage(relativePath: String?) -> UIImage? {
        guard let relativePath else { return nil }
        let url = capturesDirectory.appendingPathComponent(relativePath)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func captureFileURL(relativePath: String?) -> URL? {
        guard let relativePath else { return nil }
        return capturesDirectory.appendingPathComponent(relativePath)
    }
}
