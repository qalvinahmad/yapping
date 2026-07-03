import SwiftUI

@main
struct YappingApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                #if os(macOS)
                    .frame(minWidth: 420, minHeight: 560)
                #endif
        }
        #if os(macOS)
            .windowResizability(.contentSize)
        #endif
    }
}
