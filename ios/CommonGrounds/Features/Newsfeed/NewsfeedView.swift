import SwiftUI

struct NewsfeedView: View {
    @Environment(Store.self) private var store
    @State private var path: [String] = []
    @State private var scrolling = false
    @State private var posting: Event?

    /// Your finished events that are not in the feed yet.
    private var postable: [Event] {
        store.events.filter { $0.organizerID == store.meID && $0.status == .completed && !$0.posted }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScreenFrame {
                ZStack(alignment: .bottomTrailing) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            if store.feedPosts.isEmpty {
                                EmptyState(symbol: "camera.macro", title: "Nothing posted yet",
                                           message: "Once an event is completed and posted, photos and impact show up here.")
                            }
                            ForEach(store.feedPosts) { e in
                                PostCard(eventID: e.id) { path.append(e.id) }
                            }
                        }
                        .padding(.top, 14).padding(.bottom, 80)
                        .trackScrollOffset()
                    }
                    FABMenu(label: "Post news", hidden: scrolling) {
                        if postable.isEmpty {
                            Text("No finished events to post yet")
                            Button("Go to my events", systemImage: "calendar") { store.tab = .events }
                        } else {
                            Section("Post news about") {
                                ForEach(postable) { e in
                                    Button(e.title, systemImage: e.type.symbol) { posting = e }
                                }
                            }
                        }
                    }
                }
                .onScrollActivity($scrolling)
            }
            .navigationDestination(for: String.self) { EventDetailView(eventID: $0) }
            .sheet(item: $posting) { PostEventSheet(event: $0) }
        }
    }
}

struct PostCard: View {
    @Environment(Store.self) private var store
    let eventID: String
    /// Opens the detail page. A tap anywhere on the card does this; only the reaction buttons react on their own.
    let onOpen: () -> Void
    @State private var page = 0

    var body: some View {
        if let e = store.event(eventID) {
            VStack(alignment: .leading, spacing: 10) {
                header(e)
                gallery(e)
                ReactionBar(eventID: e.id)
                if !e.caption.isEmpty {
                    Text(e.caption).font(.app(15)).foregroundStyle(Palette.ink.opacity(0.85)).lineSpacing(2).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .onTapGesture(perform: onOpen)
            .card()
            .padding(.horizontal, 16)
        }
    }

    private func header(_ e: Event) -> some View {
        let c = store.community(e.communityID)
        return Group {
            VStack(alignment: .leading, spacing: 4) {
                Text(e.title)
                    .font(.app(22, .bold)).tracking(-0.4).foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(c?.name ?? "").font(.app(13, .semibold)).foregroundStyle(Palette.primary)
                    Text("·").foregroundStyle(Palette.muted)
                    Text(e.postedAt?.ago ?? "").font(.app(13)).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func gallery(_ e: Event) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                TabView(selection: $page) {
                    ForEach(Array(e.photos.enumerated()), id: \.element.id) { i, p in
                        PhotoTileView(tile: p).contentShape(Rectangle()).onTapGesture(perform: onOpen).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
    }
}

struct ReactionBar: View {
    @Environment(Store.self) private var store
    let eventID: String

    var body: some View {
        if let e = store.event(eventID) {
            HStack(spacing: 8) {
                ForEach(Reaction.allCases) { r in
                    let mine = e.myReactions.contains(r)
                    let count = e.reactions[r, default: 0]
                    Button { withAnimation(.snappy) { store.toggleReaction(e.id, r) } } label: {
                        HStack(spacing: 6) {
                            Text(r.rawValue).font(.system(size: 17))
                            Text("\(count)").font(.app(14, .semibold)).foregroundStyle(mine ? Palette.primary : Palette.ink)
                                .contentTransition(.numericText())
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(mine ? Palette.primary.opacity(0.12) : Palette.sand, in: Capsule())
                        .overlay(Capsule().stroke(mine ? Palette.primary : Color.clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
    }
}
