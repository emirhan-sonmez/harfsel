import SwiftUI

@MainActor
struct LeaderboardScreen: View {
    let store: LeaderboardStore
    @Environment(ModerationStore.self) private var moderation
    @State private var period: LeaderboardPeriod = .day
    @State private var reportTarget: ReportTarget?
    @AppStorage("lastMode") private var lastMode = "solo"

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "KELİMELERLE ZİRVEYE")
                    Text("İyi kelimeler,\ngüzel rekabet.").font(.largeTitle.bold())
                }.frame(maxWidth: .infinity, alignment: .leading)
                Picker("Liderlik türü", selection: Binding(
                    get: { period == .trophies },
                    set: { period = $0 ? .trophies : .day }
                )) {
                    Text("Tek kişilik").tag(false)
                    Text("Yarış").tag(true)
                }
                .pickerStyle(.segmented)
                if period != .trophies {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach([LeaderboardPeriod.day, .week, .all]) { value in
                                Button { period = value } label: {
                                    Text(value.title).font(.subheadline.bold()).padding(.horizontal, 14)
                                        .frame(minHeight: 44)
                                        .background(period == value ? Palette.iris.opacity(0.18) : Color.primary.opacity(0.04), in: Capsule())
                                }
                                .accessibilityAddTraits(period == value ? .isSelected : [])
                            }
                        }
                    }.scrollIndicators(.hidden).accessibilityLabel("Liderlik dönemi")
                }
                if let position = store.board?.me {
                    Surface {
                        HStack {
                            Image(systemName: "person.crop.circle").font(.title).foregroundStyle(Palette.iris)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Senin sıran").font(.subheadline).foregroundStyle(Color.secondary)
                                Text("#\(position.rank)").font(.title.bold())
                            }
                            Spacer()
                            ScoreCounter(value: position.score)
                                .accessibilityLabel("\(position.score) \(period == .trophies ? "kupa" : "puan")")
                        }
                    }
                }
                if let message = store.boardMessage {
                    Label(message, systemImage: store.offline ? "wifi.slash" : "info.circle")
                        .font(.footnote).foregroundStyle(Color.secondary)
                    Button("Yeniden dene") { Task { await store.load(period) } }.frame(minHeight: 44)
                }
                if store.loading { ProgressView("Liste yükleniyor") }
                if let board = store.board {
                    if board.entries.isEmpty {
                        ContentUnavailableView("İlk adım senden", systemImage: "flag.checkered", description: Text("Henüz bir puan yok. Oyna ve listede yerini al."))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(board.entries) { entry in row(entry) }
                        }
                    }
                }
                Text(period == .trophies ? "Kupalar, tamamlanan yarışların ardından güncellenir." : "Puanlar oyun kaydı doğrulandıktan sonra listelenir.")
                    .font(.caption).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Liderlik")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if lastMode == "match" && period != .trophies { period = .trophies } }
        .task(id: period) { await store.load(period) }
        .refreshable { await store.load(period) }
        .playerReportDialog(target: $reportTarget)
    }

    private func row(_ entry: LeaderboardEntry) -> some View {
        let isSelf = moderation.isSelf(playerId: entry.playerId) ||
            (entry.playerId != nil && entry.playerId == store.board?.selfPlayerId)
        let blocked = !isSelf && (moderation.isBlocked(playerId: entry.playerId) || store.blockedNames.contains(entry.nickname))
        let displayName = blocked ? ModerationStore.blockedDisplayName : String(entry.nickname.prefix(16))
        let cosmetics = blocked ? nil : entry.cosmetics
        let target = ReportTarget(playerId: entry.playerId, nickname: entry.nickname, context: "leaderboard", matchId: nil)
        return Surface {
            HStack(spacing: 12) {
                Text(String(format: "%02d", entry.rank)).font(.title3.bold()).monospacedDigit()
                    .foregroundStyle(entry.rank <= 3 ? Palette.iris : Color.secondary).frame(width: 38)
                PlayerAvatar(nickname: displayName, cosmetics: cosmetics, size: 28)
                PlayerName(nickname: displayName, cosmetics: cosmetics)
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Text(entry.score.trFormatted).font(.headline).monospacedDigit()
                    .accessibilityLabel("\(entry.score) \(period == .trophies ? "kupa" : "puan")")
                if !isSelf {
                    Menu {
                        PlayerModerationActions(target: target) { reportTarget = $0 }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                    }
                    .disabled(moderation.reporting || store.demo)
                    .accessibilityLabel("\(displayName) için bildir veya engelle")
                }
            }
        }
        .contextMenu {
            if !isSelf && !store.demo {
                PlayerModerationActions(target: target) { reportTarget = $0 }
            }
        }
    }
}
