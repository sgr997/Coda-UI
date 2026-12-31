import Combine
import Foundation

extension Track {
    /// Plugin-provided kind (`audiobook`, `cloud`, …).
    var pluginKind: String? {
        platformSong?.reference.pluginData?[PluginModels.kindKey]?.string
    }

    /// Long-form audio: explicitly marked by the plugin, or long enough that
    /// treating it as a song would be wrong.
    var isAudiobook: Bool {
        if let kind = pluginKind?.lowercased(),
           ["audiobook", "podcast", "有声书", "播客"].contains(kind) {
            return true
        }
        return duration >= 1800
    }

    /// Stable key for per-book bookmarks and playback rate.
    var audiobookIdentity: String { "\(provider.rawValue):\(id)" }
}

struct AudiobookBookmark: Codable, Identifiable, Equatable {
    let id: UUID
    var position: TimeInterval
    let createdAt: Date
}

/// Per-book bookmarks and playback rate, persisted locally.
@MainActor
final class AudiobookStore: ObservableObject {
    static let shared = AudiobookStore()
    private static let storageKey = "coda.audiobook.v1"
    private static let maxIdentities = 300
    private static let maxBookmarksPerBook = 200

    private struct Payload: Codable {
        var rates: [String: Double] = [:]
        var bookmarks: [String: [AudiobookBookmark]] = [:]
        var positions: [String: Double] = [:]
    }

    @Published private(set) var revision = 0
    private var payload: Payload

    private init() {
        payload = UserDefaults.standard.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(Payload.self, from: $0) } ?? Payload()
    }

    func rate(for identity: String) -> Double? { payload.rates[identity] }

    func position(for identity: String) -> Double? { payload.positions[identity] }

    func setPosition(_ position: Double, for identity: String) {
        guard position.isFinite, position >= 0 else { return }
        payload.positions[identity] = position
        trim()
        save()
    }

    func setRate(_ rate: Double, for identity: String) {
        payload.rates[identity] = rate
        trim()
        save()
    }

    func bookmarks(for identity: String) -> [AudiobookBookmark] {
        (payload.bookmarks[identity] ?? []).sorted { $0.position < $1.position }
    }

    @discardableResult
    func addBookmark(for identity: String, position: TimeInterval) -> AudiobookBookmark? {
        guard position.isFinite, position >= 0 else { return nil }
        var list = payload.bookmarks[identity] ?? []
        if let existing = list.first(where: { abs($0.position - position) <= 2 }) {
            return existing
        }
        let bookmark = AudiobookBookmark(id: UUID(), position: position, createdAt: Date())
        list.append(bookmark)
        if list.count > Self.maxBookmarksPerBook {
            list = Array(list.sorted { $0.createdAt > $1.createdAt }.prefix(Self.maxBookmarksPerBook))
        }
        payload.bookmarks[identity] = list
        trim()
        save()
        return bookmark
    }

    func removeBookmark(id: UUID, for identity: String) {
        guard var list = payload.bookmarks[identity] else { return }
        list.removeAll { $0.id == id }
        payload.bookmarks[identity] = list.isEmpty ? nil : list
        save()
    }

    private func trim() {
        if payload.rates.count > Self.maxIdentities {
            payload.rates = Dictionary(uniqueKeysWithValues: payload.rates.sorted { $0.value > $1.value }.prefix(Self.maxIdentities).map { ($0.key, $0.value) })
        }
        if payload.positions.count > Self.maxIdentities {
            payload.positions = Dictionary(uniqueKeysWithValues: payload.positions.sorted { $0.value > $1.value }.prefix(Self.maxIdentities).map { ($0.key, $0.value) })
        }
        if payload.bookmarks.count > Self.maxIdentities {
            payload.bookmarks = Dictionary(uniqueKeysWithValues: payload.bookmarks
                .sorted { ($0.value.map(\.createdAt).max() ?? .distantPast) > ($1.value.map(\.createdAt).max() ?? .distantPast) }
                .prefix(Self.maxIdentities).map { ($0.key, $0.value) })
        }
    }

    private func save() {
        revision += 1
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
