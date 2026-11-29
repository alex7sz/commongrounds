import SwiftUI

/// Tap a community name, pill or card to open its page. The page is shown in a sheet with its own close button.
private struct OpensCommunity: ViewModifier {
    @Environment(\.dismiss) private var dismissHost
    let communityID: String
    @State private var show = false
    private var pages: OpenCommunityPages { .shared }

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture { show = true }
            .sheet(isPresented: $show) {
                NavigationStack {
                    CommunityDetailView(communityID: communityID)
                        .toolbar { CloseToolbarButton { show = false } }
                }
            }
            // The page's Chat button asks every sheet around it to close, so the chat tab is actually visible.
            .onChange(of: pages.closeAllToken) { show = false; dismissHost() }
    }
}

extension View {
    /// Makes this view open the page of community `id` when tapped. A nil or empty id leaves the view as it is.
    @ViewBuilder func opensCommunity(_ id: String?) -> some View {
        if let id, !id.isEmpty { modifier(OpensCommunity(communityID: id)) } else { self }
    }
}
