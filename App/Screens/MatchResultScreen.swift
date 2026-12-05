import SwiftUI

@MainActor
struct MatchResultScreen: View {
    let game: GameController
    let model: AppModel
    @State private var displayedTrophies = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var store: MatchmakingStore { model.multiplayer }
    private var isFinal: Bool { store.result?.state == .final }
    private var reward: MatchReward? { isFinal ? store.result?.you : nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: reward?.rank == 1 ? "trophy.fill" : "flag.checkered")
                    .font(.system(size: 60, weight: .light)).foregroundStyle(Palette.saffron).padding(.top, 16)
                Eyebrow(text: isFinal ? "YARIŞ TAMAMLANDI" : "YARIŞIN TAMAMLANDI")
                Text(headline)
                    .font(.largeTitle.bold()).multilineTextAlignment(.center)
                if !isFinal {
                    Text("Final sonucu diğer oyuncular bitince Bildirimler'e düşecek.")
                        .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if game.forfeited {
                    Text("Yarıştan ayrıldığın veya en az 30 saniye arka planda kaldığın için puanın 0.")
                        .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if isFinal {
                    if let result = store.result, !result.standings.isEmpty {
                        MatchPodium(standings: result.standings, you: store.match?.you, forfeited: game.forfeited,
                                    matchId: store.match?.matchId, demo: store.demo)
                    }
                    if let reward {
                        MatchRewardCard(
                            trophies: reward.trophies,
                            displayedTrophies: displayedTrophies,
                            trophiesDelta: reward.trophiesDelta,
                            coinsDelta: reward.coinsDelta,
                            totalCoins: reward.coins,
                            league: reward.league
                        )
                    }
                } else {
                    finishSummary
                    Button("Ana sayfaya dön", action: model.home)
                        .buttonStyle(PrimaryButtonStyle())
                    if let result = store.result, !result.standings.isEmpty {
                        MatchPodium(standings: result.standings, you: store.match?.you, forfeited: game.forfeited,
                                    matchId: store.match?.matchId, demo: store.demo)
                        Text("Geçici sıralama · Diğer oyuncular devam ediyor")
                            .font(.caption).foregroundStyle(Color.secondary)
                    } else if !store.players.isEmpty {
                        ProvisionalStandingsCard(players: store.players, you: store.match?.you, yourScore: game.score)
                    }
                }
                if store.submitting {
                    ProgressView("Oyun kaydın gönderiliyor")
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
                if isFinal {
                    RaceButton(model: model, title: "Yeniden yarış")
                        .disabled(store.submitting)
                    Button("Ana sayfa", action: model.home).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(.bordered)
                }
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

    private var headline: String {
        if isFinal { return reward?.rank == 1 ? "Zirve senin!" : "Her kelime bir adım." }
        return game.forfeited ? "Yarış sona erdi." : "Güzel koşu!"
    }

    private var finishSummary: some View {
        Surface {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text("Senin puanın").font(.subheadline).foregroundStyle(Color.secondary)
                    ScoreCounter(value: game.score, large: true)
                }
                Divider()
                HStack(spacing: 16) {
                    VStack(spacing: 4) {
                        Text("Ulaşılan etap").font(.caption).foregroundStyle(Color.secondary)
                        Text("\(game.stageReached) / 3").font(.title3.bold()).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    Divider().frame(height: 36)
                    VStack(spacing: 4) {
                        Text("Çözülen kelime").font(.caption).foregroundStyle(Color.secondary)
                        Text(game.wordsSolved.trFormatted).font(.title3.bold()).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }.frame(maxWidth: .infinity)
        }
    }
}

@MainActor
struct ProvisionalStandingsCard: View {
    let players: [PlayerProgress]
    let you: Int?
    let yourScore: Int

    private var ordered: [PlayerProgress] {
        players.sorted { left, right in
            let leftScore = scoreFor(left)
            let rightScore = scoreFor(right)
            if leftScore != rightScore { return leftScore > rightScore }
            return left.slot < right.slot
        }
    }

    private func scoreFor(_ player: PlayerProgress) -> Int {
        if player.slot == you { return yourScore }
        return player.score ?? player.kasa
    }

    var body: some View {
        Surface {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Anlık durum").font(.headline)
                    Spacer()
                    Text("Geçici sıralama").font(.caption).foregroundStyle(Color.secondary)
                }
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, player in
                    let isYou = player.slot == you
                    let points = scoreFor(player)
                    let done = isYou || player.finished
                    HStack(spacing: 12) {
                        Text("\(index + 1).")
                            .font(.subheadline.bold()).monospacedDigit()
                            .foregroundStyle(index == 0 ? Palette.saffron : Color.secondary)
                            .frame(width: 24, alignment: .leading)
                        PlayerAvatar(nickname: player.nickname, cosmetics: player.cosmetics, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                PlayerName(nickname: player.nickname, cosmetics: player.cosmetics)
                                    .font(.subheadline.bold()).lineLimit(1)
                                if isYou {
                                    Text("Sen").font(.caption.bold()).foregroundStyle(Palette.iris)
                                }
                            }
                            Text(done ? "Bitirdi" : "Etap \(player.stage) · Devam ediyor")
                                .font(.caption).foregroundStyle(Color.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(points.trFormatted)
                            .font(.subheadline.bold()).monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(index + 1). \(player.nickname)\(isYou ? ", sen" : ""), \(points) puan, \(done ? "bitirdi" : "etap \(player.stage) devam ediyor")")
                    if index < ordered.count - 1 { Divider() }
                }
            }
        }
    }
}

@MainActor
struct MatchRewardCard: View {
    let trophies: Int
    let displayedTrophies: Int
    let trophiesDelta: Int
    let coinsDelta: Int
    let totalCoins: Int?
    let league: String

    var body: some View {
        Surface {
            VStack(spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Label("Kupa", systemImage: "trophy.fill").foregroundStyle(Palette.saffron)
                    Spacer(minLength: 4)
                    ScoreCounter(value: displayedTrophies)
                }
                Text("\(MatchResultNotification.signed(trophiesDelta)) kupa · \(MatchResultNotification.signed(coinsDelta)) sikke")
                    .font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Kupa değişimi \(MatchResultNotification.signed(trophiesDelta)), kazanılan sikke \(coinsDelta)")
                if let totalCoins {
                    Label("Toplam \(totalCoins.trFormatted) sikke", systemImage: "circle.circle.fill")
                        .font(.subheadline).foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider()
                LeagueProgressView(trophies: trophies, leagueName: league)
            }
        }
    }
}

@MainActor
struct MatchPodium: View {
    let standings: [MatchStanding]
    let you: Int?
    let forfeited: Bool
    var matchId: String? = nil
    var demo: Bool = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ModerationStore.self) private var moderation
    @State private var reportTarget: ReportTarget?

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
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Yarış sıralaması")
        .playerReportDialog(target: $reportTarget)
    }

    private func column(_ player: MatchStanding) -> some View {
        let score = forfeited && player.slot == you ? 0 : player.score
        let isSelf = player.slot == you
        let canModerate = !isSelf && player.nickname != "Silinmiş oyuncu"
        let blocked = !isSelf && moderation.isBlocked(playerId: player.playerId)
        let displayName = blocked ? ModerationStore.blockedDisplayName : player.nickname
        let cosmetics = blocked ? nil : player.cosmetics
        let target = ReportTarget(playerId: player.playerId, nickname: player.nickname, context: "match", matchId: matchId)
        return VStack(spacing: 10) {
            Image(systemName: player.rank == 1 ? "crown.fill" : "medal.fill")
                .font(.title).foregroundStyle(player.rank == 1 ? Palette.saffron : Palette.iris)
            PlayerAvatar(nickname: displayName, cosmetics: cosmetics, size: 42)
            PlayerName(nickname: displayName, cosmetics: cosmetics).font(.subheadline.bold()).multilineTextAlignment(.center)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Text(isSelf ? "Sen" : " ").font(.caption).foregroundStyle(Palette.iris)
            Text(score.trFormatted).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text("\(player.rank)")
                .font(.largeTitle.bold()).foregroundStyle(player.rank == 1 ? Palette.saffron : Palette.iris)
                .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 48 : player.rank == 1 ? 110 : player.rank == 2 ? 80 : 60)
                .background(Palette.iris.opacity(isSelf ? 0.18 : 0.08), in: UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.rank). \(displayName)\(isSelf ? ", sen" : ""), \(score) puan")
        .overlay(alignment: .topTrailing) {
            if canModerate {
                Menu {
                    PlayerModerationActions(target: target) { reportTarget = $0 }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption.bold())
                        .foregroundStyle(Color.secondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .disabled(moderation.reporting || demo)
                .accessibilityLabel("\(displayName) için bildir veya engelle")
            }
        }
        .contextMenu {
            if canModerate && !demo {
                PlayerModerationActions(target: target) { reportTarget = $0 }
            }
        }
    }
}
