import SwiftUI
import HarfselKit

@MainActor
struct GameScreen: View {
    let game: GameController
    let model: AppModel
    @State private var confirmExit = false
    @State private var raceCuePlayed = false
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var keyboardFocused: Bool
    @AppStorage("haptics") private var haptics = true

    var body: some View {
        Group {
            if game.finished && game.completedPuzzle == nil {
                if game.isMatch { MatchResultScreen(game: game, model: model) }
                else { ResultScreen(game: game, model: model) }
            } else if let puzzle = game.visiblePuzzle {
                WordGameView(game: game, puzzle: puzzle)
            } else {
                switch game.state.phase {
                case .lock: LockWordView(game: game)
                case .stageResult(let stage, let passed): StageTransitionView(game: game, stage: stage, passed: passed)
                case .finalChoice, .superOffer: finalBackdrop
                default: ProgressView("Oyun hazırlanıyor")
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if game.isMatch, !game.finished {
                OpponentsStrip(store: model.multiplayer, game: game)
            }
        }
        .overlay {
            CelebrationEffect(trigger: game.successTrigger, large: game.largeCelebration,
                              duration: game.completedPuzzle == nil ? 1.2 : 0.55,
                              enabled: !choiceBinding.wrappedValue && !(game.finished && game.completedPuzzle == nil),
                              scope: String(describing: game.visibleState.phase))
        }
        .background { AppBackground() }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .navigationTitle(game.finished ? "Sonuç" : "Harfsel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    if game.finished || game.demo { model.home() } else { confirmExit = true }
                } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                .accessibilityLabel("Ana sayfaya dön")
            }
        }
        .alert("Oyundan çıkmak istediğine emin misin?", isPresented: $confirmExit) {
            Button("Kal", role: .cancel) {}
            Button("Çık", role: .destructive) { model.home() }
        } message: {
            Text(game.isMatch ? "Bu yarıştaki puanın 0 olur. Kupa değişimi yarış bittiğinde hesaplanır." : "Bu oyun sona erer ve puanı liderliğe gönderilmez.")
        }
        .sheet(isPresented: choiceBinding) {
            FinalChoiceView(game: game)
                .presentationDetents([.height(590), .large])
                .interactiveDismissDisabled()
        }
        .focusable(!game.demo && !game.finished)
        .focusEffectDisabled()
        .focused($keyboardFocused)
        .onAppear { keyboardFocused = !game.demo }
        .onChange(of: game.state.phase) { _, _ in keyboardFocused = !game.demo && !game.finished }
        .onKeyPress(.return) {
            if case .stageResult = game.state.phase, game.completedPuzzle == nil {
                game.send(.continue)
                return .handled
            }
            guard game.acceptsInput else { return .ignored }
            game.submit()
            return .handled
        }
        .onKeyPress(.delete) {
            guard game.acceptsInput else { return .ignored }
            game.delete()
            return .handled
        }
        .onKeyPress(characters: .letters) { press in
            guard game.acceptsInput, press.modifiers.intersection([.command, .control]).isEmpty else { return .ignored }
            game.type(press.characters)
            return .handled
        }
        .task(id: raceWon) {
            guard raceWon, !raceCuePlayed, !game.demo else { return }
            raceCuePlayed = true
            game.sounds.play(.stagePass)
        }
        .sensoryFeedback(.success, trigger: raceCuePlayed) { _, _ in haptics && !game.demo }
        .sensoryFeedback(.error, trigger: game.invalidTrigger) { _, _ in haptics && !game.demo }
        .sensoryFeedback(.success, trigger: game.successTrigger) { _, _ in haptics && !game.demo }
        .sensoryFeedback(.selection, trigger: game.lockRevealTrigger) { _, _ in haptics && !game.demo }
        .sensoryFeedback(.selection, trigger: game.keyTrigger) { _, _ in haptics && !game.demo }
    }

    private var raceWon: Bool {
        scenePhase == .active && game.isMatch && game.finished && !game.forfeited && model.multiplayer.result?.state == .final
            && model.multiplayer.result?.you?.rank == 1
    }

    private var choiceBinding: Binding<Bool> {
        Binding(get: {
            guard game.completedPuzzle == nil, !game.forfeited else { return false }
            switch game.state.phase {
            case .finalChoice, .superOffer: return true
            default: return false
            }
        }, set: { _ in })
    }

    private var finalBackdrop: some View {
        ScrollView {
            VStack(spacing: 32) {
                GameHeader(game: game)
                Image(systemName: "sparkles").font(.system(size: 72)).foregroundStyle(Palette.iris).padding(.top, 24)
                Text("Bir adım daha yukarı.").font(.largeTitle.bold()).multilineTextAlignment(.center)
                FinalLadder(state: game.state)
                Text("Kasa").foregroundStyle(Color.secondary)
                ScoreCounter(value: game.state.kasa, large: true)
            }.padding(24).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }
    }
}
