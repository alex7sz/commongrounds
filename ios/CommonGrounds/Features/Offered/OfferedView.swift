import SwiftUI
import PhotosUI

struct OfferTile: View {
    @Environment(Store.self) private var store
    let item: OfferItem

    var body: some View {
        let mine = item.ownerID == store.meID
        let asked = item.interestedIDs.contains(store.meID)
        VStack(alignment: .leading, spacing: 0) {
            // The top opens the detail page; the bottom row (with the button) is NOT inside the link.
            NavigationLink(value: OfferRef(id: item.id)) {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        OfferPicture(item: item, symbolSize: 60)
                        if item.isGiven { Color.black.opacity(0.35) }
                        // status and category, always at the top right
                        HStack(spacing: 6) {
                            if item.isGiven { statusPill("Given away", symbol: "checkmark.seal.fill", tint: Palette.primary) }
                            else if item.reservedByID != nil { statusPill("Reserved", symbol: "lock.fill", tint: Palette.muted) }
                            item.category.pill.background(Palette.surface, in: Capsule())
                        }
                        .padding(10)
                    }
                    .frame(height: 180).clipped()
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title).font(.cardTitle).foregroundStyle(Palette.ink)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.and.ellipse")
                            Text(mine ? item.place : "\(item.place) · \(item.distance)").lineLimit(1)
                        }
                        .font(.app(13)).foregroundStyle(Palette.muted)
                    }
                    .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // bottom row like the request cards: who offers it, and the action
            HStack(spacing: 8) {
                AvatarView(user: store.user(item.ownerID), size: 28)
                Text(mine ? "You" : store.user(item.ownerID).name).font(.app(13, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                Spacer()
                if mine {
                    if !item.interestedIDs.isEmpty && !item.isGiven {
                        Label("\(item.interestedIDs.count) interested", systemImage: "bubble.left.fill")
                            .font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                    }
                } else if item.givenToID == store.meID {
                    Text("Handed over to you ✓").font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                } else if !item.isGiven && (item.reservedByID == nil || asked) {
                    Button {
                        if asked { store.presentChat("chat-\(item.id)-\(store.meID)") } else { store.claim(item.id) }
                    } label: {
                        Text(asked ? "Open chat" : "I'd like this")
                            .font(.app(14, .bold))
                            .foregroundStyle(asked ? Palette.primary : Palette.onPrimary)
                            .padding(.horizontal, 18).padding(.vertical, 9)
                            .background(asked ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 14)
        }
        .card()
    }

    private func statusPill(_ text: String, symbol: String, tint: Color) -> some View {
        Pill(text: text, symbol: symbol, tint: tint).background(Palette.surface, in: Capsule())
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
                    if r.isGiven { Pill(text: "Given away", symbol: "checkmark.seal.fill", tint: Palette.primary) }
                    else if r.reservedByID != nil { Pill(text: "Reserved", symbol: "lock.fill", tint: Palette.muted) }
                }
                Text(r.title).font(.screenTitle).foregroundStyle(Palette.ink)

                VStack(alignment: .leading, spacing: 10) {
                    InfoRow(symbol: "mappin.and.ellipse", text: mine ? r.place : "\(r.place) · \(r.distance) away")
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
