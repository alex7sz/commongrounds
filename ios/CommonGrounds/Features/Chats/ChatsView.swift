import SwiftUI

struct ChatsView: View {
    @Environment(Store.self) private var store

    @State private var query = ""

    private var chats: [Chat] {
        store.chats.filter { c in
            query.isEmpty || c.title.localizedCaseInsensitiveContains(query) || c.kind.rawValue.localizedCaseInsensitiveContains(query)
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
                        SearchBar(placeholder: "Search chats", text: $query).padding(.bottom, 4)
                        if chats.isEmpty {
                            EmptyState(symbol: "bubble.left.and.bubble.right", title: "No chats yet",
                                       message: "Join an event, offer help or claim an item to start a conversation.")
                        }
                        ForEach(chats) { c in
                            NavigationLink(value: c.id) { row(c) }.buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationDestination(for: String.self) { ChatView(chatID: $0) }
        }
    }

    private func row(_ c: Chat) -> some View {
        HStack(spacing: 12) {
            Image(systemName: c.symbol).font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 52, height: 52).background(c.tint.gradient, in: Circle())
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
                Pill(text: c.kind.rawValue, tint: c.tint)
            }
        }
        .padding(12).card()
    }

    private func preview(_ c: Chat) -> String {
        guard let m = c.messages.last else { return "Say hello 👋" }
        return (m.senderID == store.meID ? "You: " : store.user(m.senderID).firstName + ": ") + m.text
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
                                AvatarStack(users: c.memberIDs.map { store.user($0) }, size: 26, maxShown: 5)
                                Text("\(c.memberIDs.count) members").font(.app(12)).foregroundStyle(Palette.muted)
                            }
                            .padding(.vertical, 8)
                            ForEach(c.messages) { m in bubble(m).id(m.id) }
                        }
                        .padding(.horizontal, 14).padding(.bottom, 8)
                    }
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

    private func bubble(_ m: Message) -> some View {
        let mine = m.senderID == store.meID
        return HStack(alignment: .bottom, spacing: 8) {
            if mine { Spacer(minLength: 50) } else { AvatarView(user: store.user(m.senderID), size: 28) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
                if !mine { Text(store.user(m.senderID).firstName).font(.app(11, .semibold)).foregroundStyle(Palette.muted) }
                Text(m.text).font(.app(16))
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .foregroundStyle(mine ? Palette.onPrimary : Palette.ink)
                    .background(mine ? Palette.primary : Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(mine ? 0 : 0.05), radius: 4, y: 1)
                Text(m.date.timeLabel).font(.app(10)).foregroundStyle(Palette.muted)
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
