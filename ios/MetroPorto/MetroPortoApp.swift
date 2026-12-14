import SwiftUI

@main
struct MetroPortoApp: App {
    @StateObject private var store = Store()
    @StateObject private var location = LocationHelper()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(location)
                .tint(Color(hex: "#E4002B"))
        }
    }
}
