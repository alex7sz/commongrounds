import SwiftUI

struct SkillsView: View {
    @Environment(Store.self) private var store
    @State private var category: SkillCategory? = nil
    @State private var mineOnly = false
    @State private var showCreate = false

    private var requests: [SkillRequest] {
        store.skills.filter { store.active.contains($0.communityID) && (category == nil || $0.category == category) }
            .filter { !mineOnly || $0.requesterID == store.meID || $0.helperIDs.contains(store.meID) }
    }

    var body: some View {
        NavigationStack {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Neighbors helping neighbors").font(.app(22, .heavy)).foregroundStyle(Palette.ink)
                                Text("Offer a hand and join the group chat to coordinate.")
                                    .font(.app(14)).foregroundStyle(Palette.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)

                            Picker("Filter", selection: $mineOnly) {
                                Text("All requests").tag(false)
                                Text("Mine").tag(true)
                            }
                            .pickerStyle(.segmented).padding(.horizontal, 16)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    FilterChip(title: "All", selected: category == nil) { category = nil }
                                    ForEach(SkillCategory.allCases) { c in
                                        FilterChip(title: c.rawValue, symbol: c.symbol, selected: category == c) { category = (category == c ? nil : c) }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                            if requests.isEmpty {
                                EmptyState(symbol: "hand.raised", title: "No requests here", message: "Need a hand? Ask your neighbors.")
                            }
                            ForEach(requests) { SkillCard(skillID: $0.id) }
                        }
                        .padding(.vertical, 14).padding(.bottom, 70)
                    }
                    FAB(label: "Ask for help", symbol: "hand.raised.fill") { showCreate = true }
                }
            }
            .sheet(isPresented: $showCreate) { CreateSkillView() }
        }
    }
}

struct SkillCard: View {
    @Environment(Store.self) private var store
    let skillID: String

    var body: some View {
        if let s = store.skills.first(where: { $0.id == skillID }) {
            let helping = s.helperIDs.contains(store.meID)
            let mine = s.requesterID == store.meID
            let c = store.community(s.communityID)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: s.category.symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 48, height: 48).background(s.category.tint.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title).font(.app(17, .bold)).foregroundStyle(Palette.ink)
                        HStack(spacing: 6) {
                            AvatarView(user: store.user(s.requesterID), size: 20)
                            Text(mine ? "You" : store.user(s.requesterID).name).font(.app(13)).foregroundStyle(Palette.muted)
                            Text("·").foregroundStyle(Palette.muted)
                            Text(c?.name ?? "").font(.app(13)).foregroundStyle(Palette.muted)
                        }
                    }
                    Spacer()
                }
                Text(s.details).font(.app(15)).foregroundStyle(Palette.ink)
                HStack(spacing: 8) {
                    Pill(text: s.when, symbol: "clock.fill", tint: Palette.terracotta)
                    Pill(text: s.category.rawValue, tint: s.category.tint)
                }
                Divider().overlay(Palette.line)
                HStack {
                    if s.helperIDs.isEmpty {
                        Text("No helpers yet").font(.app(13)).foregroundStyle(Palette.muted)
                    } else {
                        AvatarStack(users: s.helperIDs.map { store.user($0) }, size: 28)
                        Text("\(s.helperIDs.count) of \(s.needed) helping").font(.app(13)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    if helping || mine {
                        Button { store.openChat(s.chatID) } label: {
                            Label("Chat", systemImage: "bubble.left.and.bubble.right.fill")
                                .font(.app(14, .bold))
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .foregroundStyle(Palette.plum).background(Palette.plum.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if !mine {
                        Button { withAnimation(.snappy) { store.toggleHelp(s.id) } } label: {
                            Text(helping ? "Helping ✓" : "I can help")
                                .font(.app(14, .bold))
                                .padding(.horizontal, 16).padding(.vertical, 9)
                                .foregroundStyle(helping ? Palette.primary : Palette.onPrimary)
                                .background(helping ? Palette.primary.opacity(0.12) : Palette.primary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16).card().padding(.horizontal, 16)
        }
    }
}

struct CreateSkillView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var category: SkillCategory = .tech
    @State private var communityID = ""
    @State private var when = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    label("What do you need help with?")
                    TextField("e.g. Help assembling a bookshelf", text: $title).fieldStyle()
                    label("Category")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(SkillCategory.allCases) { c in FilterChip(title: c.rawValue, symbol: c.symbol, selected: category == c) { category = c } } }
                    }
                    label("Community")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(store.joinedCommunities) { c in FilterChip(title: c.name, symbol: c.symbol, selected: communityID == c.id) { communityID = c.id } } }
                    }
                    label("When")
                    TextField("e.g. Saturday afternoon", text: $when).fieldStyle()
                    label("Details")
                    TextField("Anything helpers should know?", text: $details, axis: .vertical).lineLimit(3...6).fieldStyle()
                    PrimaryButton(title: "Post request", symbol: "hand.raised.fill") {
                        store.createSkill(title: title.isEmpty ? "Could use a hand" : title, details: details, category: category, communityID: communityID, when: when)
                        dismiss()
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("Ask for help").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { if communityID.isEmpty { communityID = store.active.first ?? store.joined.first ?? "" } }
        }
        .presentationDetents([.large])
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.app(13, .bold)).foregroundStyle(Palette.muted)
    }
}
