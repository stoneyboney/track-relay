import Foundation

/// Where snapshots get written. Abstracted so tests can use an in-memory
/// store instead of touching real app storage.
protocol PersistenceStore {
    func save<T: Encodable>(_ value: T, as key: PersistenceKey) throws
    func load<T: Decodable>(_ type: T.Type, from key: PersistenceKey) -> T?
    func clear(_ key: PersistenceKey)
}

enum PersistenceKey: String, CaseIterable {
    case raceSession = "race-session"
    case appSettings = "app-settings"

    var filename: String { "\(rawValue).json" }
}

/// JSON files under Application Support. Small payloads (a race is well under
/// 100 KB), written eagerly so an unexpected termination mid-race loses
/// nothing that was already committed.
struct FilePersistenceStore: PersistenceStore {
    let directory: URL

    /// Defaults to Application Support; tests inject a temp directory.
    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.directory = base.appendingPathComponent("TrackRelayPlanner", isDirectory: true)
        }
    }

    private func url(for key: PersistenceKey) -> URL {
        directory.appendingPathComponent(key.filename)
    }

    func save<T: Encodable>(_ value: T, as key: PersistenceKey) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: url(for: key), options: .atomic)
    }

    /// Returns nil for "nothing saved" and for anything unreadable — a corrupt
    /// or stale-schema file should degrade to a fresh start, never crash the
    /// app on launch.
    func load<T: Decodable>(_ type: T.Type, from key: PersistenceKey) -> T? {
        guard let data = try? Data(contentsOf: url(for: key)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    func clear(_ key: PersistenceKey) {
        try? FileManager.default.removeItem(at: url(for: key))
    }
}

/// Test double. Keeps encoded bytes rather than the original value so it
/// exercises the same round-trip as the file store.
final class InMemoryPersistenceStore: PersistenceStore {
    private var storage: [PersistenceKey: Data] = [:]

    init() {}

    func save<T: Encodable>(_ value: T, as key: PersistenceKey) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        storage[key] = try encoder.encode(value)
    }

    func load<T: Decodable>(_ type: T.Type, from key: PersistenceKey) -> T? {
        guard let data = storage[key] else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    func clear(_ key: PersistenceKey) {
        storage[key] = nil
    }
}
