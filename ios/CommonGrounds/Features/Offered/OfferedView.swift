import SwiftUI
import PhotosUI

struct OfferedView: View {
    @Environment(Store.self) private var store
    @State private var categories: Set<OfferCategory> = []
    @State private var scope = 0   // 0 all, 1 I asked, 2 my offers
    @State private var query = ""
    @State private var showCreate = false
    @State private var scrolling = false
    @State private var showFilter = false
    #if DEBUG
    @State private var debugOffer: String?
    #endif

    private var items: [OfferItem] {
        store.offers.filter { store.active.contains($0.communityID) }
            .filter {
                switch scope {
                case 1: return $0.interestedIDs.contains(store.meID) || $0.givenToID == store.meID
                case 2: return $0.ownerID == store.meID
                // "All" shows open offers of others; yours are under "My offers", given ones under "My offers" too
                default: return $0.ownerID != store.meID && !$0.isGiven
                }
            }
            // search and category filter only apply to the "All" list
            .filter { scope != 0 || categories.isEmpty || categories.contains($0.category) }
            .filter { scope != 0 || query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.details.localizedCaseInsensitiveContains(query) }
    }

    private var filtersActive: Bool { !categories.isEmpty }

    // one card per row, like Events and Wanted
    private let columns = [GridItem(.flexible())]

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        ScopeHeader(titles: ["All", "I asked", "My offers"], selection: $scope,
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
                                        EmptyState(symbol: "bubble.left", title: "Nothing asked for yet", message: "Tap \"I'd like this\" on an offer to get in touch.")
                                    } else if scope == 2 {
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
            #if DEBUG
            // `-openOffer r7` pushes that offer (simulator checks)
            .navigationDestination(item: $debugOffer) { OfferDetailView(itemID: $0) }
            .task { if let id = UserDefaults.standard.string(forKey: "openOffer") { debugOffer = id } }
            #endif
            .navigationDestination(for: WantedRef.self) { WantedDetailView(wantedID: $0.id) }
            .navigationDestination(isPresented: $showCreate) { CreateOfferView() }
        }
    }
}

struct OfferTile: View {
    @Environment(Store.self) private var store
    let item: OfferItem

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                OfferPicture(item: item, symbolSize: 60)
                if item.isGiven {
                    Color.black.opacity(0.35)
                    badge("Given away", symbol: "checkmark.seal.fill")
                } else if item.reservedByID != nil {
                    badge("Reserved", symbol: "lock.fill")
                }
            }
            .frame(height: 180).clipped()
            VStack(alignment: .leading, spacing: 10) {
                Text(item.title).font(.cardTitle).foregroundStyle(Palette.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    AvatarView(user: store.user(item.ownerID), size: 24)
                    Text(item.ownerID == store.meID ? "You" : store.user(item.ownerID).name).font(.app(13, .semibold)).foregroundStyle(Palette.ink)
                    Spacer(minLength: 0)
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 11))
                    Text(item.distance).font(.app(13))
                }
                .foregroundStyle(Palette.muted)
            }
            .padding(14)
        }
        .card()
    }

    private func badge(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.app(11, .bold)).foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Palette.ink.opacity(0.72), in: Capsule()).padding(8)
    }
}

/// The picture of an offer: its first uploaded photo, the photo its owner added (mock), the bundled photo,
/// or the category gradient with a symbol.
struct OfferPicture: View {
    let item: OfferItem
    var symbolSize: CGFloat = 84
    var body: some View {
        if let tile = item.photos.first {
            PhotoTileView(tile: tile)
        } else if let photo = item.userPhoto {
            Color.clear.overlay(Image(uiImage: photo).resizable().scaledToFill()).clipped()
        } else if let n = item.imageName {
            FilledImage(name: n)
        } else {
            ZStack {
                LinearGradient(colors: [item.category.gradient.0, item.category.gradient.1], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: item.category.symbol).font(.system(size: symbolSize, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}

/// Detail header of an offer: swipeable when the owner added several photos.
struct OfferGallery: View {
    let item: OfferItem
    @State private var page = 0
    var body: some View {
        if item.photos.count > 1 {
            ZStack(alignment: .bottomTrailing) {
                TabView(selection: $page) {
                    ForEach(Array(item.photos.enumerated()), id: \.element.id) { i, tile in
                        PhotoTileView(tile: tile).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                Text("\(page + 1) / \(item.photos.count)").font(.app(12, .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.black.opacity(0.45), in: Capsule()).padding(12)
            }
        } else {
            OfferPicture(item: item)
        }
    }
}

struct OfferDetailView: View {
    @Environment(Store.self) private var store
    let itemID: String
    @State private var showEdit = false

    /// Open requests of the same kind (a charity looking for exactly this).
    private func neededNearby(_ r: OfferItem) -> [WantedRequest] {
        store.wanted.filter { !$0.isFulfilled && $0.requesterID != store.meID && $0.category.rawValue == r.category.rawValue }
            .prefix(3).map { $0 }
    }

    var body: some View {
        if let r = store.offer(itemID) {
            let mine = r.ownerID == store.meID
            let asked = r.interestedIDs.contains(store.meID)
            DetailScaffold {
                OfferGallery(item: r)
            } content: {
                HStack(spacing: 8) {
                    Pill(text: r.category.rawValue, symbol: r.category.symbol, tint: r.category.gradient.0)
                    Pill(text: "Free", symbol: "gift.fill")
                    if r.isGiven { Pill(text: "Given away", symbol: "checkmark.seal.fill", tint: Palette.primary) }
                    else if r.reservedByID != nil { Pill(text: "Reserved", symbol: "lock.fill", tint: Palette.muted) }
                }
                Text(r.title).font(.screenTitle).foregroundStyle(Palette.ink)

                VStack(alignment: .leading, spacing: 10) {
                    InfoRow(symbol: "mappin.and.ellipse", text: "\(r.place) · \(r.distance) away")
                    if !r.pickup.isEmpty { InfoRow(symbol: "clock", text: r.pickup) }
                    InfoRow(symbol: store.community(r.communityID)?.symbol ?? "leaf.fill", text: store.community(r.communityID)?.name ?? "")
                    PersonRow(user: store.user(r.ownerID), label: "Offered by")
                }

                Text(r.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)

                if mine && !r.isGiven {
                    PrimaryButton(title: "Edit offer", symbol: "pencil", filled: false) { showEdit = true }
                }

                actions(r, mine: mine, asked: asked)

                let needs = neededNearby(r)
                if !needs.isEmpty && !r.isGiven {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Needed nearby").font(.sectionTitle).foregroundStyle(Palette.ink)
                        Text(mine ? "Charities and neighbors looking for exactly this." : "Someone else could use this too.")
                            .font(.app(13)).foregroundStyle(Palette.muted)
                        VStack(spacing: 0) {
                            ForEach(Array(needs.enumerated()), id: \.element.id) { i, w in
                                if i > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 62) }
                                NavigationLink(value: WantedRef(id: w.id)) { neededRow(w) }.buttonStyle(.plain)
                            }
                        }
                        .card()
                    }
                }
            }
            .toolbar {
                if mine && !r.isGiven { ToolbarItem(placement: .primaryAction) { Button("Edit") { showEdit = true } } }
            }
            .navigationDestination(isPresented: $showEdit) { CreateOfferView(editingID: r.id) }
            #if DEBUG
            .task { if UserDefaults.standard.bool(forKey: "openOfferEdit") { showEdit = true } }
            #endif
        }
    }

    @ViewBuilder
    private func actions(_ r: OfferItem, mine: Bool, asked: Bool) -> some View {
        if mine {
            if r.isGiven {
                Pill(text: "Given away to \(store.user(r.givenToID ?? "").firstName)", symbol: "checkmark.seal.fill", tint: Palette.primary)
            } else if r.interestedIDs.isEmpty {
                Pill(text: "This is your offer", symbol: "checkmark.circle.fill")
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Interested").font(.sectionTitle).foregroundStyle(Palette.ink)
                    ForEach(r.interestedIDs, id: \.self) { id in
                        HStack(spacing: 12) {
                            AvatarView(user: store.user(id), size: 40)
                            Text(store.user(id).name).font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                            Spacer()
                            Button { store.presentChat("chat-\(r.id)-\(id)") } label: {
                                Label("Chat", systemImage: "bubble.left.fill").font(.app(14, .semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .foregroundStyle(Palette.ink).background(Palette.sand, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Confirm with \"Handed over\" in the chat once it is picked up.").font(.app(12)).foregroundStyle(Palette.muted)
                }
            }
        } else if r.isGiven && r.givenToID != store.meID {
            Pill(text: "This was given away. Thank you!", symbol: "checkmark.seal.fill", tint: Palette.primary)
        } else if r.givenToID == store.meID {
            Pill(text: "Handed over to you", symbol: "checkmark.seal.fill", tint: Palette.primary)
        } else if r.reservedByID != nil && !asked {
            Pill(text: "Reserved for someone else", symbol: "lock.fill", tint: Palette.muted)
        } else {
            PrimaryButton(title: asked ? "Open chat" : "I'd like this", symbol: asked ? "bubble.left.fill" : "hand.raised.fill", filled: !asked) {
                if asked { store.presentChat("chat-\(r.id)-\(store.meID)") } else { store.claim(r.id) }
            }
        }
    }

    private func neededRow(_ w: WantedRequest) -> some View {
        HStack(spacing: 12) {
            if let org = w.organization { OrgLogo(name: org, size: 38) } else { AvatarView(user: store.user(w.requesterID), size: 38) }
            VStack(alignment: .leading, spacing: 2) {
                Text(w.title).font(.app(15, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                Text("\(w.organization ?? store.user(w.requesterID).name) · \(w.helperIDs.count) of \(w.needed) helping")
                    .font(.app(12)).foregroundStyle(Palette.muted).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted.opacity(0.6))
        }
        .padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
    }
}

/// Pushed screen with the same layout as "New request" and "New event".
struct CreateOfferView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Set when editing one of your own offers.
    var editingID: String? = nil
    @State private var title = ""
    @State private var details = ""
    @State private var isSkill = false                 // false: a thing, true: time and know-how
    @State private var category: OfferCategory = .clothing
    @State private var communityID = ""
    @State private var place = ""
    @State private var pickup = ""
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var photos: [UIImage] = []
    @State private var bundledPhoto: String?           // photo that comes with the offer (sample data)
    @FocusState private var titleFocused: Bool

    private var canPost: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }
    private var categories: [OfferCategory] { isSkill ? OfferCategory.skills : OfferCategory.things }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                banner
                VStack(alignment: .leading, spacing: 22) {
                    // thing or time/skill
                    HStack(spacing: 8) {
                        FilterChip(title: "A thing", symbol: "shippingbox.fill", selected: !isSkill, fill: true) { setType(false) }
                        FilterChip(title: "Time & skills", symbol: "hands.sparkles.fill", selected: isSkill, fill: true) { setType(true) }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories) { c in FilterChip(title: c.rawValue, symbol: c.symbol, selected: category == c) { category = c } }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.horizontal, -16)

                    TextField(isSkill ? "What can you offer?" : "What are you giving away?", text: $title, axis: .vertical)
                        .font(.screenTitle).foregroundStyle(Palette.ink).focused($titleFocused).lineLimit(1...3)

                    VStack(alignment: .leading, spacing: 4) {
                        CreateRow(symbol: "mappin.and.ellipse") { TextField(isSkill ? "Where? Your place, theirs or online" : "Where can it be picked up?", text: $place) }
                        CreateRow(symbol: "clock") { TextField(isSkill ? "When are you available?" : "When? e.g. weekdays after 5 pm", text: $pickup) }
                    }

                    FieldLabel(title: "Post in") { CommunityPicker(selection: $communityID) }

                    DescriptionBox(placeholder: isSkill ? "What can people expect? Experience, languages, material …" : "Condition, size, anything people should know …", text: $details)
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.cream)
        .navigationTitle(editingID == nil ? "New offer" : "Edit offer").navigationBarTitleDisplayMode(.inline)
        .createBottomBar(editingID == nil ? "Post offer" : "Save changes", symbol: editingID == nil ? "gift.fill" : "checkmark", enabled: canPost) {
            let t = title.trimmingCharacters(in: .whitespaces)
            if let editingID {
                store.updateOffer(editingID, title: t, details: details, category: category, communityID: communityID,
                                  place: place, pickup: pickup, photo: photos.first)
            } else {
                store.createOffer(title: t, details: details, category: category, communityID: communityID,
                                  place: place, pickup: pickup, photos: photos)
            }
            dismiss()
        }
        .onAppear {
            if let id = editingID, let o = store.offer(id), title.isEmpty {
                title = o.title; details = o.details; category = o.category; isSkill = o.category.isSkill
                communityID = o.communityID; place = o.place; pickup = o.pickup; photos = o.userPhoto.map { [$0] } ?? []; bundledPhoto = o.imageName
            } else {
                titleFocused = true
            }
        }
        .onChange(of: pickerItems) {
            let picked = pickerItems
            Task {
                var images: [UIImage] = []
                for item in picked {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        images.append(img.downscaled(maxSide: 1600))
                    }
                }
                photos = images
            }
        }
    }

    /// The category banner, or your own photos once you added some (the first one, plus a count).
    private var banner: some View {
        ZStack(alignment: .bottomTrailing) {
            if let photo = photos.first {
                Color.clear.overlay(Image(uiImage: photo).resizable().scaledToFill()).clipped().frame(height: 140)
                    .overlay(alignment: .topLeading) {
                        if photos.count > 1 {
                            Text("\(photos.count) photos").font(.app(12, .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(.black.opacity(0.45), in: Capsule()).padding(12)
                        }
                    }
            } else if let bundledPhoto {
                FilledImage(name: bundledPhoto).frame(height: 140)
            } else {
                CreateHero(symbol: category.symbol, colors: category.gradient)
            }
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 5, matching: .images) {
                    Label(photos.isEmpty && bundledPhoto == nil ? "Add photos" : "Change", systemImage: "camera.fill").font(.app(13, .bold))
                        .foregroundStyle(Palette.ink).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Palette.surface, in: Capsule()).shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                }
                if !photos.isEmpty {
                    Button { photos = []; pickerItems = [] } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.ink)
                            .frame(width: 32, height: 32).background(Palette.surface, in: Circle())
                            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Remove photos")
                }
            }
            .padding(12)
        }
        .frame(height: 140)
    }

    private func setType(_ skill: Bool) {
        isSkill = skill
        if !categories.contains(category) { category = categories.first ?? .other }
    }
}

private extension UIImage {
    /// Downscales big camera photos before they are stored.
    func downscaled(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let f = maxSide / longest
        let target = CGSize(width: size.width * f, height: size.height * f)
        return UIGraphicsImageRenderer(size: target).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
