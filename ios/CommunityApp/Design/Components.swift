import SwiftUI

struct AvatarView: View {
    @Environment(Store.self) private var store
    let user: User
    var size: CGFloat = 32
    var body: some View {
        Group {
            if user.id == store.meID, let photo = store.profileImage {
                Color.clear.overlay(Image(uiImage: photo).resizable().scaledToFill()).clipShape(Circle())
                    .frame(width: size, height: size)
            } else {
                Text(user.initials)
                    .font(.app(size * 0.38, .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(user.tint.gradient, in: Circle())
            }
        }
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
    /// Default radius 24 matches the big cards (events, offers). Small cards use 16, like buttons.
    func card(padding: CGFloat = 0, radius: CGFloat = 24) -> some View {
        self.padding(padding)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Palette.line, lineWidth: 1))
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

// MARK: - Search + filter (shared by all list screens)

struct SearchBar: View {
    let placeholder: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
            TextField(placeholder, text: $text).font(.app(15)).submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .background(Palette.sand, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Square slider button next to the search field. Turns green while a filter is active.
struct FilterIcon: View {
    let active: Bool
    var body: some View {
        Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .semibold))
            .foregroundStyle(active ? Palette.onPrimary : Palette.ink)
            .frame(width: 46, height: 44)
            .background(active ? Palette.primary : Palette.sand, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Search field + filter button in one row. `filter` is the button's tap target (a Menu or a Button).
struct SearchFilterRow<F: View>: View {
    let placeholder: String
    @Binding var query: String
    @ViewBuilder var filter: F
    var body: some View {
        HStack(spacing: 10) {
            SearchBar(placeholder: placeholder, text: $query)
            filter
        }
        .padding(.horizontal, 16)
    }
}

/// Slim line under the search row that shows what is filtered, with a Clear action. Hidden when nothing is active.
struct ActiveFilters<Pills: View>: View {
    let active: Bool
    let onClear: () -> Void
    @ViewBuilder var pills: Pills
    var body: some View {
        if active {
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { pills } }
                Button("Clear", action: onClear).font(.app(13, .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Filter popover (Wanted / Offered)

protocol FilterCategory: CaseIterable, Identifiable, Hashable {
    var title: String { get }
    var symbol: String { get }
    var tint: Color { get }
}
extension SkillCategory: FilterCategory { var title: String { rawValue } }
extension ResourceCategory: FilterCategory { var title: String { rawValue }; var tint: Color { gradient.0 } }

/// Small floating filter card that opens anchored to the filter button. Changes apply live; tap outside to close.
struct FilterPopover<C: FilterCategory>: View where C.AllCases: RandomAccessCollection {
    var modeTitles: (all: String, mine: String)? = nil
    @Binding var mineOnly: Bool
    @Binding var categories: Set<C>

    private var hasFilters: Bool { mineOnly || !categories.isEmpty }
    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let modeTitles {
                HStack(spacing: 8) {
                    option(modeTitles.all, symbol: nil, tint: Palette.primary, on: !mineOnly) { mineOnly = false }
                    option(modeTitles.mine, symbol: nil, tint: Palette.primary, on: mineOnly) { mineOnly = true }
                }
            }
            HStack {
                Text("Category").font(.app(13, .bold)).foregroundStyle(Palette.muted)
                Spacer()
                Button("Clear") { withAnimation(.snappy) { mineOnly = false; categories = [] } }
                    .font(.app(13, .semibold)).foregroundStyle(hasFilters ? Palette.primary : Palette.muted.opacity(0.4))
                    .disabled(!hasFilters)
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(C.allCases) { c in
                    option(c.title, symbol: c.symbol, tint: c.tint, on: categories.contains(c)) {
                        if categories.contains(c) { categories.remove(c) } else { categories.insert(c) }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .presentationCompactAdaptation(.popover)
    }

    private func option(_ title: String, symbol: String?, tint: Color, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy(duration: 0.2)) { action() } } label: {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)) }
                Text(title).font(.app(14, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? tint : Palette.ink)
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(on ? tint.opacity(0.14) : Palette.sand, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(on ? tint : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

struct CategoryChip: View {
    let title: String
    let symbol: String
    let tint: Color
    let selected: Bool
    var fill = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                Text(title).font(.app(14, .semibold)).lineLimit(1)
            }
            .frame(maxWidth: fill ? .infinity : nil)
            .padding(.horizontal, 12).padding(.vertical, 11)
            .foregroundStyle(selected ? Palette.onPrimary : Palette.ink)
            .background(selected ? tint : Palette.surface, in: Capsule())
            .overlay(Capsule().stroke(selected ? tint : Palette.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Underlined text tabs for switching between scopes of a list (e.g. All / I'm helping / My requests).
struct ScopeTabs: View {
    let titles: [String]
    @Binding var selection: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(titles.indices, id: \.self) { i in
                Button {
                    // switch instantly: animating here makes the whole list slide in from below
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { selection = i }
                } label: {
                    Text(titles[i]).font(.app(15, selection == i ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundStyle(selection == i ? Palette.primary : Palette.muted)
                        .frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 10)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(selection == i ? Palette.primary : .clear).frame(height: 3)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        .padding(.horizontal, 16)
    }
}

/// Inline error message: soft terracotta card with an icon, instead of bare red text.
struct ErrorBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.app(14, .medium)).foregroundStyle(Palette.terracotta)
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.terracotta.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}
