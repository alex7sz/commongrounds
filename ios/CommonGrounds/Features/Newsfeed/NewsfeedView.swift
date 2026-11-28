import SwiftUI

struct NewsfeedView: View {
    @Environment(Store.self) private var store
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScreenFrame {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        SectionTitle(title: "News from \(store.scopeTitle)")
                        if store.feedPosts.isEmpty {
                            EmptyState(symbol: "camera.macro", title: "Nothing posted yet",
                                       message: "Once an event is completed and posted, photos and impact show up here.")
                        }
                        ForEach(store.feedPosts) { PostCard(eventID: $0.id) }
                    }
                    .padding(.vertical, 14)
                }
            }
            .navigationDestination(for: String.self) { EventDetailView(eventID: $0) }
        }
    }
}

struct PostCard: View {
    @Environment(Store.self) private var store
    let eventID: String
    @State private var page = 0

    var body: some View {
        if let e = store.event(eventID) {
            VStack(alignment: .leading, spacing: 10) {
                header(e)
                gallery(e)
                ReactionBar(eventID: e.id)
                if !e.caption.isEmpty {
                    Text(e.caption).font(.app(15)).foregroundStyle(Palette.ink.opacity(0.85)).lineSpacing(2).lineLimit(2)
                }
            }
            .padding(12)
            .card()
            .padding(.horizontal, 16)
        }
    }

    private func header(_ e: Event) -> some View {
        let c = store.community(e.communityID)
        return NavigationLink(value: e.id) {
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
        .buttonStyle(.plain)
    }

    private func gallery(_ e: Event) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                TabView(selection: $page) {
                    ForEach(Array(e.photos.enumerated()), id: \.element.id) { i, p in
                        PhotoTileView(tile: p).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
            }
            .overlay(alignment: .topLeading) {
                if !e.impact.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "leaf.fill").font(.system(size: 11, weight: .bold))
                        Text(e.impact).font(.app(13, .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(10)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
