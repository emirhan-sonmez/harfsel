import SwiftUI

@main
@MainActor
struct HarfselApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(Palette.iris)
                .fontDesign(.rounded)
                .environment(\.locale, Locale(identifier: "tr_TR"))
                .onChange(of: scenePhase) { _, phase in
                    model.sceneChanged(phase)
                }
        }
    }
}
