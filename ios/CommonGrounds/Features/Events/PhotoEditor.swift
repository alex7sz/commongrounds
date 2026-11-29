import SwiftUI
import PhotosUI

/// Change the pictures of an event, request or offer: add new ones, remove, and move them (the first one is the cover).
/// Nothing is saved here; the screen that owns `kept` and `images` hands them to `Store.updateEventPhotos`.
struct PhotoEditor: View {
    @Binding var kept: [PhotoTile]
    @Binding var images: [UIImage]
    @State private var picked: [PhotosPickerItem] = []

    private let maxNew = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Photos").font(.app(13, .bold)).foregroundStyle(Palette.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(kept.enumerated()), id: \.element.id) { i, tile in keptPhoto(i, tile) }
                    ForEach(Array(images.enumerated()), id: \.offset) { i, image in newPhoto(i, image) }
                    if images.count < maxNew {
                        PhotosPicker(selection: $picked, maxSelectionCount: maxNew - images.count, matching: .images) {
                            VStack(spacing: 6) {
                                Image(systemName: "camera.fill").font(.system(size: 22))
                                Text("Add photos").font(.app(13, .semibold)).multilineTextAlignment(.center)
                            }
                            .foregroundStyle(Palette.primary).frame(width: 96, height: 96)
                            .background(Palette.sand, in: RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onChange(of: picked) { loadPicked() }
    }

    /// Hold a picture and drag it onto another one to change the order, like on Instagram.
    private func keptPhoto(_ i: Int, _ tile: PhotoTile) -> some View {
        PhotoTileView(tile: tile).frame(width: 96, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button { withAnimation { kept.removeAll { $0.id == tile.id } } } label: { cross }
                    .accessibilityLabel("Remove picture")
            }
            .overlay(alignment: .bottomLeading) { if i == 0 { coverBadge } }
            .draggable("k:" + tile.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first, id.hasPrefix("k:"),
                      let from = kept.firstIndex(where: { "k:" + $0.id.uuidString == id }) else { return false }
                withAnimation { kept.move(fromOffsets: IndexSet(integer: from), toOffset: from < i ? i + 1 : i) }
                return true
            }
    }

    /// New pictures come after the current ones; the first of them is the cover only when there are no current ones.
    private func newPhoto(_ i: Int, _ image: UIImage) -> some View {
        Image(uiImage: image).resizable().scaledToFill().frame(width: 96, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button { images.remove(at: i) } label: { cross }.accessibilityLabel("Remove picture")
            }
            .overlay(alignment: .bottomLeading) { if kept.isEmpty && i == 0 { coverBadge } }
            .draggable("n:\(i)")
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first, id.hasPrefix("n:"), let from = Int(id.dropFirst(2)), images.indices.contains(from) else { return false }
                withAnimation { images.move(fromOffsets: IndexSet(integer: from), toOffset: from < i ? i + 1 : i) }
                return true
            }
    }

    private var cross: some View {
        Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
            .foregroundStyle(.white, .black.opacity(0.6)).padding(4)
    }

    private var coverBadge: some View {
        Text("Cover").font(.app(11, .bold)).foregroundStyle(.white)
            .padding(.horizontal, 7).padding(.vertical, 3).background(Palette.primary, in: Capsule()).padding(5)
    }

    private func loadPicked() {
        guard !picked.isEmpty else { return }
        let items = picked
        picked = []
        Task {
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
            }
        }
    }
}
