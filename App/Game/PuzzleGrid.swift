import SwiftUI
import Pow
import HarfselKit

@MainActor
struct PuzzleGrid: View {
    let game: GameController
    let puzzle: WordPuzzleState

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
                .modifier(GameChangeEffect(effect: .shake, value: game.invalidTrigger,
                                           enabled: !game.demo && row == (game.shakingRow ?? puzzle.rows.count)))
                .modifier(GameChangeEffect(effect: .shine(duration: 0.4).delay(0.12), value: game.successTrigger,
                                           enabled: !game.demo && row < puzzle.rows.count
                                               && puzzle.rows[row].states.allSatisfy { $0 == .correct }))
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
                          selected: active && game.cursor == column, index: column, animated: !game.demo,
                          solved: evaluated?.states.allSatisfy { $0 == .correct } == true)
            .accessibilityHint(active ? "Dokunarak bu harfi değiştirebilirsin." : "")
            .accessibilityAction(named: "Bu harfi seç") { if active { game.select(column) } }
    }
}
