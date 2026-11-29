import SwiftUI

struct WantedCard: View {
    @Environment(Store.self) private var store
    let wantedID: String
    /// The interest that made this show up high in the list ("For you").
    var forYou: Interest? = nil

    var body: some View {
        if let s = store.wanted.first(where: { $0.id == wantedID }) {
            let helped = s.helperIDs.contains(store.meID)
            let pending = s.pendingHelperIDs.contains(store.meID)
            let mine = s.requesterID == store.meID
            // The top opens the detail page; the bottom row (with the button) is NOT inside the link,
            // so a tap on "I can help" can never open the page underneath.
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink(value: WantedRef(id: s.id)) {
                    VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        // the charity's logo, or the profile picture of the neighbor who asks
                        if let org = s.organization {
                            OrgLogo(name: org, size: 44)
                        } else {
                            AvatarView(user: store.user(s.requesterID), size: 44).opensProfile(s.requesterID)
                        }
                        Text(s.organization ?? (mine ? "You" : store.user(s.requesterID).name))
                            .font(.app(14, .semibold)).foregroundStyle(Palette.ink).lineLimit(2)
                        Spacer()
                        // status and category, always at the top right
                        HStack(spacing: 6) {
                            if s.isFulfilled { Pill(text: "Fulfilled", symbol: "checkmark.seal.fill", tint: Palette.primary) }
                            s.category.pill
                        }
                    }
                    if let forYou { ForYouPill(interest: forYou) }
                    if let cover = s.photos.first {
                        PhotoTileView(tile: cover).frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                    }
                    Text(s.title).font(.cardTitle).foregroundStyle(Palette.ink)

                    // one line of facts, like on the event cards
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                        Text(s.when).lineLimit(1)
                        if !s.place.isEmpty {
                            Text("·")
                            Image(systemName: "mappin.and.ellipse")
                            Text(s.place).lineLimit(1)
                        }
                    }
                    .font(.app(13)).foregroundStyle(Palette.muted)

                    CheckpointBar(emojis: s.checkpointEmojis, tint: s.category.tint, helpers: s.helperIDs.count, needed: s.needed)
                        .padding(.top, 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // bottom row like the event cards: who is in, and the action
                HStack {
                    if s.helperIDs.isEmpty {
                        Text(s.isFulfilled ? "Fulfilled" : "0 of \(s.needed) helping").font(.app(13)).foregroundStyle(Palette.muted)
                    } else {
                        AvatarStack(users: s.helperIDs.map { store.user($0) }, size: 28)
                        Text(s.isFulfilled ? "Fulfilled" : "\(s.helperIDs.count) of \(s.needed) helping").font(.app(13)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    if mine {
                        if !s.pendingHelperIDs.isEmpty && !s.isFulfilled {
                            Label("\(s.pendingHelperIDs.count) to confirm", systemImage: "bubble.left.fill")
                                .font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                        }
                    } else if !s.isFulfilled || helped || pending {
                        Button { store.offerHelp(s.id) } label: {
                            Text(helped ? "Helped ✓" : pending ? "Open chat" : "I can help")
                                .font(.app(14, .bold))
                                .foregroundStyle(helped || pending ? Palette.primary : Palette.onPrimary)
                                .padding(.horizontal, 18).padding(.vertical, 9)
                                .background(helped || pending ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).card().padding(.horizontal, 16)
        }
    }
}

/// The pictures of a request, swipeable.
struct PhotoGallery: View {
    let photos: [PhotoTile]
    @State private var page = 0
    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { i, tile in PhotoTileView(tile: tile).tag(i) }
        }
        .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

struct WantedDetailView: View {
    @Environment(Store.self) private var store
    let wantedID: String
    @State private var showEdit = false
    @State private var showReminder = false

    var body: some View {
        if let s = store.wanted.first(where: { $0.id == wantedID }) {
            let mine = s.requesterID == store.meID
            let helped = s.helperIDs.contains(store.meID)
            let pending = s.pendingHelperIDs.contains(store.meID)
            // no banner: the page starts with the title
            TextDetailScaffold {
                Pill(text: s.category.rawValue, symbol: s.category.symbol, tint: s.category.tint)
                if s.isFulfilled { Pill(text: "Fulfilled", symbol: "checkmark.seal.fill", tint: Palette.primary) }
            } trailing: {
                if mine {
                    Button { showEdit = true } label: {
                        Text("Edit").font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Palette.surface, in: Capsule()).overlay(Capsule().stroke(Palette.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            } content: {
                    VStack(alignment: .leading, spacing: 18) {
                        if !s.photos.isEmpty { PhotoGallery(photos: s.photos) }
                        Text(s.title).font(.screenTitle).foregroundStyle(Palette.ink)

                        VStack(alignment: .leading, spacing: 10) {
                            if let org = s.organization {
                                HStack(spacing: 10) {
                                    OrgLogo(name: org, size: 26)
                                    Text("Wanted by \(org)").font(.app(15)).foregroundStyle(Palette.ink)
                                }
                            } else {
                                PersonRow(user: store.user(s.requesterID), label: "Wanted by")
                            }
                            if !s.place.isEmpty { InfoRow(symbol: "mappin.and.ellipse", text: s.place) }
                            InfoRow(symbol: "clock", text: s.when)
                            InfoRow(symbol: store.community(s.communityID)?.symbol ?? "leaf.fill", text: store.community(s.communityID)?.name ?? "")
                                .opensCommunity(s.communityID)
                        }

                        Text(s.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Helping").font(.sectionTitle).foregroundStyle(Palette.ink)
                            CheckpointBar(emojis: s.checkpointEmojis, tint: s.category.tint, helpers: s.helperIDs.count, needed: s.needed)
                            Text("\(s.helperIDs.count) of \(s.needed) helping").font(.app(13, .semibold)).foregroundStyle(Palette.muted)
                            if !s.helperIDs.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 14) {
                                        ForEach(s.helperIDs, id: \.self) { id in
                                            VStack(spacing: 4) {
                                                AvatarView(user: store.user(id), size: 48).opensProfile(id)
                                                Text(store.user(id).firstName).font(.app(12)).foregroundStyle(Palette.muted)
                                            }
                                        }
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }

                        if mine {
                            PrimaryButton(title: "Edit request", symbol: "pencil", filled: false) { showEdit = true }
                            if !s.isFulfilled {
                                PrimaryButton(title: "Mark as fulfilled", symbol: "checkmark.seal.fill") { withAnimation { store.markFulfilled(s.id) } }
                                // Live mode: tell the whole community in the newsfeed that more helpers are needed.
                                if let post = store.event(s.id) {
                                    if post.hasActiveReminder {
                                        PrimaryButton(title: "Remove call for helpers", symbol: "megaphone", filled: false) { store.clearReminder(s.id) }
                                    } else if !post.isFull {
                                        PrimaryButton(title: "Call for more helpers", symbol: "megaphone.fill", filled: false) { showReminder = true }
                                    }
                                }
                            }
                            if !s.pendingHelperIDs.isEmpty && !s.isFulfilled {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Offers to confirm").font(.sectionTitle).foregroundStyle(Palette.ink)
                                    ForEach(s.pendingHelperIDs, id: \.self) { id in
                                        HStack(spacing: 12) {
                                            AvatarView(user: store.user(id), size: 40).opensProfile(id)
                                            Text(store.user(id).name).font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                                            Spacer()
                                            Button { store.presentChat("chat-\(s.id)-\(id)") } label: {
                                                Label("Chat", systemImage: "bubble.left.fill").font(.app(14, .semibold))
                                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                                    .foregroundStyle(Palette.ink).background(Palette.sand, in: Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        } else if s.isFulfilled && !helped && !pending {
                            Pill(text: "This request is fulfilled. Thank you!", symbol: "checkmark.seal.fill", tint: Palette.primary)
                        } else {
                            PrimaryButton(title: helped ? "Helped ✓" : pending ? "Open chat" : "I can help",
                                          symbol: helped || pending ? "bubble.left.fill" : nil, filled: !(helped || pending)) {
                                store.offerHelp(s.id)
                            }
                        }
                    }

                let neighbors = store.offers.filter { !$0.isGiven && $0.ownerID != store.meID && $0.category.rawValue == s.category.rawValue }.prefix(3).map { $0 }
                if mine && !neighbors.isEmpty && !s.isFulfilled {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Offered by neighbors").font(.sectionTitle).foregroundStyle(Palette.ink)
                        Text("Neighbors who offer exactly what you are seeking.").font(.app(13)).foregroundStyle(Palette.muted)
                        VStack(spacing: 0) {
                            ForEach(Array(neighbors.enumerated()), id: \.element.id) { i, o in
                                if i > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 62) }
                                NavigationLink(value: OfferRef(id: o.id)) {
                                    HStack(spacing: 12) {
                                        AvatarView(user: store.user(o.ownerID), size: 38).opensProfile(o.ownerID)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(o.title).font(.app(15, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                                            Text("\(store.user(o.ownerID).firstName) · \(o.distance)").font(.app(12)).foregroundStyle(Palette.muted)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted.opacity(0.6))
                                    }
                                    .padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .card()
                    }
                }
            }

            .navigationDestination(isPresented: $showEdit) { CreateWantedView(editingID: s.id) }
            .sheet(isPresented: $showReminder) { if let post = store.event(s.id) { ReminderSheet(event: post) } }
        }
    }

}

/// Progress bar with 4 emoji checkpoints at 25 / 50 / 75 / 100 %. Reached ones are in colour, open ones greyed out.
struct CheckpointBar: View {
    let emojis: [String]
    let tint: Color
    let helpers: Int
    let needed: Int

    private var progress: Double { min(1, Double(helpers) / Double(max(needed, 1))) }
    /// One checkpoint per person needed, at most 4.
    private var count: Int { WantedRequest.checkpointCount(needed: needed) }

    private let size: CGFloat = 30

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let fillWidth: CGFloat = max(6, w * CGFloat(progress))
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.sand).frame(height: 6)
                Capsule().fill(Palette.primary).frame(width: fillWidth, height: 6)
                ForEach(1...count, id: \.self) { i in
                    checkpoint(i, width: w)
                }
            }
            .frame(height: size)
        }
        .frame(height: size)
        .animation(.snappy, value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(helpers) of \(needed) helping")
    }

    private func checkpoint(_ i: Int, width w: CGFloat) -> some View {
        let on = progress >= Double(i) / Double(count) - 0.0001
        let x: CGFloat = min(w - size / 2, max(size / 2, w * CGFloat(i) / CGFloat(count) - size / 2))
        let emoji = emojis[WantedRequest.emojiSlots(count: count)[i - 1]]
        return Text(emoji).font(.system(size: 16))
            .saturation(on ? 1 : 0).opacity(on ? 1 : 0.35)
            .frame(width: size, height: size)
            .background(Palette.surface, in: Circle())
            .overlay(Circle().stroke(on ? Palette.primary : Palette.primary.opacity(0.3), lineWidth: on ? 2 : 1))
            .position(x: x, y: size / 2)
    }
}

/// Emoji grid in a bottom sheet (like the reaction pickers in chat apps): pick one, the sheet closes.
/// "Any emoji" opens the system emoji keyboard for everything that is not in the grid.
struct EmojiPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let tint: Color
    let defaultEmoji: String
    let suggested: String
    let onPick: (String) -> Void
    @State private var typed = ""
    @FocusState private var typing: Bool

    private static let groups: [(String, [String])] = [
        ("Food & drink", ["🥫", "🍝", "🍎", "🥕", "🍞", "🥛", "🧃", "☕️", "🍲", "🥪", "🍚", "🫘"]),
        ("Clothes", ["🧥", "🧦", "🧣", "🧤", "🧢", "👕", "👖", "👟", "🥾", "🎒", "👶", "🧸"]),
        ("Home", ["🛋️", "🛏️", "🧼", "🧴", "🪥", "🧻", "🕯️", "💡", "🪑", "🍳", "🧹", "📦"]),
        ("Skills & help", ["📚", "✏️", "🧮", "💻", "📱", "🔧", "🪛", "🚲", "🛞", "🌱", "🤝", "🗣️"]),
        ("Hearts & fun", ["❤️", "💛", "💚", "🎁", "🎉", "⭐️", "🌻", "🧩", "🎲", "⚽️", "🎨", "🎵"]),
    ]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Button { onPick(defaultEmoji); dismiss() } label: {
                        HStack(spacing: 10) {
                            Text(defaultEmoji).font(.system(size: 26))
                            Text("Use the category emoji").font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                            Spacer()
                        }
                        .padding(12).background(Palette.sand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 10) {
                        Image(systemName: "face.smiling").foregroundStyle(Palette.muted)
                        TextField("Any emoji: switch to the emoji keyboard", text: $typed).focused($typing).font(.app(15))
                            .onChange(of: typed) {
                                if let e = typed.last(where: { $0.isEmoji }) { onPick(String(e)); dismiss() }
                            }
                    }
                    .padding(12).background(Palette.sand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    ForEach(Self.groups, id: \.0) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.0).font(.fieldLabel).foregroundStyle(Palette.muted)
                            LazyVGrid(columns: columns, spacing: 6) {
                                ForEach(group.1, id: \.self) { e in
                                    Button { onPick(e); dismiss() } label: {
                                        Text(e).font(.system(size: 30)).frame(maxWidth: .infinity).frame(height: 50)
                                            .background(e == suggested ? tint.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Choose emoji").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark").fontWeight(.semibold) } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private extension Character {
    var isEmoji: Bool { unicodeScalars.first.map { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && unicodeScalars.count > 1) } ?? false }
}

private struct TintedIconLabel: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.foregroundStyle(tint).frame(width: 16)
            configuration.title
        }
    }
}

/// Pushed screen (not a sheet) that mirrors the detail page: category hero on top, then the same info rows as inline fields.
struct CreateWantedView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Set when editing one of your own requests.
    var editingID: String? = nil
    @State private var title = ""
    @State private var details = ""
    @State private var category: WantedCategory = .food
    @State private var communityID = ""
    @State private var when = ""
    @State private var place = ""
    @State private var organization = ""
    @State private var needed = 5
    @State private var custom: [String?] = Array(repeating: nil, count: 4)   // nil = category default
    @State private var pickingSlot: Int? = nil
    /// Pictures as they will be saved (first = cover), plus new ones picked here.
    @State private var kept: [PhotoTile] = []
    @State private var images: [UIImage] = []
    @FocusState private var titleFocused: Bool

    private var canPost: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CreateHero(symbol: category.symbol, colors: (category.tint, category.tint.opacity(0.55)))
                VStack(alignment: .leading, spacing: 22) {
                    categoryPicker

                    TextField("What are you searching for?", text: $title, axis: .vertical)
                        .font(.screenTitle).foregroundStyle(Palette.ink)
                        .focused($titleFocused).lineLimit(1...3)

                    VStack(alignment: .leading, spacing: 4) {
                        CreateRow(symbol: "person.fill") { TextField("Charity or organization (optional)", text: $organization) }
                        CreateRow(symbol: "mappin.and.ellipse") { TextField("Where? Drop-off or meeting place", text: $place) }
                        CreateRow(symbol: "clock") { TextField("When? e.g. Sat 10–14", text: $when) }
                        CreateRow(symbol: "person.2.fill") {
                            Stepper(value: $needed, in: 1...50) {
                                Text("\(needed) helper\(needed == 1 ? "" : "s") needed").font(.app(15)).foregroundStyle(Palette.ink)
                            }
                        }
                    }

                    FieldLabel(title: "Post in") { CommunityPicker(selection: $communityID) }

                    FieldLabel(title: "Progress emojis") { emojiPicker }

                    DescriptionBox(placeholder: "Describe what you need: quantity, condition, what NOT to bring …", text: $details)

                    PhotoEditor(kept: $kept, images: $images)
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.cream)
        .navigationTitle(editingID == nil ? "New request" : "Edit request").navigationBarTitleDisplayMode(.inline)
        .createBottomBar(editingID == nil ? "Post request" : "Save changes", symbol: editingID == nil ? "paperplane.fill" : "checkmark", enabled: canPost) {
            let t = title.trimmingCharacters(in: .whitespaces)
            if let editingID {
                // on the server only the pictures can be changed so far: don't show "not available" for an untouched text
                let s = store.wanted.first { $0.id == editingID }
                let textChanged = s.map { $0.title != t || $0.details != details || $0.category != category || $0.communityID != communityID
                    || $0.when != when || $0.place != place || $0.organization != (organization.isEmpty ? nil : organization)
                    || $0.needed != needed || $0.emojis != chosenEmojis } ?? true
                if !store.isLive || textChanged {
                    store.updateWanted(editingID, title: t, details: details, category: category, communityID: communityID,
                                      when: when, place: place, organization: organization.isEmpty ? nil : organization, needed: needed, emojis: chosenEmojis)
                }
                store.updateWantedPhotos(editingID, keep: kept, images: images)
            } else {
                store.createWanted(title: t, details: details, category: category, communityID: communityID,
                                  when: when, place: place, organization: organization.isEmpty ? nil : organization, needed: needed, emojis: chosenEmojis,
                                  photos: images)
            }
            dismiss()
        }
        .onAppear {
            if let id = editingID, let s = store.wanted.first(where: { $0.id == id }), title.isEmpty {
                title = s.title; details = s.details; category = s.category; communityID = s.communityID
                when = s.when; place = s.place; organization = s.organization ?? ""; needed = s.needed; kept = s.photos
                if let e = s.emojis, e.count == 4 { custom = e }
            } else if communityID.isEmpty {
                communityID = store.active.first ?? store.joined.first ?? ""
                titleFocused = true
            }
        }
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(WantedCategory.allCases) { c in
                    CategoryChip(title: c.rawValue, symbol: c.symbol, tint: c.tint, selected: category == c) { category = c }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
    }

    /// nil while every slot still has the category default.
    private var chosenEmojis: [String]? {
        custom.contains { $0 != nil } ? custom.map { $0 ?? category.emoji } : nil
    }

    private var emojiPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            // one slot per person needed (at most 4), so the form shows exactly what the card will show
            let count = WantedRequest.checkpointCount(needed: needed)
            let slots = WantedRequest.emojiSlots(count: count)
            HStack(spacing: 10) {
                ForEach(0..<count, id: \.self) { n in
                    let i = slots[n]
                    Button { pickingSlot = i } label: {
                        VStack(spacing: 4) {
                            Text(custom[i] ?? category.emoji).font(.system(size: 26)).frame(width: 56, height: 56)
                                .background(Palette.sand, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "pencil.circle.fill").font(.system(size: 18))
                                        .foregroundStyle(category.tint, Palette.surface).offset(x: 4, y: 4)
                                }
                            Text("\((n + 1) * 100 / count)%").font(.app(11, .semibold)).foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Tap a checkpoint to change its emoji.").font(.app(12)).foregroundStyle(Palette.muted)
        }
        .sheet(item: Binding(get: { pickingSlot.map { SlotID(id: $0) } }, set: { pickingSlot = $0?.id })) { slot in
            EmojiPickerSheet(tint: category.tint, defaultEmoji: category.emoji, suggested: category.emoji) { picked in
                custom[slot.id] = (picked == category.emoji ? nil : picked)
            }
        }
    }

    private struct SlotID: Identifiable { let id: Int }


}
