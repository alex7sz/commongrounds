import SwiftUI

struct OfferedView: View {
    @Environment(Store.self) private var store
    @State private var categories: Set<OfferCategory> = []
    @State private var scope = 0   // 0 all, 1 my offers
    @State private var query = ""
    @State private var showCreate = false
    @State private var scrolling = false
    @State private var showFilter = false

    private var items: [OfferItem] {
        store.offers.filter { store.active.contains($0.communityID) }
            .filter { scope != 1 || $0.ownerID == store.meID }
            // search and category filter only apply to the "All" list
            .filter { scope != 0 || categories.isEmpty || categories.contains($0.category) }
            .filter { scope != 0 || query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.details.localizedCaseInsensitiveContains(query) }
    }

    private var filtersActive: Bool { !categories.isEmpty }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        ScopeHeader(titles: ["All", "My offers"], selection: $scope,
                                    searchPlaceholder: "Search free things", query: $query,
                                    filtersActive: filtersActive, onClear: { categories = [] }) {
                            Button { showFilter = true } label: { FilterIcon(active: filtersActive) }.buttonStyle(.plain)
                                .popover(isPresented: $showFilter) { FilterPopover(mineOnly: .constant(false), categories: $categories) }
                        } pills: {
                            ForEach(OfferCategory.allCases.filter { categories.contains($0) }) { Pill(text: $0.rawValue, symbol: $0.symbol, tint: $0.gradient.0) }
                        }
                        ScrollView {
                            VStack(spacing: 14) {
                                if items.isEmpty {
                                    if scope == 1 {
                                        EmptyState(symbol: "gift", title: "No offers yet", message: "Tap + to give away things or your time.")
                                    } else {
                                        EmptyState(symbol: "shippingbox", title: "Nothing offered here", message: "Got something you don't need anymore? Offer it for free!")
                                    }
                                }
                                LazyVGrid(columns: columns, spacing: 14) {
                                    ForEach(items) { item in
                                        NavigationLink(value: item.id) { OfferTile(item: item) }.buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                            .padding(.top, 2).padding(.bottom, 80)
                            .trackScrollOffset()
                            .animation(nil, value: scope)
                        }
                    }
                    FAB(label: "New offer", hidden: scrolling) { showCreate = true }
                }
                .onScrollActivity($scrolling)
            }
            .navigationDestination(for: String.self) { OfferDetailView(itemID: $0) }
            .navigationDestination(isPresented: $showCreate) { CreateOfferView() }
        }
    }
}

struct OfferTile: View {
    @Environment(Store.self) private var store
    let item: OfferItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if let n = item.imageName {
                    FilledImage(name: n)
                } else {
                    LinearGradient(colors: [item.category.gradient.0, item.category.gradient.1], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: item.category.symbol).font(.system(size: 46, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if item.reservedByID != nil {
                    Text("Reserved").font(.app(11, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(Palette.ink.opacity(0.7), in: Capsule()).padding(8)
                }
            }
            .frame(height: 120)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.app(15, .bold)).foregroundStyle(Palette.ink)
                    .lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                HStack(spacing: 4) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 10))
                    Text(item.distance).font(.app(12))
                    Text("·")
                    Text(store.user(item.ownerID).firstName).font(.app(12))
                }
                .foregroundStyle(Palette.muted)
            }
            .padding(10)
        }
        .card()
    }
}

struct OfferDetailView: View {
    @Environment(Store.self) private var store
    let itemID: String

    var body: some View {
        if let r = store.offer(itemID) {
            let mine = r.ownerID == store.meID
            let reservedByMe = r.reservedByID == store.meID
            DetailScaffold {
                if let n = r.imageName {
                    FilledImage(name: n)
                } else {
                    SymbolBanner(symbol: r.category.symbol, colors: r.category.gradient)
                }
            } content: {
                HStack(spacing: 8) {
                    Pill(text: r.category.rawValue, symbol: r.category.symbol, tint: r.category.gradient.0)
                    Pill(text: "Free", symbol: "gift.fill")
                }
                Text(r.title).font(.screenTitle).foregroundStyle(Palette.ink)

                VStack(alignment: .leading, spacing: 10) {
                    InfoRow(symbol: "mappin.and.ellipse", text: "\(r.place) · \(r.distance) away")
                    InfoRow(symbol: "clock", text: "Posted \(r.postedAgo.lowercased())")
                    InfoRow(symbol: store.community(r.communityID)?.symbol ?? "leaf.fill", text: store.community(r.communityID)?.name ?? "")
                    PersonRow(user: store.user(r.ownerID), label: "Offered by")
                }

                Text(r.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)

                if mine {
                    Pill(text: "This is your offer", symbol: "checkmark.circle.fill")
                } else if reservedByMe {
                    PrimaryButton(title: "Message \(store.user(r.ownerID).firstName)", symbol: "bubble.left.fill") { store.openChat("chat-" + r.id) }
                } else if r.reservedByID != nil {
                    Pill(text: "Already reserved by someone else", symbol: "lock.fill", tint: Palette.muted)
                } else {
                    PrimaryButton(title: "I'd like this", symbol: "hand.raised.fill") { store.claim(r.id) }
                }
            }
        }
    }
}

/// Pushed screen with the same layout as "New request" and "New event".
struct CreateOfferView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var category: OfferCategory = .clothing
    @State private var communityID = ""
    @FocusState private var titleFocused: Bool

    private var canPost: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CreateHero(symbol: category.symbol, colors: category.gradient)
                VStack(alignment: .leading, spacing: 22) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(OfferCategory.allCases) { c in FilterChip(title: c.rawValue, symbol: c.symbol, selected: category == c) { category = c } }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)

                    TextField("What are you offering?", text: $title, axis: .vertical)
                        .font(.screenTitle).foregroundStyle(Palette.ink).focused($titleFocused).lineLimit(1...3)

                    FieldLabel(title: "Post in") { CommunityPicker(selection: $communityID) }

                    DescriptionBox(placeholder: "Condition, pickup times, …", text: $details)
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.cream)
        .navigationTitle("New offer").navigationBarTitleDisplayMode(.inline)
        .createBottomBar("Post offer", symbol: "gift.fill", enabled: canPost) {
            store.createOffer(title: title.trimmingCharacters(in: .whitespaces), details: details, category: category, communityID: communityID)
            dismiss()
        }
        .onAppear { titleFocused = true }
    }
}
