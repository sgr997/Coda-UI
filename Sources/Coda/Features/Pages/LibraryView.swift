import SwiftUI

// The same library page is used by phone tabs and compact windows.

struct LibraryView: View {
    @Binding var showLogin: Bool
    @Environment(\.openDestination) private var openDestination
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var account: AccountStore
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var plugins = PluginManager.shared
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

    /// Logged-out library: one compact sign-in card and four local shortcuts,
    /// so the page still has an identity without a signed-in account.
    private var guestLibraryPage: some View {
        let loginProvider = MusicProvider.allCases.first { $0.supports(.login) }
        return ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                AppTabRootTitleHeader(pageGapBelow: Theme.Spacing.section)
                if loginProvider != nil {
                    guestLoginCard
                        .padding(.horizontal, phoneLayout.contentInset)
                        .padding(.top, Theme.Spacing.component)
                }
                HStack(spacing: 0) {
                    guestShortcut(title: "历史", icon: "clock") {
                        openDestination(.sidebar(.recents))
                    }
                    guestShortcut(title: "下载", icon: "arrow.down") {
                        openDestination(.downloadTasks)
                    }
                    guestShortcut(title: "收藏", icon: "heart.fill") {
                        openDestination(.sidebar(.likedSongs))
                    }
                    guestShortcut(title: "本地", icon: "list.bullet.rectangle") {
                        openDestination(.downloaded)
                    }
                }
                .padding(.horizontal, phoneLayout.contentInset - 8)
                .padding(.top, Theme.Spacing.component)
                PlayerClearanceSpacer()
            }
            .appTabRootTitleLift()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.LikedMusic.background(colorScheme))
    }

    private var guestLoginCard: some View {
        HStack(spacing: Theme.Spacing.control) {
            Circle()
                .fill(Color.primary.opacity(0.075))
                .frame(width: 38, height: 38)
                .overlay {
                    Image(systemName: "person.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text("登录 Coda")
                    .font(Theme.Typography.cardTitle)
                Text("同步歌单、收藏与听歌记录")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button("登录") { showLogin = true }
                .font(Theme.Typography.secondary.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 34)
                .background(Theme.accent, in: Capsule())
                .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.Spacing.component)
        .frame(height: 72)
        .background(Theme.LikedMusic.surface(colorScheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(.primary.opacity(0.06), lineWidth: 1))
    }

    private func guestShortcut(title: LocalizedStringKey, icon: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Circle()
                    .fill(Theme.LikedMusic.surface(colorScheme))
                    .frame(width: 54, height: 54)
                    .overlay {
                        Image(systemName: icon)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .overlay(Circle().strokeBorder(.primary.opacity(0.055), lineWidth: 1))
                Text(title)
                    .font(Theme.Typography.secondary)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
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
