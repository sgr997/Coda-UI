import SwiftUI

// The same library page is used by phone tabs and compact windows.

struct LibraryView: View {
    @Binding var showLogin: Bool
    @Environment(\.openDestination) private var openDestination
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var localSaved = LocalSavedPlaylists.shared
    @ObservedObject private var localSavedAlbums = LocalSavedAlbums.shared
    @State private var showSettings = false

    var phoneLayout = PhonePageLayout()
    private var isPhone: Bool { phoneLayout.isEnabled }

    var body: some View {
        libraryPage
        .textCase(nil)
        .appTabRootNavigationTitle(String(localized: "音乐库"))
        .panelRefresh(key: "ios-library:\(account.sessionRevision):\(account.libraryRevision):\(SidebarResources.playbackRevision)") { force in
            async let saved: Void = AggregateCollections.shared.refresh(force: force)
            await refresh(force: force)
            await saved
        }
        .toolbar {
            if isPhone {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(.primary)
                    }
                    .tint(.primary)
                    .accessibilityLabel("设置")
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                SettingsView()
                    .navigationTitle("设置")
                    .navigationDestination(for: Destination.self) { destination in
                        // Settings only links to its own pages; the rest goes through openDestination below.
                        if case .settings(let page) = destination { SettingsPageView(page: page) }
                    }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") {
                                showSettings = false
                            }
                        }
                    }
            }
            .modifier(SettingsDestinationRouting { destination in
                showSettings = false
                openDestination(destination)
            })
        }
    }

    private func refresh(force: Bool) async {
        if account.provider.supports(.profileStatistics), account.authenticatedAccountID != nil {
            if isPhone { await account.refreshSublists(force: force) }
            return
        }
        await account.refreshLibrary(force: force)
        if account.provider.supports(.collectionArtists) { await account.refreshSublists(force: force) }
    }

    private var libraryPage: some View {
        let entries = LibraryAccountEntry.enabled
        let activeAvatar = LibraryAccountEntry.activeAvatarURL(in: entries, activeProvider: account.provider)
        return ProfileDetailPage(artworkBackdropURL: isPhone ? nil : activeAvatar,
                                 usesArtworkBackdrop: !isPhone) {
            // Its own stack, so the title can lift it on phone/compact; same spacing as the page's.
            VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                // The section spacing, then the account header's top padding.
                AppTabRootTitleHeader(pageGapBelow: Theme.Spacing.section + Theme.Spacing.component)
                accountHeader
                    .padding(.horizontal, phoneLayout.contentInset)
                    .padding(.top, Theme.Spacing.component)
                if !localSavedEntries.isEmpty { localSavedShelf }
                if !aggregate.providers.isEmpty { AggregateLibrarySections() }
                PlayerClearanceSpacer()
            }
            .appTabRootTitleLift()
        }
    }

    private enum LocalSavedKind { case playlist, album }

    private struct LocalSavedEntry: Identifiable {
        let kind: LocalSavedKind
        let savedID: Int
        let name: String
        let coverURL: String?
        let trackCount: Int
        let provider: MusicProvider
        var id: String { "\(kind)-\(provider.rawValue)-\(savedID)" }
    }

    private var localSavedEntries: [LocalSavedEntry] {
        localSaved.items.map {
            LocalSavedEntry(kind: .playlist, savedID: $0.id, name: $0.name, coverURL: $0.coverURL,
                            trackCount: $0.trackCount, provider: $0.musicProvider)
        } + localSavedAlbums.items.map {
            LocalSavedEntry(kind: .album, savedID: $0.id, name: $0.name, coverURL: $0.coverURL,
                            trackCount: $0.trackCount, provider: $0.musicProvider)
        }
    }

    private var localSavedShelf: some View {
        VStack(alignment: .leading, spacing: HomeLayout.headerSpacing) {
            SectionHeader(title: "本地收藏")
                .padding(.horizontal, phoneLayout.contentInset)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.component) {
                    ForEach(localSavedEntries) { item in
                        NavigationLink(value: item.kind == .playlist ? Destination.playlist(item.savedID) : Destination.album(item.savedID)) {
                            PlaylistCoverCard(playlist: PlaylistSummary(id: item.savedID, name: item.name,
                                                                         coverURL: item.coverURL,
                                                                         trackCount: item.trackCount),
                                              size: Theme.Layout.cardSize,
                                              cornerRadius: Theme.Radius.cover,
                                              badge: item.provider)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                if item.kind == .playlist {
                                    localSaved.remove(item.savedID, provider: item.provider)
                                } else {
                                    localSavedAlbums.remove(item.savedID, provider: item.provider)
                                }
                            } label: {
                                Label("移除本地收藏", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, phoneLayout.contentInset)
            }
        }
    }

    private var accountHeader: some View {
        LibraryAccountHeader(
            entries: LibraryAccountEntry.enabled,
            hasCollections: !aggregate.providers.isEmpty,
            onLogin: { showLogin = true },
            onRecents: { openPhoneShortcut(.recents, requiresLogin: false) },
            onDownloads: { openPhoneShortcut(.downloaded, requiresLogin: false) },
            onCollections: { openPhoneShortcut(.collections, requiresLogin: false) },
            extras: profileExtras,
            activeProvider: account.provider,
            onSelectProvider: LibraryAccountEntry.switchPrimaryProvider,
            onLiked: { openPhoneShortcut(.likedSongs, requiresLogin: false) },
            hasLiked: !aggregate.providers.isEmpty,
            menuExtras: profileMenuExtras
        )
    }

    private var profileMenuExtras: [LibraryShortcut] {
        guard aggregate.providers.contains(where: { $0.supports(.playRanking) }) else { return [] }
        return [
            LibraryShortcut(title: String(localized: "排行"), icon: "chart.bar") {
                openPhoneShortcut(.playRanking)
            }
        ]
    }

    private func openPhoneShortcut(_ destination: Destination, requiresLogin: Bool = true) {
        if requiresLogin && !account.hasAuthCookie {
            showLogin = true
        } else {
            openDestination(destination)
        }
    }

    private var profileExtras: [LibraryShortcut] {
        [
            LibraryShortcut(title: String(localized: "云盘"), icon: "icloud", isDisabled: !aggregate.hasCloud) {
                openPhoneShortcut(.cloud)
            },
            LibraryShortcut(title: String(localized: "报告"), icon: "chart.pie") {
                openPhoneShortcut(.listeningReport, requiresLogin: false)
            }
        ]
    }
}

/// Hands the settings sheet a navigation action that stays equal across body
/// passes. The router is held here, not as `LibraryView`'s own `@State`:
/// `LibraryView` is a tab root rebuilt on every window body pass, and a fresh
/// reference-typed initial value made each copy differ from the last. The
/// iOS 26 TabView then reconfigured itself on every pass, swapping in a new,
/// still empty mini player accessory, so opening the player found no zoom
/// source and grew it out of the middle of the screen.
private struct SettingsDestinationRouting: ViewModifier {
    let handler: (Destination) -> Void
    @State private var router = DestinationRouter()

    func body(content: Content) -> some View {
        content.environment(\.openDestination, router.action(handler))
    }
}
