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

    /// Logged-out library: downloads and local history are useful without any
    /// account, so do not reduce the whole tab to a giant sign-in prompt.
    private var guestLibraryPage: some View {
        let downloadsCount = downloads.downloadedSongs().count
        let historyCount = localHistory.records.count
        let loginProvider = MusicProvider.allCases.first { $0.supports(.login) }
        return ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                AppTabRootTitleHeader(pageGapBelow: Theme.Spacing.section + Theme.Spacing.component)
                VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                    Text("本地音乐")
                        .font(Theme.Typography.sectionTitle)
                    Text("下载和播放记录保存在本机，不需要登录。")
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, phoneLayout.contentInset)
                .padding(.top, Theme.Spacing.component)

                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: Theme.Spacing.component),
                    GridItem(.flexible(), spacing: Theme.Spacing.component),
                ], spacing: Theme.Spacing.component) {
                    libraryCard(title: "最近播放",
                                subtitle: historyCount == 0 ? "还没有播放记录" : "\(historyCount) 首",
                                icon: "clock.fill") {
                        openDestination(.sidebar(.recents))
                    }
                    libraryCard(title: "已下载",
                                subtitle: downloadsCount == 0 ? "还没有下载歌曲" : "\(downloadsCount) 首",
                                icon: "arrow.down.circle.fill") {
                        openDestination(.sidebar(.downloaded))
                    }
                    libraryCard(title: "听歌报告",
                                subtitle: "查看听歌统计",
                                icon: "chart.pie.fill") {
                        openDestination(.listeningReport)
                    }
                    libraryCard(title: "探索音乐",
                                subtitle: "搜索歌曲、歌手和专辑",
                                icon: "safari.fill") {
                        openDestination(.sidebar(.search))
                    }
                    if aggregate.hasCloud {
                        libraryCard(title: "音乐云盘", subtitle: "上传和管理云盘歌曲", icon: "icloud.fill") {
                            openPhoneShortcut(.cloud)
                        }
                    }
                    if let provider = loginProvider {
                        libraryCard(title: "连接音乐平台",
                                    subtitle: "登录\(provider.name)，同步歌单与收藏",
                                    icon: "person.crop.circle.badge.plus") {
                            showLogin = true
                        }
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

    private func libraryCard(title: LocalizedStringKey, subtitle: String,
                             icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 36, height: 36)
                        .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.Typography.cardTitle)
                    Text(subtitle)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding(Theme.Spacing.component)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(Theme.LikedMusic.surface(colorScheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.primary.opacity(0.06), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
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
