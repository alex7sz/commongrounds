import SwiftUI

struct CommunitiesView: View {
    @Environment(AuthStore.self) private var auth
    @State private var communities: [NearbyCommunity] = []
    @State private var errorMessage: String?
    @State private var showCreate = false

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(communities) { community in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(community.name).font(.headline)
                            Text(String(format: "%.1f km away, %d members", community.distanceKm, community.memberCount))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Join") { Task { await join(community) } }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Communities")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCreate = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Create community")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Sign out") { auth.signOut() }
                }
            }
            .sheet(isPresented: $showCreate) {
                CreateCommunityView { await load() }
            }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        let loc = AppConfig.defaultLocation
        do {
            communities = try await auth.api.request(
                "/communities/nearby?lat=\(loc.lat)&lon=\(loc.lon)&max_km=\(AppConfig.nearbyMaxKm)")
            errorMessage = nil
        } catch {
            errorMessage = "Could not load communities."
        }
    }

    private func join(_ community: NearbyCommunity) async {
        do {
            let _: EmptyResponse = try await auth.api.request("/communities/\(community.id)/join", method: "POST")
            await load()
        } catch {
            errorMessage = "Could not join community."
        }
    }
}

struct CreateCommunityView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    var onCreated: () async -> Void

    @State private var name = ""
    @State private var details = ""
    @State private var lat = AppConfig.defaultLocation.lat
    @State private var lon = AppConfig.defaultLocation.lon
    @State private var radius = 1000
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Description", text: $details)
                TextField("Latitude", value: $lat, format: .number)
                TextField("Longitude", value: $lon, format: .number)
                Stepper("Radius: \(radius) m", value: $radius, in: 100...100_000, step: 100)
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("New community")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }.disabled(name.isEmpty)
                }
            }
        }
    }

    private func create() async {
        let body = CommunityCreate(name: name, description: details.isEmpty ? nil : details,
                                   lat: lat, lon: lon, radiusM: radius)
        do {
            let _: CreatedCommunity = try await auth.api.request("/communities", method: "POST", body: body)
            await onCreated()
            dismiss()
        } catch {
            errorMessage = "Could not create community."
        }
    }
}
