import SwiftUI

private enum ChatFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case community = "Communities"
    case event = "Events"
    case exchange = "Exchange"
    case direct = "Direct"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .all: return "bubble.left.and.bubble.right.fill"
        case .community: return "person.3.fill"
        case .event: return "calendar"
        case .exchange: return "arrow.left.arrow.right"
        case .direct: return "person.fill"
        }
    }

    func matches(_ chat: Chat) -> Bool {
        switch self {
        case .all: return true
        case .community: return chat.kind == .community
        case .event: return chat.kind == .event
        case .exchange: return chat.kind == .wanted || chat.kind == .offered
        case .direct: return chat.kind == .direct
        }
    }
}

struct ChatsView: View {
    @Environment(Store.self) private var store

    @State private var query = ""
    @State private var filter: ChatFilter = .all
    @State private var showNewMessage = false

    private var chats: [Chat] {
        store.chats.filter { c in
            filter.matches(c) && (query.isEmpty || c.title.localizedCaseInsensitiveContains(query) || c.kind.rawValue.localizedCaseInsensitiveContains(query))
        }.filter { c in
            guard c.memberIDs.contains(store.meID) else { return false }
            if let id = c.communityID { return store.active.contains(id) }
            return true
        }
        .sorted { ($0.messages.last?.date ?? .distantPast) > ($1.messages.last?.date ?? .distantPast) }
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack(path: $store.chatPath) {
            ScreenFrame {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        HStack(alignment: .center) {
                            Text("Chats").font(.app(24, .heavy)).foregroundStyle(Palette.ink)
                            Spacer()
                            Button { showNewMessage = true } label: {
                                Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.onPrimary)
                                    .frame(width: 36, height: 36).background(Palette.primary, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("New direct message")
                        }
                        SearchBar(placeholder: "Search chats", text: $query)
                        chatFilters
                        if chats.isEmpty {
                            EmptyState(symbol: "bubble.left.and.bubble.right", title: "No chats yet",
                                       message: "Join an event, offer help or claim an item to start a conversation.")
                        }
                        ForEach(chats) { c in
                            NavigationLink(value: c.id) { row(c) }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) { store.deleteChat(c.id) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationDestination(for: String.self) { ChatView(chatID: $0) }
            .sheet(isPresented: $showNewMessage) { NewDirectMessageView() }
        }
    }

    private var chatFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ChatFilter.allCases) { option in
                    FilterChip(title: option.rawValue, symbol: option.symbol, selected: filter == option) {
                        withAnimation(.snappy(duration: 0.2)) { filter = option }
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func row(_ c: Chat) -> some View {
        HStack(spacing: 12) {
            ChatIdentityView(chat: c, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(c.title).font(.app(16, .bold)).foregroundStyle(Palette.ink).lineLimit(1)
                    Spacer()
                    Text(c.messages.last?.date.ago ?? "").font(.app(12)).foregroundStyle(Palette.muted)
                }
                HStack {
                    Text(preview(c)).font(.app(14)).foregroundStyle(c.unread > 0 ? Palette.ink : Palette.muted).lineLimit(1)
                    Spacer()
                    if c.unread > 0 {
                        Text("\(c.unread)").font(.app(12, .bold)).foregroundStyle(.white)
                            .frame(minWidth: 22, minHeight: 22).background(Palette.terracotta, in: Circle())
                    }
                }
                Pill(text: c.kind == .wanted || c.kind == .offered ? "Exchange" : c.kind.rawValue, tint: c.tint)
            }
        }
        .padding(12).card()
    }

    private func preview(_ c: Chat) -> String {
        guard let m = c.messages.last else { return "Say hello 👋" }
        return (m.senderID == store.meID ? "You: " : store.user(m.senderID).firstName + ": ") + m.text
    }
}

private struct NewDirectMessageView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var communities: [(Community, [User])] {
        store.joinedCommunities.compactMap { community in
            let ids = candidateIDs(for: community)
            let users = ids.map { store.user($0) }.sorted { $0.name < $1.name }
            return users.isEmpty ? nil : (community, users)
        }
    }

    private func candidateIDs(for community: Community) -> Set<String> {
        var ids = Set<String>()
        ids.formUnion(store.chats.filter { $0.kind == .community && $0.communityID == community.id }.flatMap(\.memberIDs))
        ids.formUnion(store.events.filter { $0.communityID == community.id }.flatMap { $0.attendeeIDs + [$0.organizerID] })
        ids.formUnion(store.wanted.filter { $0.communityID == community.id }.flatMap { [$0.requesterID] + $0.helperIDs })
        ids.formUnion(store.offers.filter { $0.communityID == community.id }.flatMap { [$0.ownerID] + $0.interestedIDs })
        ids.remove(store.meID)
        return ids
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Text("Choose someone from your communities")
                        .font(.app(15)).foregroundStyle(Palette.muted)
                        .padding(.horizontal, 16)
                    SearchBar(placeholder: "Search neighbors", text: $query)
                        .padding(.horizontal, 16)

                    if communities.isEmpty {
                        EmptyState(symbol: "person.2", title: "No neighbors to message yet",
                                   message: "Join an event or community to start a direct conversation.")
                    }

                    ForEach(communities, id: \.0.id) { community, users in
                        let visibleUsers = users.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
                        if !visibleUsers.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                CommunityAvatar(community: community, size: 28)
                                Text(community.name).font(.app(16, .bold)).foregroundStyle(Palette.ink)
                            }
                            .padding(.horizontal, 16)

                            VStack(spacing: 0) {
                                ForEach(visibleUsers) { user in
                                    Button {
                                        dismiss()
                                        store.openDirectChat(with: user.id)
                                    } label: {
                                        HStack(spacing: 12) {
                                            AvatarView(user: user, size: 42)
                                            Text(user.name).font(.app(16, .semibold)).foregroundStyle(Palette.ink)
                                            Spacer()
                                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted)
                                        }
                                        .padding(12)
                                    }
                                    .buttonStyle(.plain)
                                    if user.id != visibleUsers.last?.id { Rectangle().fill(Palette.line).frame(height: 1) }
                                }
                            }
                            .card(radius: 16)
                            .padding(.horizontal, 16)
                        }
                        }
                    }
                }
                .padding(.vertical, 18)
            }
            .background(Palette.cream)
            .navigationTitle("New message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct ChatIdentityView: View {
    @Environment(Store.self) private var store
    let chat: Chat
    let size: CGFloat

    var body: some View {
        Group {
            switch chat.kind {
            case .event:
                // Same rule as EventCover: the first uploaded photo, else the type icon.
                if let id = chat.originID, let first = store.event(id)?.photos.first {
                    PhotoTileView(tile: first)
                } else {
                    fallback
                }
            case .community:
                CommunityAvatar(community: chat.originID.flatMap { store.community($0) }, size: size)
            case .direct:
                AvatarView(user: store.user(chat.memberIDs.first { $0 != store.meID } ?? ""), size: size)
            case .wanted:
                fallback
            case .offered:
                if let id = chat.originID, let offer = store.offer(id), let name = offer.imageName {
                    FilledImage(name: name)
                } else {
                    fallback
                }
            }
        }
        .frame(width: size, height: size)
        .background(chat.tint.gradient, in: Circle())
        .clipShape(Circle())
        .overlay(Circle().stroke(Palette.surface, lineWidth: 2))
    }

    private var fallback: some View {
        Image(systemName: chat.symbol).font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(chat.tint.gradient, in: Circle())
    }
}

private struct OriginArtwork: View {
    @Environment(Store.self) private var store
    let chat: Chat
    var height: CGFloat = 88

    var body: some View {
        Group {
            // Events: same rule as EventCover (first uploaded photo, else the type icon), sized for this thumbnail.
            if chat.kind == .event, let first = chat.originID.flatMap({ store.event($0)?.photos.first }) {
                Color.clear.overlay { PhotoTileView(tile: first) }.clipped()
            } else if let name = imageName {
                FilledImage(name: name)
            } else {
                LinearGradient(colors: [chat.tint, chat.tint.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: chat.symbol).font(.system(size: 34, weight: .semibold)).foregroundStyle(.white.opacity(0.9)))
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var imageName: String? {
        switch chat.kind {
        case .community:
            return chat.originID.flatMap { store.community($0)?.imageName }
        case .offered:
            return chat.originID.flatMap { store.offer($0)?.imageName }
        case .event, .wanted, .direct:
            return nil
        }
    }
}

struct ChatView: View {
    @Environment(Store.self) private var store
    let chatID: String
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        if let c = store.chat(chatID) ?? store.draftChat(chatID) {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            HStack(spacing: 8) {
                                AvatarStack(users: c.memberIDs.map { store.user($0) }, size: 30, maxShown: 5)
                                Text("\(c.memberIDs.count) members").font(.app(15, .semibold)).foregroundStyle(Palette.ink)
                            }
                            .padding(.vertical, 8)
                            originCard(c)
                            ForEach(c.messages) { m in bubble(m).id(m.id) }
                        }
                        .padding(.horizontal, 14).padding(.bottom, 8)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: c.messages.count) {
                        if let last = c.messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                    .onAppear { if let last = c.messages.last { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
                if store.canConfirmHelp(chatID: chatID) {
                    VStack(spacing: 8) {
                        Text("\(store.user(c.helperID ?? "").firstName) offered to help. Did it work out?")
                            .font(.app(13)).foregroundStyle(Palette.muted)
                        PrimaryButton(title: "Help done", symbol: "checkmark.circle.fill") { withAnimation(.snappy) { store.confirmHelp(chatID: chatID) } }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10).background(Palette.surface)
                    .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
                }
                if store.canConfirmHandOver(chatID: chatID) {
                    VStack(spacing: 8) {
                        Text("\(store.user(c.askerID ?? "").firstName) asked for this. Did you hand it over?")
                            .font(.app(13)).foregroundStyle(Palette.muted)
                        PrimaryButton(title: "Handed over", symbol: "gift.fill") { withAnimation(.snappy) { store.confirmHandOver(chatID: chatID) } }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10).background(Palette.surface)
                    .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
                }
                if !store.typingUserIDs.isEmpty {
                    Text("Someone is typing…").font(.app(12, .semibold)).foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 4)
                }
                inputBar
            }
            .background(Palette.cream)
            .navigationTitle(c.title).navigationBarTitleDisplayMode(.inline)
            .onAppear { store.markRead(chatID) }
            .onDisappear { store.setTyping(false, in: chatID) }
        }
    }

    @ViewBuilder
    private func originCard(_ c: Chat) -> some View {
        switch c.kind {
        case .event:
            if let id = c.originID, let event = store.event(id) {
                let communityName = store.community(event.communityID)?.name ?? "Community"
                NavigationLink { EventDetailView(eventID: id) } label: {
                    originCardContent(chat: c, title: event.title, subtitle: "\(communityName) · \(event.date.dayLabel)", action: "View event")
                }.buttonStyle(.plain)
            }
        case .wanted:
            if let id = c.originID, let request = store.wanted.first(where: { $0.id == id }) {
                let communityName = store.community(request.communityID)?.name ?? "Community"
                NavigationLink { WantedDetailView(wantedID: id) } label: {
                    originCardContent(chat: c, title: request.title, subtitle: "\(communityName) · Wanted", action: "View request")
                }.buttonStyle(.plain)
            }
        case .offered:
            if let id = c.originID, let offer = store.offer(id) {
                let communityName = store.community(offer.communityID)?.name ?? "Community"
                NavigationLink { OfferDetailView(itemID: id) } label: {
                    originCardContent(chat: c, title: offer.title, subtitle: "\(communityName) · Offered", action: "View offer")
                }.buttonStyle(.plain)
            }
        case .community:
            if let id = c.originID, let community = store.community(id) {
                NavigationLink { CommunityDetailView(communityID: id) } label: {
                    originCardContent(chat: c, title: community.name, subtitle: "\(community.kind.rawValue) · \(community.members) members", action: "View community")
                }.buttonStyle(.plain)
            }
        case .direct:
            EmptyView()
        }
    }

    private func originCardContent(chat: Chat, title: String, subtitle: String, action: String) -> some View {
        HStack(spacing: 10) {
            OriginArtwork(chat: chat, height: 52)
                .frame(width: 68)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.app(17, .bold)).foregroundStyle(Palette.ink).lineLimit(2)
                Text(subtitle).font(.app(14)).foregroundStyle(Palette.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Text(action).font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.muted)
            }
        }
        .padding(10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Palette.line))
        .padding(.vertical, 4)
    }

    private func bubble(_ m: Message) -> some View {
        let mine = m.senderID == store.meID
        return HStack(alignment: .bottom, spacing: 8) {
            if mine { Spacer(minLength: 50) } else { AvatarView(user: store.user(m.senderID), size: 34).opensProfile(m.senderID) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                if !mine { Text(store.user(m.senderID).firstName).font(.app(12, .semibold)).foregroundStyle(Palette.muted) }
                Text(m.text).font(.app(17))
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .foregroundStyle(mine ? Palette.onPrimary : Palette.ink)
                    .background(mine ? Palette.primary : Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(mine ? 0 : 0.05), radius: 4, y: 1)
                Text(m.date.timeLabel).font(.app(11)).foregroundStyle(Palette.muted)
            }
            if !mine { Spacer(minLength: 50) }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Message", text: $text).focused($focused).padding(.horizontal, 14).padding(.vertical, 10)
                .background(Palette.surface, in: Capsule()).overlay(Capsule().stroke(Palette.line))
                .onChange(of: text) { _, value in store.setTyping(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, in: chatID) }
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.onPrimary)
                    .frame(width: 38, height: 38).background(text.isEmpty ? Palette.muted.opacity(0.5) : Palette.primary, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 8).background(Palette.cream)
    }

    private func send() {
        store.send(text, in: chatID)
        text = ""
    }
}
