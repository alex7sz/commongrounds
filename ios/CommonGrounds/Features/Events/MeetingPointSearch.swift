import MapKit
import Observation

/// Suggests places for an event's meeting point while the organizer types, and resolves a pick to a map point.
/// (Street-level search through MapKit; `PlaceSearch` is for whole city and neighborhood outlines.)
@MainActor
@Observable
final class MeetingPointSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    /// `near`: bias the results towards the community's area.
    func update(query: String, near: CLLocationCoordinate2D?) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { suggestions = []; return }
        if let near {
            completer.region = MKCoordinateRegion(center: near, latitudinalMeters: 30_000, longitudinalMeters: 30_000)
        }
        completer.queryFragment = trimmed
    }

    func clear() { suggestions = []; completer.queryFragment = "" }

    /// The title of the pick plus its subtitle, e.g. "Flaucher, Munich", and where it is on the map.
    func resolve(_ completion: MKLocalSearchCompletion) async -> (name: String, coordinate: CLLocationCoordinate2D)? {
        let request = MKLocalSearch.Request(completion: completion)
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return nil }
        let name = completion.subtitle.isEmpty ? completion.title : "\(completion.title), \(completion.subtitle)"
        return (name, item.placemark.coordinate)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = Array(completer.results.prefix(4))
        Task { @MainActor in self.suggestions = results }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in self.suggestions = [] }
    }
}
