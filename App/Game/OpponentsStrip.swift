import SwiftUI

@MainActor
struct OpponentsStrip: View {
    let store: MatchmakingStore
    let game: GameController
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme

    private var wide: Bool { sizeClass == .regular }
    private var opponents: [MatchPlayer] {
        Array((store.match?.players ?? []).filter { $0.slot != store.match?.you }.prefix(2))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(opponents) { player in
                card(player)
            }
            if game.hasStarted && !game.finished {
                ReactionPicker(store: store).frame(width: 32).padding(.top, 14)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 12).padding(.vertical, 4)
        .frame(maxWidth: 1000).frame(maxWidth: .infinity)
        .background(cosmetics.backgroundColors(scheme)[0])
        .overlay(alignment: .topTrailing) {
            if store.message != nil, game.hasStarted {
                Image(systemName: "wifi.exclamationmark")
                    .font(.caption2).foregroundStyle(Color.secondary)
                    .accessibilityLabel(store.message ?? "Rakip bilgileri güncellenemedi")
            }
        }
    }

    private func card(_ player: MatchPlayer) -> some View {
        let progress = store.players.first { $0.slot == player.slot }
        let board = progress?.board
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                PlayerAvatar(nickname: player.nickname, cosmetics: progress?.cosmetics ?? player.cosmetics, size: 14)
                PlayerName(nickname: player.nickname, cosmetics: progress?.cosmetics ?? player.cosmetics)
                    .font(.caption.bold()).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(liveRank(player)).")
                    .font(.caption2.bold()).monospacedDigit()
                    .padding(.horizontal, 4)
                    .background(Palette.iris.opacity(0.16), in: Capsule())
            }
            Text("\(score(player).trFormatted) kasa")
                .font(.caption2).monospacedDigit().foregroundStyle(Color.secondary).lineLimit(1)
            if let board {
                OpponentMiniBoard(board: board, wide: wide, animated: !game.demo)
            } else {
                Text(progress?.finished == true ? "Tamamladı" : "Yeni kelime bekleniyor")
                    .font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                    .frame(height: wide ? 78 : 32, alignment: .topLeading)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(player, progress: progress))
        .overlay(alignment: .top) {
            ReactionBubbleView(bubble: store.reactions.last { $0.value.slot == player.slot }, nickname: player.nickname)
                .offset(y: -24)
        }
    }

    private func accessibilityLabel(_ player: MatchPlayer, progress: PlayerProgress?) -> String {
        let activity: String
        if let board = progress?.board {
            activity = "\(board.lock ? "kilit kelime, " : "")\(board.rows.count) tahmin, \(board.typing > 0 ? "yazıyor" : "düşünüyor")"
        } else { activity = progress?.finished == true ? "tamamladı" : "yeni kelime bekleniyor" }
        return "\(player.nickname): \(activity), canlı sıra \(liveRank(player)), kasa \(score(player))"
    }

    private func score(_ player: MatchPlayer) -> Int {
        if player.slot == store.match?.you { return game.forfeited ? 0 : game.state.kasa }
        guard let progress = store.players.first(where: { $0.slot == player.slot }) else { return 0 }
        return progress.finished ? progress.score ?? progress.kasa : progress.kasa
    }

    private func liveRank(_ player: MatchPlayer) -> Int {
        1 + (store.match?.players ?? []).filter { score($0) > score(player) }.count
    }
}
