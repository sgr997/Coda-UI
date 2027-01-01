import Combine
import Foundation

/// Playlists saved on this device, independent of a platform subscription.
@MainActor
final class LocalSavedPlaylists: ObservableObject {
    static let shared = LocalSavedPlaylists()
    private static let storageKey = "coda.localSavedPlaylists.v1"

    struct Saved: Codable, Identifiable, Equatable {
        let id: Int
        let name: String
        let coverURL: String?
        let trackCount: Int
        let provider: String
        let savedAt: Date

        var musicProvider: MusicProvider { MusicProvider(rawValue: provider) ?? .netease }
    }

    @Published private(set) var items: [Saved] = []

    private init() {
        items = UserDefaults.standard.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([Saved].self, from: $0) } ?? []
    }

    func contains(_ id: Int) -> Bool {
        items.contains { $0.id == id }
    }

    func toggle(id: Int, name: String, coverURL: String?, trackCount: Int, provider: MusicProvider) {
        if contains(id) {
            items.removeAll { $0.id == id }
        } else {
            items.insert(Saved(id: id, name: name, coverURL: coverURL, trackCount: trackCount,
                               provider: provider.rawValue, savedAt: Date()), at: 0)
        }
        save()
    }

    func remove(_ id: Int) {
        items.removeAll { $0.id == id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
