import SwiftUI
import CoreLocation

// Creating, editing, deleting communities and managing their members (admins only).
// Live mode talks to the backend; mock mode (email preview) changes the local data.

struct CommunityLocation {
    var latitude: Double
    var longitude: Double
    var radiusM: Int
    /// Exterior rings of the outline (city / neighborhood), nil for a pin or a circle.
    var outline: [[CLLocationCoordinate2D]]?
}

struct CommunityMember: Identifiable, Hashable {
    let id: String
    var name: String
    var isAdmin: Bool
}

extension Store {
    /// An existing community that is "the same" as a new one: same type and name within 25 km, or (city and
    /// neighborhood) a center within 500 m. Same rules as the backend, which has the final say.
    func similarCommunity(name: String, kind: CommunityKind, center: CLLocationCoordinate2D?, excluding id: String? = nil) -> Community? {
        func fold(_ t: String) -> String {
            t.trimmingCharacters(in: .whitespaces).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        }
        let wanted = fold(name)
        let point = center.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        return communities.first { c in
            guard c.kind == kind, c.id != id else { return false }
            let meters = point?.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude))
            if !wanted.isEmpty, fold(c.name) == wanted, (meters ?? 0) <= 25_000 { return true }
            return kind != .interest && (meters ?? .infinity) <= 500
        }
    }

    func createCommunity(name: String, kind: CommunityKind, details: String, location: CommunityLocation) {
        if isLive {
            let body = CommunityCreateBody(name: name, description: details.isEmpty ? nil : details, kind: kind.apiValue,
                                           lat: location.latitude, lon: location.longitude, radiusM: location.radiusM,
                                           boundary: location.outline.map { GeoJSONShape(coordinates: $0) })
            perform("\(name) created") { let _: APICommunity = try await $0.request("/communities", method: "POST", body: body) }
            return
        }
        let id = "c-" + UUID().uuidString.prefix(6)
        communities.append(Community(id: id, name: name, kind: kind, symbol: kind.symbol,
                                     tint: Palette.avatarTints.randomElement()!, details: details, members: 1,
                                     latitude: location.latitude, longitude: location.longitude,
                                     radiusMeters: Double(location.radiusM), distanceKm: 0.2,
                                     impact: "Just started 🌱", isAdmin: true))
        if let outline = location.outline { boundaries[id] = outline }
        joined.append(id)
        show("\(name) created")
    }

    /// `location == nil` leaves the location unchanged (seeded communities).
    func updateCommunity(_ id: String, name: String, details: String, location: CommunityLocation?) {
        if isLive {
            let server = serverID(community: id)
            let body = CommunityPatchBody(
                name: name, description: details.isEmpty ? nil : details,
                location: location.map { ($0.latitude, $0.longitude, $0.radiusM, $0.outline.map { GeoJSONShape(coordinates: $0) }) })
            perform("Saved") { let _: APICommunity = try await $0.request("/communities/\(server)", method: "PATCH", body: body) }
            return
        }
        guard let i = communities.firstIndex(where: { $0.id == id }) else { return }
        communities[i].name = name
        communities[i].details = details
        if let location {
            communities[i].latitude = location.latitude
            communities[i].longitude = location.longitude
            communities[i].radiusMeters = Double(location.radiusM)
            boundaries[id] = location.outline
        }
        show("Saved")
    }

    func deleteCommunity(_ id: String) {
        let name = community(id)?.name ?? "Community"
        if isLive {
            let server = serverID(community: id)
            selected.remove(id)
            perform("\(name) deleted") { try await $0.send("/communities/\(server)", method: "DELETE") }
            return
        }
        communities.removeAll { $0.id == id }
        joined.removeAll { $0 == id }
        selected.remove(id)
        boundaries[id] = nil
        show("\(name) deleted")
    }

    // MARK: Members

    /// nil = could not load (an error toast was shown).
    func members(of id: String) async -> [CommunityMember]? {
        guard let api else {
            let others = users.filter { $0.id != meID }.prefix(5).map { CommunityMember(id: $0.id, name: $0.name, isAdmin: false) }
            return [CommunityMember(id: meID, name: me.name, isAdmin: true)] + others
        }
        do {
            let rows: [APIMember] = try await api.request("/communities/\(serverID(community: id))/members")
            return rows.map { CommunityMember(id: $0.userId, name: $0.name, isAdmin: $0.role == "admin") }
        } catch {
            handle(error)
            return nil
        }
    }

    @discardableResult
    func setAdmin(_ makeAdmin: Bool, user: String, in id: String) async -> Bool {
        guard let api else { return true }
        do {
            try await api.send("/communities/\(serverID(community: id))/members/\(user)", method: "PATCH",
                               body: MemberRoleBody(role: makeAdmin ? "admin" : "member"))
            await refresh()
            return true
        } catch {
            handle(error)
            return false
        }
    }

    @discardableResult
    func removeMember(_ user: String, from id: String) async -> Bool {
        guard let api else { return true }
        do {
            try await api.send("/communities/\(serverID(community: id))/members/\(user)", method: "DELETE")
            await refresh()
            return true
        } catch {
            handle(error)
            return false
        }
    }
}
