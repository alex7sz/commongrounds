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
            .sheet(isPresented: $showCreate) { CreateSkillView() }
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
            let progress = min(1, Double(s.helperIDs.count) / Double(max(s.needed, 1)))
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
                    ProgressView(value: progress).tint(s.category.tint)
                    Text("\(s.helperIDs.count) of \(s.needed) helping").font(.app(12, .semibold)).foregroundStyle(Palette.muted)
                }

                if mine {
                    if !s.pendingHelperIDs.isEmpty {
                        Label("\(s.pendingHelperIDs.count) offer\(s.pendingHelperIDs.count == 1 ? "" : "s") to confirm in Chats", systemImage: "bubble.left.fill")
                            .font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                    }
                } else {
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
                        Pill(text: s.category.rawValue, symbol: s.category.symbol, tint: s.category.tint)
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
                            ProgressView(value: min(1, Double(s.helperIDs.count) / Double(max(s.needed, 1)))).tint(s.category.tint)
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
                            if !s.pendingHelperIDs.isEmpty {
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
        }
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary).frame(width: 26)
            Text(text).font(.app(15)).foregroundStyle(Palette.ink)
        }
    }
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

struct CreateSkillView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var category: SkillCategory = .food
    @State private var communityID = ""
    @State private var when = ""
    @State private var place = ""
    @State private var organization = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    label("What are you searching for?")
                    TextField("e.g. Canned food for the Tafel", text: $title).fieldStyle()
                    label("Charity or organization (optional)")
                    TextField("e.g. Tafel Freimann", text: $organization).fieldStyle()
                    label("Category")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(SkillCategory.allCases) { c in FilterChip(title: c.rawValue, symbol: c.symbol, selected: category == c) { category = c } } }
                    }
                    label("Community")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(store.joinedCommunities) { c in FilterChip(title: c.name, symbol: c.symbol, selected: communityID == c.id) { communityID = c.id } } }
                    }
                    label("Needed by / drop-off time")
                    TextField("e.g. Drop-off Sat 10–14", text: $when).fieldStyle()
                    label("Drop-off place")
                    TextField("e.g. Lerchenauer Str. 21", text: $place).fieldStyle()
                    label("Details")
                    TextField("Condition, quantity, what NOT to bring …", text: $details, axis: .vertical).lineLimit(3...6).fieldStyle()
                    PrimaryButton(title: "Post request", symbol: "magnifyingglass") {
                        store.createSkill(title: title.isEmpty ? "Donations wanted" : title, details: details, category: category, communityID: communityID, when: when,
                                      place: place, organization: organization.isEmpty ? nil : organization)
                        dismiss()
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Post a request").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { if communityID.isEmpty { communityID = store.active.first ?? store.joined.first ?? "" } }
        }
        .presentationDetents([.large])
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.app(13, .bold)).foregroundStyle(Palette.muted)
    }
}
