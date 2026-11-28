import SwiftUI
import MapKit

struct CreateCommunityView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind: CommunityKind = .neighborhood
    @State private var details = ""
    @State private var radius = 1.5

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    label("Name")
                    TextField("e.g. Milbertshofen Neighbors", text: $name).fieldStyle()
                    label("Type")
                    Picker("Type", selection: $kind) { ForEach(CommunityKind.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    label("Description")
                    TextField("What is this community about?", text: $details, axis: .vertical).lineLimit(3...5).fieldStyle()
                    label("Radius: \(String(format: "%.1f", radius)) km")
                    Slider(value: $radius, in: 0.5...10, step: 0.5).tint(Palette.primary)
                    PrimaryButton(title: "Create community", symbol: "plus.circle.fill") {
                        store.createCommunity(name: name.isEmpty ? "New community" : name, kind: kind, details: details, radiusKm: radius)
                        dismiss()
                    }
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Palette.cream)
            .navigationTitle("New community").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func label(_ t: String) -> some View {
        Text(t).font(.app(13, .bold)).foregroundStyle(Palette.muted)
    }
}
