import SwiftUI

/// One tab for everything people ask for and give away: requests (Wanted) and offers in a single list.
///  - All:         open requests and offers of other people
///  - I'm helping: requests I offered to help with, and my own offers
///  - I'm seeking: my own requests, and offers I asked for
struct ExchangeView: View {
    @Environment(Store.self) private var store
    @State private var categories: Set<WantedCategory> = []
    @State private var kind: Kind = .all
    @State private var scope = 0
    @State private var query = ""
    @State private var showFilter = false
    @State private var scrolling = false
    @State private var createRequest = false
    @State private var createOffer = false
    #if DEBUG
    @State private var debugWanted: String?
    @State private var debugOffer: String?
    #endif

    /// What the "All" list shows.
    private enum Kind: String, CaseIterable, Identifiable {
        case all = "All", requests = "Requests", offers = "Offers"
        var id: String { rawValue }
        var symbol: String { switch self { case .all: return "square.grid.2x2.fill"; case .requests: return "hand.raised.fill"; case .offers: return "gift.fill" } }
    }

    private enum Entry: Identifiable {
        case wanted(WantedRequest)
        case offer(OfferItem)
        var id: String {
            switch self { case .wanted(let w): return "w-" + w.id; case .offer(let o): return "o-" + o.id }
        }
    }

    private var entries: [Entry] {
        let me = store.meID
        let wanted = store.wanted.filter { store.active.contains($0.communityID) }.filter { w in
            switch scope {
            case 1: return w.helperIDs.contains(me) || w.pendingHelperIDs.contains(me)
            case 2: return w.requesterID == me
            default: return w.requesterID != me && !w.isFulfilled
            }
        }
        let offers = store.offers.filter { store.active.contains($0.communityID) }.filter { o in
            switch scope {
            case 1: return o.ownerID == me
            case 2: return o.interestedIDs.contains(me) || o.givenToID == me
            default: return o.ownerID != me && !o.isGiven
            }
        }
        // search and category filter only apply to "All"
        let showWanted = scope != 0 || kind != .offers
        let showOffers = scope != 0 || kind != .requests
        let w2 = !showWanted ? [] : wanted.filter { w in
            scope != 0 || ((categories.isEmpty || categories.contains(w.category))
                && (query.isEmpty || w.title.localizedCaseInsensitiveContains(query) || (w.organization ?? "").localizedCaseInsensitiveContains(query)))
        }
        let o2 = !showOffers ? [] : offers.filter { o in
            scope != 0 || ((categories.isEmpty || categories.contains { $0.rawValue == o.category.rawValue })
                && (query.isEmpty || o.title.localizedCaseInsensitiveContains(query) || o.details.localizedCaseInsensitiveContains(query)))
        }
        // what matches my interests first (stable: the rest keeps its order), then interleave requests and offers
        let mine = scope == 0 ? store.myInterests : []
        let w3 = mine.isEmpty ? w2 : w2.enumerated().sorted { l, r in
            let (a, b) = (store.matches(wanted: l.element).count, store.matches(wanted: r.element).count)
            return a != b ? a > b : l.offset < r.offset }.map(\.element)
        let o3 = mine.isEmpty ? o2 : o2.enumerated().sorted { l, r in
            let (a, b) = (store.matches(offer: l.element).count, store.matches(offer: r.element).count)
            return a != b ? a > b : l.offset < r.offset }.map(\.element)
        // interleave requests and offers so neither kind buries the other
        var out: [Entry] = []
        var a = w3.makeIterator(), b = o3.makeIterator()
        while true {
            let x = a.next(), y = b.next()
            if x == nil && y == nil { break }
            if let x { out.append(.wanted(x)) }
            if let y { out.append(.offer(y)) }
        }
        return out
    }

    private var filtersActive: Bool { !categories.isEmpty || kind != .all }

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        ScopeHeader(titles: ["All", "I'm helping", "I'm seeking"], selection: $scope,
                                    searchPlaceholder: "Search requests and offers", query: $query,
                                    filtersActive: filtersActive, onClear: { categories = []; kind = .all }) {
                            Button { showFilter = true } label: { FilterIcon(active: filtersActive) }.buttonStyle(.plain)
                                .popover(isPresented: $showFilter) {
                                    FilterPopover(mineOnly: .constant(false), categories: $categories,
                                                  extra: AnyView(kindFilter), extraActive: kind != .all, onClearExtra: { kind = .all })
                                }
                        } pills: {
                            if kind != .all { Pill(text: kind.rawValue, symbol: kind.symbol) }
                            ForEach(WantedCategory.allCases.filter { categories.contains($0) }) { Pill(text: $0.rawValue, symbol: $0.symbol, tint: $0.tint) }
                        }
                        ScrollView {
                            LazyVStack(spacing: 14) {
                                if entries.isEmpty { emptyState }
                                ForEach(entries) { entry in
                                    switch entry {
                                    case .wanted(let w):
                                        WantedCard(wantedID: w.id, forYou: scope == 0 ? store.matches(wanted: w).first : nil)
                                    case .offer(let o):
                                        OfferTile(item: o, forYou: scope == 0 ? store.matches(offer: o).first : nil).padding(.horizontal, 16)
                                    }
                                }
                            }
                            .padding(.top, 2).padding(.bottom, 80)
                            .trackScrollOffset()
                            .animation(nil, value: scope)
                        }
                    }
                    FABMenu(label: "Create", hidden: scrolling) {
                        Button("Ask for something", systemImage: "hand.raised.fill") { createRequest = true }
                        Button("Offer something", systemImage: "gift.fill") { createOffer = true }
                    }
                }
                .onScrollActivity($scrolling)
            }
            .navigationDestination(for: WantedRef.self) { WantedDetailView(wantedID: $0.id) }
            .navigationDestination(for: OfferRef.self) { OfferDetailView(itemID: $0.id) }
            .navigationDestination(isPresented: $createRequest) { CreateWantedView() }
            .navigationDestination(isPresented: $createOffer) { CreateOfferView() }
            .onAppear { applyRequestedScope() }
            .onChange(of: store.exchangeScope) { applyRequestedScope() }
            #if DEBUG
            // `-openWanted <id>` / `-openOffer <id>` push that item (simulator checks)
            .navigationDestination(item: $debugWanted) { WantedDetailView(wantedID: $0) }
            .navigationDestination(item: $debugOffer) { OfferDetailView(itemID: $0) }
            .task {
                let d = UserDefaults.standard
                if let id = d.string(forKey: "openWanted") { debugWanted = id }
                if let id = d.string(forKey: "openOffer") { debugOffer = id }
                if d.object(forKey: "exchangeScope") != nil { scope = d.integer(forKey: "exchangeScope") }
                if d.bool(forKey: "openExchangeFilter") { try? await Task.sleep(for: .seconds(1)); showFilter = true }
            }
            #endif
        }
    }

    /// "Show: everything / requests / offers" at the top of the filter pop-over.
    private var kindFilter: some View {
        FieldLabel(title: "Show") {
            FlowLayout(spacing: 8) {
                ForEach(Kind.allCases) { k in
                    FilterChip(title: k.rawValue, selected: kind == k) { kind = k }
                }
            }
        }
    }

    /// The profile can ask for a certain tab ("I'm seeking", "My offers").
    private func applyRequestedScope() {
        if let s = store.exchangeScope { scope = s; store.exchangeScope = nil }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch scope {
        case 1: EmptyState(symbol: "hand.raised", title: "Nothing here yet", message: "Tap \"I can help\" on a request, or tap + to offer something yourself.")
        case 2: EmptyState(symbol: "hand.raised", title: "Nothing sought yet", message: "Tap + to ask for something, or \"I'd like this\" on an offer.")
        default: EmptyState(symbol: "hand.raised", title: "Nothing here yet", message: "Ask for something your charity or neighbors need, or offer something for free.")
        }
    }
}
