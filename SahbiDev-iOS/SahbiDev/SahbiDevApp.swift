import SwiftUI

@main
struct SahbiDevApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    // sahbi://auth/confirmed — forward to the web bundle.
                    NotificationCenter.default.post(name: .sahbiDeepLink, object: url)
                }
        }
    }
}

extension Notification.Name {
    static let sahbiDeepLink = Notification.Name("sahbiDeepLink")
}
