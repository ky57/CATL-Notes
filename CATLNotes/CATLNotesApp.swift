import SwiftUI

@main
struct CATLNotesApp: App {
    @State private var model = AppModel()

    init() {
        Brand.applyChrome()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Brand.blue)
        }
    }
}
