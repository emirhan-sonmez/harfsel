import SwiftUI

@MainActor
struct OpponentsStrip: View {
    let store: MatchmakingStore
    let game: GameController
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 5) {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) { chips }
                }
            } else { HStack(alignment: .top, spacing: 8) { chips } }
            if let message = store.message, game.hasStarted {
                Text(message).font(.caption2).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: 1000).frame(maxWidth: .infinity)
        .background(Palette.background(scheme))
    }

    private var chips: some View {
        ForEach(store.match?.players ?? []) { player in
            let progress = snapshot(player)
            let rank = liveRank(player)
            let isYou = player.slot == store.match?.you
            VStack(alignment: .leading, spacing: 4) {
                Text("\(rank). \(player.nickname)").font(.caption.bold()).lineLimit(1)
                Text(isYou ? "Sen · Etap \(progress.stage)" : "Etap \(progress.stage)")
                    .font(.caption2).foregroundStyle(Color.secondary)
                Text("\(progress.kasa.trFormatted) kasa").font(.caption.bold()).monospacedDigit().lineLimit(1)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(isYou ? Palette.iris.opacity(0.14) : Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isYou ? Palette.iris : Color.primary.opacity(0.06)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(player.nickname)\(isYou ? ", sen" : ""), canlı sıra \(rank), etap \(progress.stage), kasa \(progress.kasa)")
        }
    }

    private func snapshot(_ player: MatchPlayer) -> (stage: Int, kasa: Int) {
        if player.slot == store.match?.you { return (game.state.stageNumber ?? 3, game.forfeited ? 0 : game.state.kasa) }
        guard let progress = store.players.first(where: { $0.slot == player.slot }) else { return (1, 0) }
        return (progress.stage, progress.finished ? progress.score ?? progress.kasa : progress.kasa)
    }

    private func liveRank(_ player: MatchPlayer) -> Int {
        let score = snapshot(player).kasa
        return 1 + (store.match?.players ?? []).filter { snapshot($0).kasa > score }.count
    }
}
