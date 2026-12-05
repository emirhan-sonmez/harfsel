import SwiftUI
import HarfselKit

@MainActor
struct ResultScreen: View {
    let game: GameController
    let model: AppModel
    @AppStorage("nickname") private var nickname = ""
    @Environment(\.cosmetics) private var cosmetics
    @State private var showNickname = false
    @State private var shareImage: Image?
    @State private var submitting = false
    @State private var recordTrigger = 0
    @State private var preparedResult = false
    @AppStorage("haptics") private var haptics = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                MilestoneSymbol(symbol: game.isNewRecord ? "crown.fill" : game.forfeited ? "moon.zzz" : "sparkles",
                                size: 54, enabled: game.isNewRecord && !game.demo).padding(.top, 12)
                if game.isNewRecord { Text("Yeni rekor!").font(.headline).foregroundStyle(Palette.mint) }
                Eyebrow(text: game.forfeited ? "OYUN SONA ERDİ" : "KELİMELERİN İZ BIRAKTI")
                Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                VStack(spacing: 4) {
                    ScoreCounter(value: game.score, large: true, animateOnAppear: !game.demo)
                    Text("TOPLAM PUAN").font(.caption.weight(.bold)).tracking(3).foregroundStyle(Color.secondary)
                }
                if game.forfeited {
                    Text("Oyundan ayrıldığın veya 30 saniyeden uzun süre arka planda kaldığın için bu oyun sona erdi.")
                        .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if let coins = model.leaderboard.coinsEarned[game.id] {
                    Label("+\(coins) sikke kazandın", systemImage: "circle.circle.fill")
                        .font(.headline).foregroundStyle(Palette.saffron)
                }
                if !game.forfeited, case .wordFailed(let answer) = game.state.lastFeedback {
                    Text("Son kelime: \(TurkishText.display(answer))")
                        .font(.subheadline).foregroundStyle(Color.secondary)
                }
                Surface {
                    VStack(spacing: 14) {
                        HStack { Label("En iyi puanın", systemImage: "crown"); Spacer(); Text(max(game.score, model.stats.value.bestScore).trFormatted).bold() }
                        Divider()
                        ForEach(0..<3, id: \.self) { index in
                            HStack { Text("Etap \(index + 1)").foregroundStyle(Color.secondary); Spacer(); Text(game.state.stageScores[index].trFormatted).monospacedDigit() }
                        }
                    }
                }
                VStack(spacing: 12) {
                    Button("Tekrar oyna", action: model.play).buttonStyle(PrimaryButtonStyle())
                    if let shareImage {
                        ShareLink(item: shareImage, preview: SharePreview("Harfsel · \(game.score) puan", image: shareImage)) {
                            Label("Sonucunu paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.bordered)
                    }
                    if !game.forfeited {
                        if submitted {
                            Label("Liderliğe gönderildi", systemImage: "checkmark.circle").font(.subheadline).foregroundStyle(Color.secondary)
                        } else if submitting {
                            ProgressView("Liderliğe gönderiliyor")
                        } else {
                        Button {
                            if needsNicknameChange || NicknamePolicy().error(for: nickname) != nil { showNickname = true }
                            else { submit() }
                        } label: {
                            Label(submitButtonTitle, systemImage: needsNicknameChange ? "pencil" : "chart.bar.xaxis")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .disabled(game.demo)
                        }
                        Text("Takma adın ve puanın herkese açık liderlik listesinde görünür.")
                            .font(.caption).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                        Link("Gizlilik politikası", destination: AppLinks.privacy).font(.caption).padding(4)
                    }
                }
                if let message = submissionStatus?.message {
                    Text(message).font(.footnote).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if let error = model.stats.saveError { Text(error).font(.footnote).foregroundStyle(Color.secondary) }
                Button("Ana sayfa", action: model.home).frame(minHeight: 44)
            }.padding(24).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .overlay { CelebrationEffect(trigger: recordTrigger, large: true, enabled: !showNickname) }
        .sensoryFeedback(.success, trigger: recordTrigger) { _, _ in haptics && !game.demo }
        .task(id: canCelebrateRecord) {
            guard canCelebrateRecord, recordTrigger == 0 else { return }
            recordTrigger = 1
            game.sounds.play(.stagePass)
        }
        .sheet(isPresented: $showNickname) {
            NicknameSheet(initial: nickname) { value in nickname = value; showNickname = false; submit() }
        }
        .task {
            defer { preparedResult = true }
            guard !game.forfeited, !game.demo, !submitted, submissionStatus == nil else { return }
            if NicknamePolicy().error(for: nickname) != nil { showNickname = true } else { submit() }
        }
        .task(id: cosmetics) {
            let renderer = ImageRenderer(content: ShareCard(score: game.score).environment(\.cosmetics, cosmetics))
            renderer.scale = 2
            if let image = renderer.uiImage { shareImage = Image(uiImage: image) }
        }
    }

    private var canCelebrateRecord: Bool {
        preparedResult && game.isNewRecord && !game.demo && !showNickname && scenePhase == .active
    }

    private var submitted: Bool { model.leaderboard.submittedIDs.contains(game.id) }
    private var submissionStatus: RunSubmissionStatus? { model.leaderboard.submissionStatus(for: game.id) }
    private var needsNicknameChange: Bool { submissionStatus?.needsNicknameChange == true }
    private var submitButtonTitle: String {
        if submitted { return "Puanın gönderildi" }
        if needsNicknameChange { return "Takma adı değiştir ve gönder" }
        return submissionStatus == nil ? "Liderliğe gönder" : "Yeniden gönder"
    }
    private var title: String {
        if game.forfeited { return "Yeni bir oyunda görüşürüz." }
        if case .finished(.eliminated) = game.state.phase { return "Bir sonraki kelimede görüşürüz." }
        if game.state.phase == .finished(.superWon) { return "Süper bir final!" }
        return "İşte senin skorun."
    }

    private func submit() {
        guard !submitting, !game.forfeited, !game.demo else { return }
        submitting = true
        Task { @MainActor in
            await model.leaderboard.submit(id: game.id, nickname: nickname, log: game.log)
            await model.multiplayer.refreshProfile()
            submitting = false
        }
    }
}
