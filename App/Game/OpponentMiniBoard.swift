import SwiftUI
import HarfselKit

@MainActor
struct OpponentMiniBoard: View {
    let board: LiveBoard
    let wide: Bool
    let animated: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var length: Int { min(12, max(1, board.len)) }
    private var rows: [String] { board.lock ? [] : Array(board.rows.prefix(5)) }
    private var hasActiveRow: Bool {
        board.lock || (rows.count < 5 && rows.last != String(repeating: "c", count: length))
    }
    private var rowCount: Int { rows.count + (hasActiveRow ? 1 : 0) }
    private var visibleRows: Range<Int> { max(0, rowCount - (wide ? 5 : 3))..<rowCount }
    private var tileSize: CGFloat { wide ? 14 : 9.5 }

    var body: some View {
        VStack(alignment: .leading, spacing: wide ? 2 : 1.5) {
            ForEach(visibleRows, id: \.self) { row in
                let states = row < rows.count ? Array(rows[row].prefix(length)) : []
                HStack(spacing: wide ? 2 : 1.5) {
                    ForEach(0..<length, id: \.self) { column in
                        OpponentMiniTile(state: column < states.count ? states[column] : nil,
                                         typing: row == rows.count && column < min(length, max(0, board.typing)),
                                         index: column, animated: animated)
                            .frame(width: tileSize, height: tileSize)
                    }
                }
            }
        }
        .frame(height: wide ? 78 : 32, alignment: .topLeading)
        .animation(reduceMotion || !animated ? nil : .easeOut(duration: 0.18), value: board.typing)
        .accessibilityHidden(true)
    }
}

@MainActor
private struct OpponentMiniTile: View {
    let state: Character?
    let typing: Bool
    let index: Int
    let animated: Bool
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("colourBlind") private var colourBlind = false
    @State private var angle = 0.0
    @State private var showingState = false

    private var fill: Color {
        if showingState || !animated || reduceMotion {
            switch state {
            case "c": return cosmetics.tileFill(.correct, scheme: scheme, accessible: colourBlind)
            case "p": return cosmetics.tileFill(.present, scheme: scheme, accessible: colourBlind)
            case "a": return cosmetics.tileFill(.absent, scheme: scheme, accessible: colourBlind)
            case "x": return Palette.invalid(scheme)
            default: break
            }
        }
        return typing ? Palette.iris : Color.primary.opacity(0.09)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(fill)
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0))
            .task(id: state) {
                angle = 0
                showingState = false
                guard state != nil else { return }
                guard animated && !reduceMotion else { showingState = true; return }
                do {
                    try await Task.sleep(for: .milliseconds(index * 35))
                    withAnimation(.easeIn(duration: 0.1)) { angle = 90 }
                    try await Task.sleep(for: .milliseconds(100))
                    showingState = true
                    angle = -90
                    withAnimation(.easeOut(duration: 0.14)) { angle = 0 }
                } catch {
                    showingState = true
                    angle = 0
                }
            }
    }
}
