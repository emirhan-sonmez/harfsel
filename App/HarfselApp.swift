import SwiftUI
import HarfselKit

@main
struct HarfselApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Harfsel \(HarfselKit.version)")
        }
    }
}
