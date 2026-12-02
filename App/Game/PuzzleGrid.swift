import SwiftUI
import HarfselKit

@MainActor
struct PuzzleGrid: View {
    let game: GameController
    let puzzle: WordPuzzleState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<GameConfig.standard.maxAttempts, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<puzzle.length, id: \.self) { column in
                        tile(row: row, column: column)
                            .onTapGesture {
                                if row == puzzle.rows.count { game.select(column) }
                            }
                    }
                }
                .keyframeAnimator(initialValue: CGFloat.zero, trigger: game.invalidTrigger) { content, offset in
                    content.offset(x: row == (game.shakingRow ?? puzzle.rows.count) && !reduceMotion ? offset : 0)
                } keyframes: { _ in
                    LinearKeyframe(-8, duration: 0.06)
                    LinearKeyframe(8, duration: 0.08)
                    LinearKeyframe(-5, duration: 0.08)
                    LinearKeyframe(0, duration: 0.08)
                }
            }
        }
    }

    private func tile(row: Int, column: Int) -> some View {
        let evaluated = row < puzzle.rows.count ? puzzle.rows[row] : nil
        let active = row == puzzle.rows.count && game.completedPuzzle == nil
        let letter: Character? = evaluated?.letters[column] ?? (active && game.input.indices.contains(column) ? game.input[column] : nil)
        let state = evaluated?.states[column]
        return LetterTile(letter: letter, state: state,
                          isHint: active && !game.typedPositions.contains(column) && letter != nil,
                          selected: active && game.cursor == column, index: column, animated: !game.demo)
            .accessibilityHint(active ? "Dokunarak bu harfi değiştirebilirsin." : "")
            .accessibilityAction(named: "Bu harfi seç") { if active { game.select(column) } }
    }
}
