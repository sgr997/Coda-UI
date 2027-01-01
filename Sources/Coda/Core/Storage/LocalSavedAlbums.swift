import Combine
import Foundation

/// Albums and audiobook collections saved on this device, independent of a platform account.
@MainActor
final class LocalSavedAlbums: ObservableObject {
    static let shared = LocalSavedAlbums()
    private static let storageKey = "coda.localSavedAlbums.v1"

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

    func contains(_ id: Int, provider: MusicProvider) -> Bool {
        items.contains { $0.id == id && $0.provider == provider.rawValue }
    }

    func toggle(id: Int, name: String, coverURL: String?, trackCount: Int, provider: MusicProvider) {
        if contains(id, provider: provider) {
            items.removeAll { $0.id == id && $0.provider == provider.rawValue }
        } else {
            items.insert(Saved(id: id, name: name, coverURL: coverURL, trackCount: trackCount,
                               provider: provider.rawValue, savedAt: Date()), at: 0)
        }
        save()
    }

    func remove(_ id: Int, provider: MusicProvider) {
        items.removeAll { $0.id == id && $0.provider == provider.rawValue }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
