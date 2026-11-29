import SwiftUI

/// Tap a name or picture of another person to open their profile. Your own picture opens your own profile.
private struct OpensProfile: ViewModifier {
    @Environment(Store.self) private var store
    let userID: String
    @State private var show = false

    func body(content: Content) -> some View {
        if userID.isEmpty {
            content
        } else {
            content
                .contentShape(Rectangle())
                .onTapGesture {
                    if userID == store.meID { withAnimation(.snappy(duration: 0.3)) { store.showProfile = true } } else { show = true }
                }
                .fullScreenCover(isPresented: $show) { ProfileView(viewing: userID) }
        }
    }
}

extension View {
    /// Makes this view open the profile of `userID` when tapped.
    func opensProfile(_ userID: String) -> some View { modifier(OpensProfile(userID: userID)) }
}
