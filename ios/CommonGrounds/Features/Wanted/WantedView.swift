import SwiftUI

struct SkillsView: View {
    @Environment(Store.self) private var store
    @State private var categories: Set<SkillCategory> = []
    @State private var scope = 0   // 0 all, 1 I'm helping, 2 my requests
    @State private var query = ""
    @State private var showCreate = false
    @State private var showFilter = false

    private var requests: [SkillRequest] {
        store.skills.filter { store.active.contains($0.communityID) }
            .filter {
                switch scope {
                case 1: return $0.helperIDs.contains(store.meID) || $0.pendingHelperIDs.contains(store.meID)
                case 2: return $0.requesterID == store.meID
                default: return true
                }
            }
            // search and category filter only apply to the "All" list
            // "All" shows only open requests from others; yours are under "My requests"
            .filter { scope != 0 || (!$0.isFulfilled && $0.requesterID != store.meID) }
            .filter { scope != 0 || categories.isEmpty || categories.contains($0.category) }
            .filter { scope != 0 || query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || ($0.organization ?? "").localizedCaseInsensitiveContains(query) }
    }

    private var filtersActive: Bool { !categories.isEmpty }

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ScopeTabs(titles: ["All", "I'm helping", "My requests"], selection: $scope)
                            if scope == 0 {
                                SearchFilterRow(placeholder: "Search what's needed", query: $query) {
                                    Button { showFilter = true } label: { FilterIcon(active: filtersActive) }.buttonStyle(.plain)
                                        .popover(isPresented: $showFilter) { FilterPopover(mineOnly: .constant(false), categories: $categories) }
                                }
                                ActiveFilters(active: filtersActive, onClear: { categories = [] }) {
                                    ForEach(SkillCategory.allCases.filter { categories.contains($0) }) { Pill(text: $0.rawValue, symbol: $0.symbol, tint: $0.tint) }
                                }
                            }
                            if requests.isEmpty {
                                switch scope {
                                case 1: EmptyState(symbol: "hand.raised", title: "Not helping yet", message: "Tap \"I can help\" on a request to get started.")
                                case 2: EmptyState(symbol: "magnifyingglass", title: "No requests yet", message: "Tap + to ask for something your charity or neighbors need.")
                                default: EmptyState(symbol: "hand.raised", title: "Nothing wanted here", message: "Is your charity or neighbor searching for something? Post it.")
                                }
                            }
                            ForEach(requests) { r in
                                NavigationLink(value: r.id) { SkillCard(skillID: r.id) }.buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 14).padding(.bottom, 70)
                        .animation(nil, value: scope)
                    }
                    Button { showCreate = true } label: {
                        Image(systemName: "plus").font(.system(size: 24, weight: .semibold)).foregroundStyle(Palette.onPrimary)
                            .frame(width: 58, height: 58).background(Palette.primary, in: Circle())
                            .shadow(color: Palette.primary.opacity(0.35), radius: 10, y: 5)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Post a request")
                    .padding(.trailing, 18).padding(.bottom, 14)
                }
            }
            .navigationDestination(for: String.self) { SkillDetailView(skillID: $0) }
            .navigationDestination(isPresented: $showCreate) { CreateSkillView() }
        }
    }
}

struct SkillCard: View {
    @Environment(Store.self) private var store
    let skillID: String

    var body: some View {
        if let s = store.skills.first(where: { $0.id == skillID }) {
            let helped = s.helperIDs.contains(store.meID)
            let pending = s.pendingHelperIDs.contains(store.meID)
            let mine = s.requesterID == store.meID
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: s.category.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(s.category.tint)
                        .frame(width: 44, height: 44).background(s.category.tint.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.organization ?? (mine ? "You" : store.user(s.requesterID).name))
                            .font(.app(14, .semibold)).foregroundStyle(Palette.ink)
                        Text(s.category.rawValue).font(.app(12, .semibold)).foregroundStyle(s.category.tint)
                    }
                    Spacer()
                    if s.isFulfilled { Pill(text: "Fulfilled", symbol: "checkmark.seal.fill", tint: Palette.primary) }
                }
                Text(s.title).font(.app(19, .heavy)).foregroundStyle(Palette.ink)
                Text(s.details).font(.app(14)).foregroundStyle(Palette.muted).lineLimit(2)

                VStack(alignment: .leading, spacing: 6) {
                    if !s.place.isEmpty {
                        Label(s.place, systemImage: "mappin.and.ellipse")
                    }
                    Label(s.when, systemImage: "clock")
                }
                .font(.app(13)).foregroundStyle(Palette.ink).labelStyle(TintedIconLabel(tint: s.category.tint))

                VStack(alignment: .leading, spacing: 6) {
                    CheckpointBar(emojis: s.checkpointEmojis, tint: s.category.tint, helpers: s.helperIDs.count, needed: s.needed)
                    Text(s.isFulfilled ? "Fulfilled · thank you to everyone who helped" : "\(s.helperIDs.count) of \(s.needed) helping").font(.app(12, .semibold)).foregroundStyle(Palette.muted)
                }

                if mine {
                    if !s.pendingHelperIDs.isEmpty && !s.isFulfilled {
                        Label("\(s.pendingHelperIDs.count) offer\(s.pendingHelperIDs.count == 1 ? "" : "s") to confirm in Chats", systemImage: "bubble.left.fill")
                            .font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                    }
                } else if !s.isFulfilled || helped || pending {
                    Button { store.offerHelp(s.id) } label: {
                        Text(helped ? "Helped ✓" : pending ? "Open chat" : "I can help")
                            .font(.app(15, .bold)).frame(maxWidth: .infinity).padding(.vertical, 11)
                            .foregroundStyle(helped || pending ? Palette.primary : Palette.onPrimary)
                            .background(helped || pending ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).card().padding(.horizontal, 16)
        }
    }
}

struct SkillDetailView: View {
    @Environment(Store.self) private var store
    let skillID: String
    @State private var showEdit = false

    var body: some View {
        if let s = store.skills.first(where: { $0.id == skillID }) {
            let mine = s.requesterID == store.meID
            let helped = s.helperIDs.contains(store.meID)
            let pending = s.pendingHelperIDs.contains(store.meID)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ZStack {
                        LinearGradient(colors: [s.category.tint, s.category.tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: s.category.symbol).font(.system(size: 84, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                    }
                    .frame(height: 220)

                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 8) {
                            Pill(text: s.category.rawValue, symbol: s.category.symbol, tint: s.category.tint)
                            if s.isFulfilled { Pill(text: "Fulfilled", symbol: "checkmark.seal.fill", tint: Palette.primary) }
                        }
                        Text(s.title).font(.app(26, .heavy)).foregroundStyle(Palette.ink)

                        VStack(alignment: .leading, spacing: 10) {
                            row("person.fill", "Wanted by \(s.organization ?? (mine ? "you" : store.user(s.requesterID).name))")
                            if !s.place.isEmpty { row("mappin.and.ellipse", s.place) }
                            row("clock", s.when)
                            row(store.community(s.communityID)?.symbol ?? "leaf.fill", store.community(s.communityID)?.name ?? "")
                        }

                        Text(s.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Helping").font(.app(18, .bold)).foregroundStyle(Palette.ink)
                            CheckpointBar(emojis: s.checkpointEmojis, tint: s.category.tint, helpers: s.helperIDs.count, needed: s.needed)
                            Text("\(s.helperIDs.count) of \(s.needed) helping").font(.app(13, .semibold)).foregroundStyle(Palette.muted)
                            if !s.helperIDs.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 14) {
                                        ForEach(s.helperIDs, id: \.self) { id in
                                            VStack(spacing: 4) {
                                                AvatarView(user: store.user(id), size: 48)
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
                            }
                            if !s.pendingHelperIDs.isEmpty && !s.isFulfilled {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Offers to confirm").font(.app(18, .bold)).foregroundStyle(Palette.ink)
                                    ForEach(s.pendingHelperIDs, id: \.self) { id in
                                        HStack(spacing: 12) {
                                            AvatarView(user: store.user(id), size: 40)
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
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 30)
            }
            .background(Palette.cream)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mine { ToolbarItem(placement: .primaryAction) { Button("Edit") { showEdit = true } } }
            }
            .navigationDestination(isPresented: $showEdit) { CreateSkillView(editingID: s.id) }
        }
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 26)
            Text(text).font(.app(15)).foregroundStyle(Palette.ink)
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

    private let size: CGFloat = 30

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let fillWidth: CGFloat = max(6, w * CGFloat(progress))
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.sand).frame(height: 6)
                Capsule().fill(Palette.primary).frame(width: fillWidth, height: 6)
                ForEach(1...4, id: \.self) { i in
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
        let on = progress >= Double(i) / 4 - 0.0001
        let x: CGFloat = min(w - size / 2, max(size / 2, w * CGFloat(i) / 4 - size / 2))
        return Text(emojis[i - 1]).font(.system(size: 16))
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
                            Text(group.0).font(.app(13, .bold)).foregroundStyle(Palette.muted)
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
struct CreateSkillView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Set when editing one of your own requests.
    var editingID: String? = nil
    @State private var title = ""
    @State private var details = ""
    @State private var category: SkillCategory = .food
    @State private var communityID = ""
    @State private var when = ""
    @State private var place = ""
    @State private var organization = ""
    @State private var needed = 5
    @State private var custom: [String?] = Array(repeating: nil, count: 4)   // nil = category default
    @State private var pickingSlot: Int? = nil
    @FocusState private var titleFocused: Bool

    private var canPost: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 22) {
                    categoryPicker

                    TextField("What are you searching for?", text: $title, axis: .vertical)
                        .font(.app(26, .heavy)).foregroundStyle(Palette.ink)
                        .focused($titleFocused).lineLimit(1...3)

                    VStack(alignment: .leading, spacing: 4) {
                        fieldRow("person.fill") { TextField("Charity or organization (optional)", text: $organization) }
                        fieldRow("mappin.and.ellipse") { TextField("Where? Drop-off or meeting place", text: $place) }
                        fieldRow("clock") { TextField("When? e.g. Sat 10–14", text: $when) }
                        fieldRow("person.2.fill") {
                            Stepper(value: $needed, in: 1...50) {
                                Text("\(needed) helper\(needed == 1 ? "" : "s") needed").font(.app(15)).foregroundStyle(Palette.ink)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Post in").font(.app(13, .bold)).foregroundStyle(Palette.muted)
                        communityPicker
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Progress emojis").font(.app(13, .bold)).foregroundStyle(Palette.muted)
                        emojiPicker
                    }

                    TextField("Describe what you need: quantity, condition, what NOT to bring …", text: $details, axis: .vertical)
                        .font(.app(16)).lineLimit(4...10)
                        .padding(14).background(Palette.sand, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.cream)
        .navigationTitle(editingID == nil ? "New request" : "Edit request").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: editingID == nil ? "Post request" : "Save changes", symbol: editingID == nil ? "paperplane.fill" : "checkmark", tint: canPost ? Palette.primary : Palette.muted.opacity(0.5)) {
                let t = title.trimmingCharacters(in: .whitespaces)
                if let editingID {
                    store.updateSkill(editingID, title: t, details: details, category: category, communityID: communityID,
                                      when: when, place: place, organization: organization.isEmpty ? nil : organization, needed: needed, emojis: chosenEmojis)
                } else {
                    store.createSkill(title: t, details: details, category: category, communityID: communityID,
                                      when: when, place: place, organization: organization.isEmpty ? nil : organization, needed: needed, emojis: chosenEmojis)
                }
                dismiss()
            }
            .disabled(!canPost)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Palette.cream)
            .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
        }
        .onAppear {
            if let id = editingID, let s = store.skills.first(where: { $0.id == id }), title.isEmpty {
                title = s.title; details = s.details; category = s.category; communityID = s.communityID
                when = s.when; place = s.place; organization = s.organization ?? ""; needed = s.needed
                if let e = s.emojis, e.count == 4 { custom = e }
            } else if communityID.isEmpty {
                communityID = store.active.first ?? store.joined.first ?? ""
                titleFocused = true
            }
        }
    }

    private var hero: some View {
        ZStack {
            LinearGradient(colors: [category.tint, category.tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: category.symbol).font(.system(size: 64, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                .id(category)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
        }
        .frame(height: 140)
        .animation(.snappy(duration: 0.25), value: category)
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SkillCategory.allCases) { c in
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
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { i in
                    Button { pickingSlot = i } label: {
                        VStack(spacing: 4) {
                            Text(custom[i] ?? category.emoji).font(.system(size: 26)).frame(width: 56, height: 56)
                                .background(Palette.sand, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "pencil.circle.fill").font(.system(size: 18))
                                        .foregroundStyle(category.tint, Palette.surface).offset(x: 4, y: 4)
                                }
                            Text("\((i + 1) * 25)%").font(.app(11, .semibold)).foregroundStyle(Palette.muted)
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

    private var communityPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.joinedCommunities) { c in
                    CategoryChip(title: c.name, symbol: c.symbol, tint: Palette.primary, selected: communityID == c.id) { communityID = c.id }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
    }

    private func fieldRow<C: View>(_ symbol: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 26)
            content().font(.app(15))
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }
}
