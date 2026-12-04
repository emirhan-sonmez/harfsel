import SwiftUI

@MainActor
struct MatchResultScreen: View {
    let game: GameController
    let model: AppModel
    @State private var displayedTrophies = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var store: MatchmakingStore { model.multiplayer }
    private var reward: MatchReward? { store.result?.state == .final ? store.result?.you : nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: reward?.rank == 1 ? "trophy.fill" : "flag.checkered")
                    .font(.system(size: 60, weight: .light)).foregroundStyle(Palette.saffron).padding(.top, 16)
                Eyebrow(text: store.result?.state == .final ? "YARIŞ TAMAMLANDI" : "SONUÇLAR BEKLENİYOR")
                Text(reward?.rank == 1 ? "Zirve senin!" : "Her kelime bir adım.")
                    .font(.largeTitle.bold()).multilineTextAlignment(.center)
                if game.forfeited {
                    Text("Yarıştan ayrıldığın veya en az 30 saniye arka planda kaldığın için puanın 0.")
                        .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if let result = store.result, !result.standings.isEmpty {
                    MatchPodium(standings: result.standings, you: store.match?.you, forfeited: game.forfeited)
                    if result.state == .pending {
                        Text("Geçici sıralama · Diğer oyuncular bekleniyor")
                            .font(.caption).foregroundStyle(Color.secondary)
                    }
                } else {
                    Surface {
                        VStack(spacing: 12) {
                            Text("Senin puanın").font(.subheadline).foregroundStyle(Color.secondary)
                            ScoreCounter(value: game.score, large: true)
                        }.frame(maxWidth: .infinity)
                    }
                }
                if let reward {
                    Surface {
                        VStack(spacing: 18) {
                            HStack(alignment: .firstTextBaseline) {
                                Label("Kupa", systemImage: "trophy.fill").foregroundStyle(Palette.saffron)
                                Spacer(minLength: 4)
                                ScoreCounter(value: displayedTrophies)
                            }
                            Text("\(signed(reward.trophiesDelta)) kupa · \(signed(reward.coinsDelta)) sikke")
                                .font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel("Kupa değişimi \(signed(reward.trophiesDelta)), kazanılan sikke \(reward.coinsDelta)")
                            Label("Toplam \(reward.coins.trFormatted) sikke", systemImage: "circle.circle.fill")
                                .font(.subheadline).foregroundStyle(Color.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Divider()
                            LeagueProgressView(trophies: reward.trophies, leagueName: reward.league)
                        }
                    }
                }
                if store.submitting || store.resultPolling {
                    ProgressView(store.submitting ? "Oyun kaydın gönderiliyor" : "Yarışın tamamlanması bekleniyor")
                }
                if let message = store.finishMessage {
                    Text(message).font(.footnote).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if let message = store.message {
                    Text(message).font(.footnote).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if !store.submitting, store.pending.contains(where: { $0.id == store.match?.matchId }) {
                    Button("Oyun kaydını yeniden gönder") { store.retryFinishes() }.frame(minHeight: 44)
                }
                if !store.resultPolling, store.result?.state != .final, !store.submitting, !store.demo {
                    Button("Sonucu yeniden kontrol et") { store.pollResult() }.frame(minHeight: 44)
                }
                RaceButton(model: model, title: "Yeniden yarış")
                    .disabled(store.submitting)
                Button("Ana sayfa", action: model.home).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(.bordered)
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .overlay { CelebrationEffect(trigger: reward?.rank == 1 ? 1 : 0, large: true) }
        .task(id: reward?.trophies) {
            guard let reward else { return }
            if game.demo || reduceMotion { displayedTrophies = reward.trophies; return }
            displayedTrophies = max(0, reward.trophies - reward.trophiesDelta)
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            withAnimation(.easeOut(duration: 1)) { displayedTrophies = reward.trophies }
        }
    }

    private func signed(_ value: Int) -> String { value >= 0 ? "+\(value)" : "−\(-value)" }
}

@MainActor
struct MatchPodium: View {
    let standings: [MatchStanding]
    let you: Int?
    let forfeited: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var ordered: [MatchStanding] {
        standings.sorted { left, right in
            let order = [2: 0, 1: 1, 3: 2]
            return (order[left.rank] ?? 3) < (order[right.rank] ?? 3)
        }
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 14) {
                    ForEach(standings.sorted { $0.rank < $1.rank }) { player in column(player) }
                }
            } else {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(ordered) { player in column(player) }
                }
            }
        }.accessibilityElement(children: .contain).accessibilityLabel("Yarış sıralaması")
    }

    private func column(_ player: MatchStanding) -> some View {
        let score = forfeited && player.slot == you ? 0 : player.score
        return VStack(spacing: 10) {
            Image(systemName: player.rank == 1 ? "crown.fill" : "medal.fill")
                .font(.title).foregroundStyle(player.rank == 1 ? Palette.saffron : Palette.iris)
            PlayerAvatar(nickname: player.nickname, cosmetics: player.cosmetics, size: 42)
            PlayerName(nickname: player.nickname, cosmetics: player.cosmetics).font(.subheadline.bold()).multilineTextAlignment(.center)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Text(player.slot == you ? "Sen" : " ").font(.caption).foregroundStyle(Palette.iris)
            Text(score.trFormatted).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text("\(player.rank)")
                .font(.largeTitle.bold()).foregroundStyle(player.rank == 1 ? Palette.saffron : Palette.iris)
                .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 48 : player.rank == 1 ? 110 : player.rank == 2 ? 80 : 60)
                .background(Palette.iris.opacity(player.slot == you ? 0.18 : 0.08), in: UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.rank). \(player.nickname)\(player.slot == you ? ", sen" : ""), \(score) puan")
    }
}
