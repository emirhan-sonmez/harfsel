import SwiftUI

@MainActor
struct TileTexture: View {
    let theme: String

    var body: some View {
        Canvas { context, size in
            if theme == "tiles.paper" {
                for index in 0..<70 {
                    let x = Double((index * 37) % 101) / 101 * size.width
                    let y = Double((index * 61) % 103) / 103 * size.height
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.black.opacity(0.1)))
                }
            }
            if theme == "tiles.wood" || theme == "tiles.marble" {
                for index in 0..<7 {
                    let y = size.height * Double(index) / 7
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addCurve(to: CGPoint(x: size.width, y: y + size.height * 0.13),
                                  control1: CGPoint(x: size.width * 0.3, y: y - 10),
                                  control2: CGPoint(x: size.width * 0.7, y: y + 15))
                    context.stroke(path, with: .color(.black.opacity(theme == "tiles.wood" ? 0.12 : 0.09)),
                                   lineWidth: theme == "tiles.wood" ? 1 : 2)
                }
            }
        }
        .overlay {
            if theme == "tiles.wood" || theme == "tiles.marble" {
                LinearGradient(colors: [.white.opacity(0.2), .clear, .black.opacity(0.07)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
