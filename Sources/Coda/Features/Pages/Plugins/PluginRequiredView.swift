import SwiftUI

/// Shown wherever the app would otherwise render an empty page because no
/// platform plugin is installed yet. Coda ships no platform, so this is the
/// first thing a new user sees; it must lead straight to the plugin settings
/// instead of leaving them on a blank shelf.
struct PluginRequiredView: View {
    var title: LocalizedStringKey = "先安装一个音源插件"
    var message: LocalizedStringKey = "Coda 不内置音乐平台。安装插件后即可搜索、播放并同步歌单。"
    var buttonTitle: LocalizedStringKey = "前往插件设置"
    var action: (() -> Void)?

    @Environment(\.openDestination) private var openDestination
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: Theme.Spacing.group) {
            ZStack(alignment: .bottomTrailing) {
                appIcon
                    .resizable()
                    .scaledToFit()
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.16), radius: 12, y: 5)
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Theme.accent, in: Circle())
                    .overlay(Circle().stroke(Theme.LikedMusic.surface(colorScheme), lineWidth: 3))
                    .offset(x: 6, y: 6)
            }
            .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.small) {
                Text(title)
                    .font(Theme.Typography.sectionTitle)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(Theme.Typography.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                if let action { action() } else { openDestination(.settings(.plugins)) }
            } label: {
                Text(buttonTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .controlSize(.large)
        }
        .frame(maxWidth: 340)
        .padding(.horizontal, Theme.Layout.contentInset)
        .padding(.vertical, 44)
        .frame(maxWidth: .infinity)
    }

    private var appIcon: Image {
        #if os(macOS)
        Image(nsImage: NSApplication.shared.applicationIconImage)
        #else
        Image("CodaLogo")
        #endif
    }
}
