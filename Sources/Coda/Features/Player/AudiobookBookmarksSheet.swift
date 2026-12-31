import SwiftUI

struct AudiobookBookmarksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = AudiobookStore.shared
    @ObservedObject private var player = PlayerService.shared

    private var bookmarks: [AudiobookBookmark] {
        _ = store.revision
        return player.audiobookBookmarks
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        player.addAudiobookBookmark()
                    } label: {
                        Label("添加当前进度", systemImage: "bookmark.fill")
                    }
                }
                Section("书签") {
                    if bookmarks.isEmpty {
                        Text("还没有书签")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(bookmarks) { bookmark in
                            Button {
                                player.jumpToAudiobookBookmark(bookmark)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(Self.clock(bookmark.position))
                                        .monospacedDigit()
                                    Spacer()
                                    Image(systemName: "play.fill")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    player.removeAudiobookBookmark(bookmark)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("书签")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
