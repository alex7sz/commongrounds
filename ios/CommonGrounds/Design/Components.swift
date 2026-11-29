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
            } else if let url = user.photoURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Palette.line }
                }
                .frame(width: size, height: size).clipShape(Circle())
            } else if let image = user.avatarImage {
                Color.clear.overlay(Image(uiImage: image).resizable().scaledToFill()).clipShape(Circle())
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

/// A photo from a URL that fills its frame; shows `placeholder` while loading or if it fails.
struct RemoteImage<Placeholder: View>: View {
    let url: URL
    var fit = false
    @ViewBuilder var placeholder: () -> Placeholder
    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
            if let image = phase.image {
                if fit { image.resizable().scaledToFit() }
                else { Color.clear.overlay(image.resizable().scaledToFill()).clipped() }
            } else {
                placeholder()
            }
        }
    }
}

struct PhotoTileView: View {
    let tile: PhotoTile
    var body: some View {
        if let url = tile.url {
            RemoteImage(url: url) { placeholder }
        } else if let image = tile.uiImage {
            Color.clear.overlay(Image(uiImage: image).resizable().scaledToFill()).clipped()
        } else if let name = tile.imageName {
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

/// The one chip style of the app: white with a border, green and filled when selected.
struct FilterChip: View {
    let title: String
    var symbol: String? = nil
    let selected: Bool
    var fill = false          // stretch to the width of its grid cell
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)) }
                Text(title).font(.app(14, .semibold)).lineLimit(1)
            }
            .frame(maxWidth: fill ? .infinity : nil)
            .padding(.horizontal, 13).padding(.vertical, 9)
            .foregroundStyle(selected ? Palette.onPrimary : Palette.ink)
            .background(selected ? Palette.primary : Palette.surface, in: Capsule())
            .overlay(Capsule().stroke(selected ? Palette.primary : Palette.line, lineWidth: 1))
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
            .background(filled ? tint : tint.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// The round green "+" itself.
struct FABLabel: View {
    var symbol = "plus"
    var body: some View {
        Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(Palette.onPrimary)
            .frame(width: 58, height: 58).background(Palette.primary, in: Circle())
            .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
    }
}

private struct FABPlacement: ViewModifier {
    let hidden: Bool
    func body(content: Content) -> some View {
        content
            .padding(.trailing, 18).padding(.bottom, 14)
            .scaleEffect(hidden ? 0.4 : 1).opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .animation(.snappy(duration: 0.22), value: hidden)
    }
}

/// The add button on every list screen: a round green "+" in the bottom right corner.
/// It slides away while the list scrolls (so it never covers a card button) and comes back when the list stops.
struct FAB: View {
    let label: String          // read by VoiceOver
    var symbol = "plus"
    var hidden = false
    let action: () -> Void
    var body: some View {
        Button(action: action) { FABLabel(symbol: symbol) }
            .buttonStyle(.plain).accessibilityLabel(label)
            .modifier(FABPlacement(hidden: hidden))
    }
}

/// Same button, but it opens a menu (the news feed lists the events you can post about).
struct FABMenu<Content: View>: View {
    let label: String
    var hidden = false
    @ViewBuilder var content: Content
    var body: some View {
        Menu { content } label: { FABLabel() }
            .accessibilityLabel(label)
            .modifier(FABPlacement(hidden: hidden))
    }
}

// MARK: Scroll activity (hides the add button while a list moves)

private struct ScrollOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct ScrollActivity: ViewModifier {
    @Binding var isScrolling: Bool
    @State private var last: CGFloat?
    @State private var settle: Task<Void, Never>?
    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: "scrollActivity")
            .onPreferenceChange(ScrollOffsetKey.self) { y in
                defer { last = y }
                guard let last, abs(y - last) > 0.5 else { return }
                isScrolling = true
                settle?.cancel()
                settle = Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    if !Task.isCancelled { isScrolling = false }
                }
            }
    }
}

extension View {
    /// Put on the scrolled content: reports its position.
    func trackScrollOffset() -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: ScrollOffsetKey.self, value: g.frame(in: .named("scrollActivity")).minY)
        })
    }
    /// Put on a container of the scroll view: sets `isScrolling` while the content moves.
    func onScrollActivity(_ isScrolling: Binding<Bool>) -> some View {
        modifier(ScrollActivity(isScrolling: isScrolling))
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title).font(.sectionTitle).foregroundStyle(Palette.ink).lineLimit(2)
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
            Text(title).font(.sectionTitle).foregroundStyle(Palette.ink)
            Text(message).font(.app(14)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
        }
        .padding(40).frame(maxWidth: .infinity)
    }
}

extension View {
    /// Default radius 24 matches the big cards (events, offers). Small cards use 16, like buttons.
    func card(padding: CGFloat = 0, radius: CGFloat = Radius.card) -> some View {
        self.padding(padding)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Palette.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
    }
    func fieldStyle() -> some View {
        self.padding(14)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.field, style: .continuous).stroke(Palette.line))
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.primary)
            Text(text).font(.app(14, .semibold)).foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Palette.surface, in: Capsule())
        .overlay(Capsule().stroke(Palette.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}

extension View {
    /// A small label on top of a photo, in the app's colours (light in light mode, dark in dark mode).
    func photoBadge() -> some View {
        self.foregroundStyle(Palette.ink)
            .background(Palette.surface.opacity(0.94), in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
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
                Image(systemName: community?.symbol ?? "person.3.fill")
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
        .background(Palette.sand, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }
}

/// Square slider button next to the search field. Turns green while a filter is active.
struct FilterIcon: View {
    let active: Bool
    var body: some View {
        Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .semibold))
            .foregroundStyle(active ? Palette.onPrimary : Palette.ink)
            .frame(width: 46, height: 44)
            .background(active ? Palette.primary : Palette.sand, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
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
extension WantedCategory: FilterCategory { var title: String { rawValue } }
extension OfferCategory: FilterCategory { var title: String { rawValue }; var tint: Color { gradient.0 } }

/// Small floating filter card that opens anchored to the filter button. Changes apply live; tap outside to close.
struct FilterPopover<C: FilterCategory>: View where C.AllCases: RandomAccessCollection {
    var modeTitles: (all: String, mine: String)? = nil
    @Binding var mineOnly: Bool
    @Binding var categories: Set<C>
    /// Extra controls above the categories (events: sort and time), with their own "active" flag and reset.
    var extra: AnyView? = nil
    var extraActive = false
    var onClearExtra: (() -> Void)? = nil
    var categoryTitle = "Category"

    private var hasFilters: Bool { mineOnly || !categories.isEmpty || extraActive }
    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let extra { extra }
            if let modeTitles {
                HStack(spacing: 8) {
                    option(modeTitles.all, symbol: nil, tint: Palette.primary, on: !mineOnly) { mineOnly = false }
                    option(modeTitles.mine, symbol: nil, tint: Palette.primary, on: mineOnly) { mineOnly = true }
                }
            }
            HStack {
                Text(categoryTitle).font(.fieldLabel).foregroundStyle(Palette.muted)
                Spacer()
                Button("Clear") { withAnimation(.snappy) { mineOnly = false; categories = []; onClearExtra?() } }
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
            .background(on ? tint.opacity(0.14) : Palette.sand, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.field, style: .continuous).stroke(on ? tint : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

/// Kept for the call sites that pass a category tint. It is the same chip as everywhere else (the tint is ignored).
struct CategoryChip: View {
    let title: String
    let symbol: String
    var tint: Color = Palette.primary
    let selected: Bool
    var fill = false
    let action: () -> Void
    var body: some View {
        FilterChip(title: title, symbol: symbol, selected: selected, fill: fill, action: action)
    }
}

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

// MARK: - Shared building blocks for "create" screens (event, offer, request)

/// Coloured banner at the top of a create screen. It follows the chosen type or category, like the detail pages.
struct CreateHero: View {
    let symbol: String
    let colors: (Color, Color)
    var body: some View {
        ZStack {
            LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: symbol).font(.system(size: 64, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                .id(symbol).transition(.scale(scale: 0.8).combined(with: .opacity))
        }
        .frame(height: 140)
        .animation(.snappy(duration: 0.25), value: symbol)
    }
}

/// One line of a create screen: green icon on the left, the field on the right, a thin divider below.
struct CreateRow<C: View>: View {
    let symbol: String
    @ViewBuilder var content: C
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 26)
            content.font(.app(15))
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }
}

/// Caption above a block of a create screen ("Post in", "Progress emojis" ...).
struct FieldLabel<C: View>: View {
    let title: String
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.fieldLabel).foregroundStyle(Palette.muted)
            content
        }
    }
}

/// Horizontal community picker used by every create screen.
struct CommunityPicker: View {
    @Environment(Store.self) private var store
    @Binding var selection: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.joinedCommunities) { c in
                    FilterChip(title: c.name, symbol: c.symbol, selected: selection == c.id) { selection = c.id }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
        .onAppear { if selection.isEmpty { selection = store.active.first ?? store.joined.first ?? "" } }
    }
}

/// Free-text box for the long description on a create screen.
struct DescriptionBox: View {
    let placeholder: String
    @Binding var text: String
    var body: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .font(.app(16)).lineLimit(4...10)
            .padding(14).background(Palette.sand, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }
}

extension View {
    /// The pinned green action button at the bottom of a create screen.
    func createBottomBar(_ title: String, symbol: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: title, symbol: symbol, tint: enabled ? Palette.primary : Palette.muted.opacity(0.5), action: action)
                .disabled(!enabled)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Palette.cream)
                .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
        }
    }
}

/// X button for the top left of every sheet (replaces the mix of "Cancel", "Done" and ad-hoc X buttons).
struct CloseToolbarButton: ToolbarContent {
    let action: () -> Void
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: action) { Image(systemName: "xmark").fontWeight(.semibold) }.accessibilityLabel("Close")
        }
    }
}

// MARK: - Detail pages (event, offer, request share one skeleton)

/// One line of facts on a detail page: green icon and text.
struct InfoRow: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 26)
            Text(text).font(.app(15)).foregroundStyle(Palette.ink)
        }
    }
}

/// Person line on a detail page: small avatar, "Organized by …" and an optional Message button.
struct PersonRow: View {
    let user: User
    let label: String
    var onMessage: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                AvatarView(user: user, size: 26)
                Text("\(label) \(user.name)").font(.app(15)).foregroundStyle(Palette.ink)
            }
            .opensProfile(user.id)
            if let onMessage {
                Spacer()
                Button(action: onMessage) {
                    Label("Message", systemImage: "bubble.left.fill").font(.app(13, .semibold))
                }
                .buttonStyle(.bordered).tint(Palette.primary)
            }
        }
    }
}

/// Banner of 220 pt on top, then the content with 16 pt side padding and 18 pt between blocks.
/// Order of the content, everywhere: pills, title, facts, description, extra sections, actions.
struct DetailScaffold<Hero: View, Content: View>: View {
    @ViewBuilder var hero: Hero
    @ViewBuilder var content: Content
    var body: some View {
        // The banner runs up under the status bar and the back button floats on it (like the news pages).
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    hero.frame(height: 220 + geo.safeAreaInsets.top).clipped()
                        .overlay(alignment: .top) {
                            LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: geo.safeAreaInsets.top + 60)
                        }
                    VStack(alignment: .leading, spacing: 18) { content }.padding(.horizontal, 16)
                }
                .padding(.bottom, 30)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Palette.cream)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

/// Gradient banner with a big symbol, for things without a photo.
struct SymbolBanner: View {
    let symbol: String
    let colors: (Color, Color)
    var body: some View {
        ZStack {
            LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: symbol).font(.system(size: 84, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
        }
    }
}

/// Profile picture of a charity or organization. Uses the image "org-<name>" from the asset catalog when there is one
/// (for example org-tafel-freimann), otherwise the initials on the app's green.
struct OrgLogo: View {
    let name: String
    var size: CGFloat = 44
    private var slug: String {
        name.lowercased().replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue").replacingOccurrences(of: "ß", with: "ss")
            .folding(options: .diacriticInsensitive, locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
    }
    private var initials: String {
        name.split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
    }
    var body: some View {
        Group {
            if UIImage(named: "org-" + slug) != nil {
                Color.clear.overlay(Image("org-" + slug).resizable().scaledToFill()).clipShape(Circle())
            } else {
                Text(initials).font(.app(size * 0.36, .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.primary.gradient, in: Circle())
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(Palette.line, lineWidth: 1))
        .accessibilityLabel(name)
    }
}

/// The bar on top of every list tab: the same tabs row, search field and filter button in the same place and
/// with the same spacing. Only the titles, the placeholder and the filter content differ per tab.
/// Search and filters belong to the first tab ("All"); the other tabs just show their own list.
struct ScopeHeader<Filter: View, Pills: View>: View {
    let titles: [String]
    @Binding var selection: Int
    let searchPlaceholder: String
    @Binding var query: String
    let filtersActive: Bool
    let onClear: () -> Void
    @ViewBuilder var filterButton: Filter
    @ViewBuilder var pills: Pills

    var body: some View {
        VStack(spacing: 10) {
            ScopeTabs(titles: titles, selection: $selection)
            if selection == 0 {
                SearchFilterRow(placeholder: searchPlaceholder, query: $query) { filterButton }
                ActiveFilters(active: filtersActive, onClear: onClear) { pills }
            }
        }
        .padding(.top, 6).padding(.bottom, 12)
        .animation(nil, value: selection)
    }
}

/// Detail page without a banner. A slim top row holds the back arrow, badges right next to it and an optional
/// action on the right; the content starts right below.
struct TextDetailScaffold<Badges: View, Trailing: View, Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var badges: Badges
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.ink)
                        .frame(width: 40, height: 40).background(Palette.surface, in: Circle())
                        .overlay(Circle().stroke(Palette.line, lineWidth: 1))
                        .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                }
                .buttonStyle(.plain).accessibilityLabel("Back")
                badges
                Spacer(minLength: 8)
                trailing
            }
            .padding(.horizontal, 16).padding(.vertical, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 30)
            }
        }
        .background(Palette.cream)
        .toolbar(.hidden, for: .navigationBar)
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

/// The category label of a request or an offer: the same pill and colour on both kinds of cards.
struct CategoryPill: View {
    let name: String
    let symbol: String
    let tint: Color
    var body: some View { Pill(text: name, symbol: symbol, tint: tint) }
}

extension WantedCategory {
    var pill: CategoryPill { CategoryPill(name: rawValue, symbol: symbol, tint: tint) }
}

extension OfferCategory {
    /// Same colour as the matching request category, so a "Food" request and a "Food" offer look alike.
    var pill: CategoryPill {
        CategoryPill(name: rawValue, symbol: symbol, tint: WantedCategory(rawValue: rawValue)?.tint ?? gradient.0)
    }
}
