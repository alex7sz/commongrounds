import SwiftUI

/// The community page: what it is, what is going on, and the actions for this community.
/// Works pushed onto a navigation stack and inside the stack of a sheet; it has no stack of its own.
struct CommunityDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let communityID: String
    @State private var members: [CommunityMember]?
    @State private var showManage = false

    private var joined: Bool { store.isJoined(communityID) }
    /// The group chat of this community, if the user is in it.
    private var chatID: String? {
        store.chats.first { $0.kind == .community && $0.communityID == communityID && $0.memberIDs.contains(store.meID) }?.id
    }

    var body: some View {
        if let community = store.community(communityID) {
            let content = store.pageContent(for: communityID)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header(community)
                    VStack(alignment: .leading, spacing: 12) {
                        Pill(text: community.kind.rawValue, symbol: community.symbol, tint: community.tint)
                        Text(community.name).font(.app(26, .heavy)).foregroundStyle(Palette.ink)
                        Label("\(community.members) members · \(community.distanceKm.formatted(.number.precision(.fractionLength(1)))) km",
                              systemImage: "person.2.fill")
                            .font(.app(13, .semibold)).foregroundStyle(Palette.muted)
                        actions(community)

                        if !community.details.isEmpty {
                            section("About") {
                                Text(community.details).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
                            }
                        }
                        if !community.impact.isEmpty {
                            section("Our impact") {
                                Text(community.impact).font(.app(16)).foregroundStyle(Palette.ink).lineSpacing(4)
                            }
                        }
                        if !content.upcomingEvents.isEmpty {
                            section("Upcoming events") {
                                ForEach(content.upcomingEvents) { event in
                                    NavigationLink { EventDetailView(eventID: event.id) } label: { eventRow(event) }
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                        if !content.wanted.isEmpty {
                            section("Wanted") {
                                ForEach(content.wanted) { request in
                                    NavigationLink { WantedDetailView(wantedID: request.id) } label: {
                                        postRow(request.title, request.category.rawValue, request.category.symbol)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if !content.offers.isEmpty {
                            section("Offered") {
                                ForEach(content.offers) { offer in
                                    NavigationLink { OfferDetailView(itemID: offer.id) } label: {
                                        postRow(offer.title, offer.category.rawValue, offer.category.symbol)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        section("Area") {
                            CommunityMap(community: community, rings: store.rings(for: community))
                        }
                        membersSection(community)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 28)
            }
            .background(Palette.cream)
            .navigationTitle(community.name)
            .navigationBarTitleDisplayMode(.inline)
            .task(id: joined) {
                members = nil
                if joined { members = await store.members(of: communityID) }
            }
            .sheet(isPresented: $showManage) { ManageCommunityView(communityID: communityID) }
            .alert("You're the only admin", isPresented: Binding(
                get: { store.leaveBlockedID == communityID }, set: { if !$0 { store.leaveBlockedID = nil } })) {
                if community.members <= 1 { Button("Delete community", role: .destructive) { store.deleteCommunity(communityID) } }
                Button("OK", role: .cancel) {}
            } message: {
                Text(community.members <= 1
                     ? "Nobody else is in “\(community.name)”, so you can't leave it. Delete it instead."
                     : "Make another member admin first (Profile → Manage → Members), then you can leave “\(community.name)”.")
            }
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }

    private func header(_ community: Community) -> some View {
        ZStack {
            if let name = community.imageName {
                FilledImage(name: name)
            } else {
                LinearGradient(colors: [community.tint, community.tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: community.symbol).font(.system(size: 76, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private func actions(_ community: Community) -> some View {
        HStack(spacing: 10) {
            if joined {
                if let chatID {
                    PrimaryButton(title: "Chat", symbol: "bubble.left.and.bubble.right.fill") { store.openChat(chatID) }
                }
                PrimaryButton(title: "Leave", filled: false) { store.toggleCommunity(communityID) }
                if community.isAdmin {
                    PrimaryButton(title: "Manage", symbol: "gearshape.fill", filled: false) { showManage = true }
                }
            } else {
                PrimaryButton(title: "Join") { store.toggleCommunity(communityID) }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.app(18, .bold)).foregroundStyle(Palette.ink)
            content()
        }
        .padding(.top, 6)
    }

    private func eventRow(_ event: Event) -> some View {
        HStack(spacing: 10) {
            Image(systemName: event.type.symbol).foregroundStyle(event.type.gradient.0)
                .frame(width: 32, height: 32).background(event.type.gradient.0.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.app(14, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                Text(event.date.dayLabel).font(.app(12)).foregroundStyle(Palette.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .padding(10).card(radius: 14)
    }

    private func postRow(_ title: String, _ category: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.primary)
                .frame(width: 32, height: 32).background(Palette.primary.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(14, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                Text(category).font(.app(12)).foregroundStyle(Palette.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .padding(10).card(radius: 14)
    }

    @ViewBuilder private func membersSection(_ community: Community) -> some View {
        if joined {
            section("Members") {
                HStack(spacing: -8) {
                    ForEach((members ?? []).prefix(5)) { m in
                        AvatarView(user: store.user(m.id).name == "Neighbor" ? User(id: m.id, name: m.name, tintIndex: Store.tintIndex(m.id)) : store.user(m.id), size: 36)
                            .overlay(Circle().stroke(Palette.cream, lineWidth: 2))
                    }
                    if let members, members.count > 5 {
                        Text("+\(members.count - 5)").font(.app(12, .bold)).foregroundStyle(Palette.muted)
                            .padding(.leading, 16)
                    }
                    if members == nil { ProgressView() }
                    Spacer()
                    NavigationLink { MembersView(communityID: communityID) } label: {
                        Text("See all").font(.app(14, .semibold)).foregroundStyle(Palette.primary)
                    }
                }
            }
        } else {
            Text("Join to see who's in").font(.app(13)).foregroundStyle(Palette.muted)
        }
    }
}
