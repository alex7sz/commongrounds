import SwiftUI

/// Community pages that are currently on screen. The only-admin alert is shown by the page when there is one,
/// otherwise by the screen that started the leave, so a refused leave never raises two alerts.
@MainActor @Observable
final class OpenCommunityPages {
    static let shared = OpenCommunityPages()
    private(set) var ids: [String] = []
    /// Bumped to close every sheet that shows a community page or lists communities (the page's Chat button).
    private(set) var closeAllToken = 0
    func closeAll() { closeAllToken += 1 }
    func appeared(_ id: String) { ids.append(id) }
    func disappeared(_ id: String) { if let i = ids.lastIndex(of: id) { ids.remove(at: i) } }
}

extension View {
    /// "You're the only admin" alert for a refused leave (409). `owner` = the community page this
    /// modifier sits on, or nil on a list screen, which steps aside while that community's page is open.
    func leaveBlockedAlert(owner: String? = nil) -> some View { modifier(LeaveBlockedAlert(owner: owner)) }
}

private struct LeaveBlockedAlert: ViewModifier {
    @Environment(Store.self) private var store
    let owner: String?
    private var pages: OpenCommunityPages { .shared }

    private var blocked: Community? {
        guard let id = store.leaveBlockedID else { return nil }
        if let owner { return owner == id ? store.community(id) : nil }
        return pages.ids.contains(id) ? nil : store.community(id)
    }

    func body(content: Content) -> some View {
        content.alert("You're the only admin", isPresented: Binding(
            get: { blocked != nil }, set: { if !$0 { store.leaveBlockedID = nil } }),
                      presenting: blocked) { c in
            if c.members <= 1 { Button("Delete community", role: .destructive) { store.deleteCommunity(c.id) } }
            Button("OK", role: .cancel) {}
        } message: { c in
            Text(c.members <= 1
                 ? "Nobody else is in “\(c.name)”, so you can't leave it. Delete it instead."
                 : "Make another member admin first (Profile → Manage → Members), then you can leave “\(c.name)”.")
        }
    }
}
