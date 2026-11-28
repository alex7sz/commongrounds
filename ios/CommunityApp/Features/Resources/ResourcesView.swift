import SwiftUI

struct ResourcesView: View {
    @Environment(Store.self) private var store
    @State private var categories: Set<ResourceCategory> = []
    @State private var scope = 0   // 0 all, 1 my offers
    @State private var query = ""
    @State private var showCreate = false
    @State private var showFilter = false

    private var items: [ResourceItem] {
        store.resources.filter { store.active.contains($0.communityID) }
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
                    ScrollView {
                        VStack(spacing: 14) {
                            ScopeTabs(titles: ["All", "My offers"], selection: $scope)
                            if scope == 0 {
                                SearchFilterRow(placeholder: "Search free things", query: $query) {
                                    Button { showFilter = true } label: { FilterIcon(active: filtersActive) }.buttonStyle(.plain)
                                        .popover(isPresented: $showFilter) { FilterPopover(mineOnly: .constant(false), categories: $categories) }
                                }
                                ActiveFilters(active: filtersActive, onClear: { categories = [] }) {
                                    ForEach(ResourceCategory.allCases.filter { categories.contains($0) }) { Pill(text: $0.rawValue, symbol: $0.symbol, tint: $0.gradient.0) }
                                }
                            }
                            if items.isEmpty {
                                if scope == 1 {
                                    EmptyState(symbol: "gift", title: "No offers yet", message: "Tap \"Offer something\" to give away things or your time.")
                                } else {
                                    EmptyState(symbol: "shippingbox", title: "Nothing offered here", message: "Got something you don't need anymore? Offer it for free!")
                                }
                            }
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(items) { item in
                                    NavigationLink(value: item.id) { ResourceTile(item: item) }.buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .padding(.vertical, 14).padding(.bottom, 70)
                        .animation(nil, value: scope)
                    }
                    FAB(label: "Offer something", symbol: "gift.fill") { showCreate = true }
                }
            }
            .navigationDestination(for: String.self) { ResourceDetailView(itemID: $0) }
            .sheet(isPresented: $showCreate) { CreateResourceView() }
        }
    }
}

struct ResourceTile: View {
    @Environment(Store.self) private var store
    let item: ResourceItem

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

struct ResourceDetailView: View {
    @Environment(Store.self) private var store
    let itemID: String

    var body: some View {
        if let r = store.resource(itemID) {
            let mine = r.ownerID == store.meID
            let reservedByMe = r.reservedByID == store.meID
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ZStack {
                        if let n = r.imageName {
                            FilledImage(name: n)
                        } else {
                            LinearGradient(colors: [r.category.gradient.0, r.category.gradient.1], startPoint: .topLeading, endPoint: .bottomTrailing)
                            Image(systemName: r.category.symbol).font(.system(size: 96, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                        }
                    }
                    .frame(height: 260)

                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Pill(text: r.category.rawValue, symbol: r.category.symbol, tint: r.category.gradient.0)
                            Pill(text: "Free", symbol: "gift.fill", tint: Palette.terracotta)
                            Spacer()
                            Text(r.postedAgo).font(.app(13)).foregroundStyle(Palette.muted)
                        }
                        Text(r.title).font(.app(26, .heavy)).foregroundStyle(Palette.ink)
                        Text(r.details).font(.app(16)).foregroundStyle(Palette.ink)
                        HStack(spacing: 10) {
                            Image(systemName: "mappin.and.ellipse").foregroundStyle(Palette.primary)
                            Text("\(r.place) · \(r.distance) away").font(.app(15))
                        }
                        HStack(spacing: 12) {
                            AvatarView(user: store.user(r.ownerID), size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mine ? "You" : store.user(r.ownerID).name).font(.app(16, .semibold))
                                Text(store.community(r.communityID)?.name ?? "").font(.app(13)).foregroundStyle(Palette.muted)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).card()

                        if mine {
                            Pill(text: "This is your offer", symbol: "checkmark.circle.fill")
                        } else if reservedByMe {
                            PrimaryButton(title: "Message \(store.user(r.ownerID).firstName)", symbol: "bubble.left.fill") { store.openChat("chat-" + r.id) }
                        } else if r.reservedByID != nil {
                            Pill(text: "Already reserved by someone else", symbol: "lock.fill", tint: Palette.muted)
                        } else {
                            PrimaryButton(title: "I'd like this", symbol: "hand.raised.fill", tint: Palette.terracotta, fg: .white) { store.claim(r.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 30)
            }
            .background(Palette.cream)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct CreateResourceView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var category: ResourceCategory = .clothing
    @State private var communityID = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.sand).frame(height: 110)
                        .overlay(VStack(spacing: 4) {
                            Image(systemName: "camera.fill").font(.system(size: 24))
                            Text("Add photo").font(.app(13, .semibold))
                        }.foregroundStyle(Palette.muted))
                    label("What are you offering?")
                    TextField("e.g. Desk lamp", text: $title).fieldStyle()
                    label("Category")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(ResourceCategory.allCases) { c in FilterChip(title: c.rawValue, symbol: c.symbol, selected: category == c) { category = c } } }
                    }
                    label("Community")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(store.joinedCommunities) { c in FilterChip(title: c.name, symbol: c.symbol, selected: communityID == c.id) { communityID = c.id } } }
                    }
                    label("Details")
                    TextField("Condition, pickup times, …", text: $details, axis: .vertical).lineLimit(3...6).fieldStyle()
                    PrimaryButton(title: "Offer it", symbol: "gift.fill", tint: Palette.terracotta, fg: .white) {
                        store.createResource(title: title.isEmpty ? "Something useful" : title, details: details, category: category, communityID: communityID)
                        dismiss()
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Offer something").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { if communityID.isEmpty { communityID = store.active.first ?? store.joined.first ?? "" } }
        }
        .presentationDetents([.large])
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.app(13, .bold)).foregroundStyle(Palette.muted)
    }
}
