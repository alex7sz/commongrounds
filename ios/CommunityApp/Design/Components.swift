import SwiftUI

struct AvatarView: View {
    let user: User
    var size: CGFloat = 32
    var body: some View {
        Text(user.initials)
            .font(.app(size * 0.38, .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(user.tint.gradient, in: Circle())
            .overlay(Circle().stroke(Palette.surface, lineWidth: 2))
    }
}

struct AvatarStack: View {
    let users: [User]
    var size: CGFloat = 28
    var maxShown = 4
    var body: some View {
        HStack(spacing: -size * 0.32) {
            ForEach(Array(users.prefix(maxShown))) { AvatarView(user: $0, size: size) }
            if users.count > maxShown {
                Text("+\(users.count - maxShown)")
                    .font(.app(size * 0.36, .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: size, height: size)
                    .background(Palette.sand, in: Circle())
                    .overlay(Circle().stroke(Palette.surface, lineWidth: 2))
            }
        }
    }
}

/// Photo that fills its frame, cropped and clipped.
struct FilledImage: View {
    let name: String
    var body: some View {
        Color.clear.overlay(Image(name).resizable().scaledToFill()).clipped()
    }
}

struct PhotoTileView: View {
    let tile: PhotoTile
    var body: some View {
        if let name = tile.imageName {
            FilledImage(name: name)
        } else { placeholder }
    }
    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [tile.c1, tile.c2], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.10)).frame(width: 220).offset(x: 90, y: -80)
            Circle().fill(.white.opacity(0.08)).frame(width: 160).offset(x: -100, y: 90)
            Image(systemName: tile.symbol)
                .font(.system(size: 70, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
        }
    }
}

struct FilterChip: View {
    let title: String
    var symbol: String? = nil
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)) }
                Text(title).font(.app(14, .semibold))
            }
            .padding(.horizontal, 13).padding(.vertical, 8)
            .foregroundStyle(selected ? Palette.cream : Palette.ink)
            .background(selected ? Palette.ink : Palette.sand, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var tint: Color = Palette.primary
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .bold)) }
            Text(text).font(.app(12, .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(tint.opacity(0.12), in: Capsule())
    }
}

struct PrimaryButton: View {
    let title: String
    var symbol: String? = nil
    var filled = true
    var tint: Color = Palette.primary
    var fg: Color = Palette.onPrimary
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.app(16, .bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(filled ? fg : tint)
            .background(filled ? tint : tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct FAB: View {
    let label: String
    var symbol = "plus"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 15, weight: .bold))
                Text(label).font(.app(15, .bold))
            }
            .foregroundStyle(Palette.onPrimary)
            .padding(.horizontal, 18).padding(.vertical, 14)
            .background(Palette.primary, in: Capsule())
            .overlay(Capsule().stroke(Palette.cream, lineWidth: 3))
            .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 18).padding(.bottom, 14)
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.app(20, .bold)).foregroundStyle(Palette.ink).lineLimit(2)
            Spacer(minLength: 0)
            if let trailing, let action {
                Button(trailing, action: action)
                    .font(.app(14, .semibold)).foregroundStyle(Palette.primary)
            }
        }
        .padding(.horizontal, 16)
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(Palette.moss)
            Text(title).font(.app(18, .bold)).foregroundStyle(Palette.ink)
            Text(message).font(.app(14)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .padding(40).frame(maxWidth: .infinity)
    }
}

extension View {
    func card(padding: CGFloat = 0) -> some View {
        self.padding(padding)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Palette.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
    }
    func fieldStyle() -> some View {
        self.padding(14)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.line))
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.sun)
            Text(text).font(.app(14, .semibold)).foregroundStyle(Palette.cream)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Palette.ink, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
    }
}

/// Wraps every tab root: shared top header with the multi-select community bar.
struct ScreenFrame<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            TopHeader().zIndex(1)
            content
        }
        .background(Palette.cream.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Community profile picture (photo if available, otherwise gradient + symbol).
struct CommunityAvatar: View {
    let community: Community?
    var size: CGFloat = 40
    var body: some View {
        Group {
            if let name = community?.imageName {
                Image(name).resizable().scaledToFill()
            } else {
                Image(systemName: community?.symbol ?? "house.fill")
                    .font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background((community?.tint ?? Palette.primary).gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
