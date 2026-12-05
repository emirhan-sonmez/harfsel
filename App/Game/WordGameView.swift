import SwiftUI
import HarfselKit

@MainActor
struct WordGameView: View {
    let game: GameController
    let puzzle: WordPuzzleState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            let compact = game.isMatch && geometry.size.width < 600 && geometry.size.height < 650
            ScrollView {
                VStack(spacing: compact ? 8 : 20) {
                    GameHeader(game: game)
                    if game.visibleState.isFinal { FinalLadder(state: game.state) }
                    if geometry.size.width > 850 {
                        HStack(alignment: .center, spacing: 44) {
                            grid.frame(maxWidth: 350)
                            VStack(spacing: 24) { feedback; keyboard; footer }
                                .frame(maxWidth: 620)
                        }
                    } else {
                        grid.frame(maxWidth: gridWidth(height: geometry.size.height))
                            .frame(maxWidth: .infinity)
                        feedback
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, compact ? 8 : 16)
                .frame(maxWidth: geometry.size.width > 850 ? 1080 : 660)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if geometry.size.width <= 850 {
                    VStack(spacing: 10) { keyboard; footer }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: 660).frame(maxWidth: .infinity)
                        .background(cosmetics.backgroundColors(scheme)[0])
                }
            }
        }
    }

    private func gridWidth(height: CGFloat) -> CGFloat {
        if game.isMatch, height < 650 {
            let availableHeight = max(158, height - 366)
            let width = (availableHeight - 32) * CGFloat(puzzle.length) / 5 + CGFloat(puzzle.length - 1) * 8
            return min(300, width)
        }
        let availableHeight = max(180, height - (game.visibleState.isFinal ? 480 : 370))
        let width = (availableHeight - 32) * CGFloat(puzzle.length) / 5 + CGFloat(puzzle.length - 1) * 8
        return min(360, max(190, width))
    }

    private var grid: some View {
        PuzzleGrid(game: game, puzzle: puzzle).id(puzzle.wordStartMs)
            .overlay {
                if let answer = game.missedAnswer { MissedAnswerBanner(answer: answer) }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.3), value: game.missedAnswer)
    }

    private var feedback: some View {
        Text(game.message)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.secondary)
            .multilineTextAlignment(.center)
            .frame(minHeight: 24)
            .accessibilityLabel(game.message)
    }

    private var keyboard: some View {
        TurkishKeyboard(states: Evaluator.keyboardStates(rows: puzzle.rows), enabled: game.acceptsInput,
                        type: game.type, submit: game.submit, delete: game.delete)
    }

    private var footer: some View {
        HStack {
            Label("Kasa", systemImage: "tray.full").foregroundStyle(Color.secondary)
            ScoreCounter(value: game.state.kasa)
            Spacer()
            if case .stage3 = game.state.phase {
                Button { game.send(.skip) } label: {
                    Label("Pas · −5 sn", systemImage: "forward.end").font(.subheadline.bold()).padding(.vertical, 12)
                }.disabled(!game.acceptsInput)
            } else {
                Text("\(max(0, puzzle.attemptsLeft)) hak").font(.subheadline).foregroundStyle(Color.secondary)
            }
        }
    }
}
