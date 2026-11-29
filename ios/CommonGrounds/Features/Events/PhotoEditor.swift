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
            Text("Pictures · the first one is the cover").font(.app(13, .bold)).foregroundStyle(Palette.ink)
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
            Text("Use the arrows to change the order, the cross removes a picture. Saved when you save or post.")
                .font(.app(12)).foregroundStyle(Palette.muted)
        }
        .onChange(of: picked) { loadPicked() }
    }

    private func keptPhoto(_ i: Int, _ tile: PhotoTile) -> some View {
        VStack(spacing: 6) {
            PhotoTileView(tile: tile).frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    Button { withAnimation { kept.removeAll { $0.id == tile.id } } } label: { cross }
                        .accessibilityLabel("Remove picture")
                }
                .overlay(alignment: .bottomLeading) { if i == 0 { coverBadge } }
            HStack(spacing: 18) {
                Button { move(i, by: -1) } label: { Image(systemName: "arrow.left") }.disabled(i == 0)
                    .accessibilityLabel("Move picture earlier")
                Button { move(i, by: 1) } label: { Image(systemName: "arrow.right") }.disabled(i == kept.count - 1)
                    .accessibilityLabel("Move picture later")
            }
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.primary)
        }
    }

    /// New pictures come after the current ones; the first of them is the cover only when there are no current ones.
    private func newPhoto(_ i: Int, _ image: UIImage) -> some View {
        VStack(spacing: 6) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: Radius.compact, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    Button { images.remove(at: i) } label: { cross }.accessibilityLabel("Remove picture")
                }
                .overlay(alignment: .bottomLeading) { if kept.isEmpty && i == 0 { coverBadge } }
            Text("New").font(.app(12, .semibold)).foregroundStyle(Palette.muted)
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

    private func move(_ i: Int, by delta: Int) {
        let j = i + delta
        guard kept.indices.contains(j) else { return }
        withAnimation { kept.swapAt(i, j) }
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
