import SwiftUI

@MainActor
struct OpponentsStrip: View {
    let store: MatchmakingStore
    let game: GameController
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.colorScheme) private var scheme
    @Environment(ModerationStore.self) private var moderation
    @State private var reportTarget: ReportTarget?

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
        .playerReportDialog(target: $reportTarget)
    }

    private func card(_ player: MatchPlayer) -> some View {
        let progress = store.players.first { $0.slot == player.slot }
        let board = progress?.board
        let blocked = moderation.isBlocked(playerId: player.playerId)
        let displayName = blocked ? ModerationStore.blockedDisplayName : player.nickname
        let playerCosmetics = blocked ? nil : (progress?.cosmetics ?? player.cosmetics)
        let target = ReportTarget(playerId: player.playerId, nickname: player.nickname, context: "match", matchId: store.match?.matchId)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                HStack(spacing: 4) {
                    PlayerAvatar(nickname: displayName, cosmetics: playerCosmetics, size: 14)
                    PlayerName(nickname: displayName, cosmetics: playerCosmetics)
                        .font(.caption.bold()).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(liveRank(player)).")
                        .font(.caption2.bold()).monospacedDigit()
                        .padding(.horizontal, 4)
                        .background(Palette.iris.opacity(0.16), in: Capsule())
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel(player, displayName: displayName, progress: progress))
                Menu {
                    PlayerModerationActions(target: target) { reportTarget = $0 }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption2)
                        .foregroundStyle(Color.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                }
                .disabled(moderation.reporting || game.demo)
                .accessibilityLabel("\(displayName) için bildir veya engelle")
            }
            Text("\(score(player).trFormatted) kasa")
                .font(.caption2).monospacedDigit().foregroundStyle(Color.secondary).lineLimit(1)
                .accessibilityHidden(true)
            if let board {
                OpponentMiniBoard(board: board, wide: wide, animated: !game.demo)
                    .accessibilityHidden(true)
            } else {
                Text(progress?.finished == true ? "Tamamladı" : "Yeni kelime bekleniyor")
                    .font(.caption2).foregroundStyle(Color.secondary).lineLimit(1)
                    .frame(height: wide ? 78 : 32, alignment: .topLeading)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Palette.surface(scheme), in: RoundedRectangle(cornerRadius: 12))
        .contextMenu {
            if !game.demo {
                PlayerModerationActions(target: target) { reportTarget = $0 }
            }
        }
        .overlay(alignment: .top) {
            if !blocked {
                ReactionBubbleView(bubble: store.reactions.last { $0.value.slot == player.slot }, nickname: displayName)
                    .offset(y: -24)
            }
        }
    }

    private func accessibilityLabel(_ player: MatchPlayer, displayName: String, progress: PlayerProgress?) -> String {
        let activity: String
        if let board = progress?.board {
            activity = "\(board.lock ? "kilit kelime, " : "")\(board.rows.count) tahmin, \(board.typing > 0 ? "yazıyor" : "düşünüyor")"
        } else { activity = progress?.finished == true ? "tamamladı" : "yeni kelime bekleniyor" }
        return "\(displayName): \(activity), canlı sıra \(liveRank(player)), kasa \(score(player))"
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
