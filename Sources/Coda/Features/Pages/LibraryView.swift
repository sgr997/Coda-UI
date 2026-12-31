import SwiftUI

// The same library page is used by phone tabs and compact windows.

struct LibraryView: View {
    @Binding var showLogin: Bool
    @Environment(\.openDestination) private var openDestination
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var localHistory = LocalPlaybackHistory.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @ObservedObject private var player = PlayerService.shared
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
                    }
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

    @ViewBuilder
    private var libraryPage: some View {
        if plugins.plugins.isEmpty {
            noPluginPage
        } else if LibraryAccountEntry.enabled.isEmpty {
            guestLibraryPage
        } else {
            let entries = LibraryAccountEntry.enabled
            ProfileDetailPage(artworkBackdropURL: isPhone ? nil : entries.first?.avatarURL,
                              usesArtworkBackdrop: !isPhone) {
                // Its own stack, so the title can lift it on phone/compact; same spacing as the page's.
                VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                    // The section spacing, then the account header's top padding.
                    AppTabRootTitleHeader(pageGapBelow: Theme.Spacing.section + Theme.Spacing.component)
                    accountHeader
                        .padding(.horizontal, phoneLayout.contentInset)
                        .padding(.top, Theme.Spacing.component)
                    if !aggregate.providers.isEmpty { AggregateLibrarySections() }
                    PlayerClearanceSpacer()
                }
                .appTabRootTitleLift()
            }
        }
    }

    /// Logged-out library: show what this device actually has instead of a
    /// sign-in prompt or a grid of empty shortcuts.
    private var guestLibraryPage: some View {
        let recent = guestRecentTracks
        let downloaded = downloads.downloadedSongs()
        let loginProvider = MusicProvider.allCases.first { $0.supports(.login) }
        return ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                AppTabRootTitleHeader(pageGapBelow: Theme.Spacing.section + Theme.Spacing.component)
                if recent.isEmpty && downloaded.isEmpty {
                    emptyGuestLibrary
                } else {
                    if !recent.isEmpty {
                        guestSection(title: "最近播放", destination: .sidebar(.recents)) {
                            ForEach(recent.prefix(4)) { track in
                                guestTrackRow(track) {
                                    player.play(tracks: recent, source: .none, startAt: track, context: .recents)
                                }
                            }
                        }
                    }
                    if !downloaded.isEmpty {
                        guestSection(title: "已下载", destination: .sidebar(.downloaded)) {
                            ForEach(downloaded.prefix(3)) { track in
                                guestTrackRow(track) {
                                    player.play(tracks: downloaded, source: .none, startAt: track)
                                }
                            }
                        }
                    }
                }
                HStack(spacing: Theme.Spacing.control) {
                    guestLink(title: "听歌报告", icon: "chart.pie.fill") {
                        openDestination(.listeningReport)
                    }
                    guestLink(title: "探索音乐", icon: "safari.fill") {
                        openDestination(.sidebar(.search))
                    }
                    if let provider = loginProvider {
                        guestLink(title: "连接音乐平台", icon: "person.crop.circle.badge.plus") {
                            showLogin = true
                        }
                        .accessibilityHint("登录\(provider.name)")
                    }
                }
                .padding(.horizontal, phoneLayout.contentInset)
                PlayerClearanceSpacer()
            }
            .appTabRootTitleLift()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.LikedMusic.background(colorScheme))
        .task {
            await localHistory.load()
            await downloads.start()
        }
    }

    /// A current track restored from the player session is still a recent play
    /// even before this device has written its first history entry.
    private var guestRecentTracks: [Track] {
        let history = localHistory.records.map(\.song)
        if !history.isEmpty { return history }
        if let current = player.currentTrack { return [current] }
        return []
    }

    private var emptyGuestLibrary: some View {
        VStack(spacing: Theme.Spacing.control) {
            Image(systemName: "music.note.list")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.tertiary)
            Text("还没有播放记录")
                .font(Theme.Typography.cardTitle)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    private func guestSection<Content: View>(title: LocalizedStringKey, destination: Destination,
                                             @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            HStack {
                Text(title)
                    .font(Theme.Typography.sectionTitle)
                Spacer()
                Button {
                    openDestination(destination)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看全部\(title)")
            }
            VStack(spacing: 0) {
                content()
            }
            .background(Theme.LikedMusic.surface(colorScheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.primary.opacity(0.05), lineWidth: 1))
        }
        .padding(.horizontal, phoneLayout.contentInset)
        .padding(.top, Theme.Spacing.small)
    }

    private func guestTrackRow(_ track: Track, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.control) {
                CachedAsyncImage(url: track.album.picUrl?.resizedImageURL(96))
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.name)
                        .font(Theme.Typography.trackTitle)
                        .lineLimit(1)
                    Text(track.artistNames)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Spacing.control)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func guestLink(title: LocalizedStringKey, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(Theme.Typography.secondary.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Theme.LikedMusic.surface(colorScheme), in: Capsule())
                .overlay(Capsule().strokeBorder(.primary.opacity(0.05), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var noPluginPage: some View {
        ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                AppTabRootTitleHeader(pageGapBelow: Theme.Spacing.section + Theme.Spacing.component)
                PluginRequiredView()
                PlayerClearanceSpacer()
            }
            .appTabRootTitleLift()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.LikedMusic.background(colorScheme))
    }

    private var accountHeader: some View {
        LibraryAccountHeader(
            entries: LibraryAccountEntry.enabled,
            hasCloud: aggregate.hasCloud,
            onLogin: { showLogin = true },
            onCloud: { openPhoneShortcut(.cloud) },
            onRecents: { openPhoneShortcut(.recents, requiresLogin: false) },
            onDownloads: { openPhoneShortcut(.downloaded, requiresLogin: false) },
            extras: profileExtras
        )
    }

    private func openPhoneShortcut(_ destination: Destination, requiresLogin: Bool = true) {
        if requiresLogin && !account.hasAuthCookie {
            showLogin = true
        } else {
            openDestination(destination)
        }
    }

    private var profileExtras: [LibraryShortcut] {
        var extras: [LibraryShortcut] = []
        if !aggregate.providers.isEmpty {
            extras.append(LibraryShortcut(title: String(localized: "我的收藏"), icon: "star") {
                openPhoneShortcut(.collections, requiresLogin: false)
            })
        }
        if account.provider.supports(.playRanking), isPhone {
            extras.append(LibraryShortcut(title: String(localized: "播放排行"), icon: "chart.bar") {
                openPhoneShortcut(.playRanking)
            })
        }
        extras.append(LibraryShortcut(title: String(localized: "听歌报告"), icon: "chart.pie") {
            openPhoneShortcut(.listeningReport, requiresLogin: false)
        })
        return extras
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
