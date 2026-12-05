import SwiftUI

@MainActor
struct LobbyScreen: View {
    let model: AppModel
    @Environment(ModerationStore.self) private var moderation
    @State private var reportTarget: ReportTarget?
    private var store: MatchmakingStore { model.multiplayer }

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(size: 56, weight: .light)).foregroundStyle(Palette.iris).padding(.top, 24)
                Eyebrow(text: "ÜÇ KİŞİ · AYNI KELİMELER")
                Text("Rakiplerin aranıyor.").font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text("Herkes aynı anda başlar. En yüksek kasaya ulaş, kupaları topla.")
                    .foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                VStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { index in seat(index) }
                }
                if store.joining { ProgressView("Yarışa katılıyorsun") }
                if store.ticket != nil || store.demo {
                    TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                        let seconds = store.demo ? 11 : max(0, Int(ceil((Double(store.lobby?.fillAt ?? 0) - store.serverNowMs) / 1000)))
                        VStack(spacing: 8) {
                            Text(store.lobby == nil ? "Lobi hazırlanıyor" : seconds > 0 ? "\(seconds) sn" : "Yarış hazırlanıyor")
                                .font(.title2.bold()).monospacedDigit()
                            Text("15 sn içinde rakip bulunmazsa botlar katılır.")
                                .font(.footnote).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                        }
                    }
                }
                if let message = store.message {
                    Label(message, systemImage: "info.circle")
                        .font(.subheadline).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                }
                if store.ticket == nil, !store.joining, !store.demo {
                    RaceButton(model: model, title: store.needsNickname ? "Takma adı değiştir" : "Yeniden dene",
                               forceNickname: store.needsNickname)
                }
                Button(store.leaving ? "Ayrılıyorsun…" : "Vazgeç") {
                    Task { if await store.leave() { model.home() } }
                }
                .frame(maxWidth: .infinity, minHeight: 48).buttonStyle(.bordered)
                .disabled(store.joining || store.leaving)
            }.padding(24).frame(maxWidth: 580).frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Yarış lobisi")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .playerReportDialog(target: $reportTarget)
    }

    private func seat(_ index: Int) -> some View {
        let seats = store.lobby?.seats ?? []
        let player = seats.indices.contains(index) ? seats[index] : nil
        let isSelf = player != nil && (store.lobby?.you == index || moderation.isSelf(playerId: player?.playerId))
        let blocked = player != nil && !isSelf && moderation.isBlocked(playerId: player?.playerId)
        let displayName = player.map { blocked ? ModerationStore.blockedDisplayName : $0.nickname }
        let cosmetics = blocked ? nil : player?.cosmetics
        let target = player.map {
            ReportTarget(playerId: $0.playerId, nickname: $0.nickname, context: "lobby", matchId: store.lobby?.match?.matchId)
        }
        return Surface {
            HStack(spacing: 16) {
                HStack(spacing: 16) {
                    if let displayName {
                        PlayerAvatar(nickname: displayName, cosmetics: cosmetics, size: 44)
                    } else {
                        Image(systemName: "person.crop.circle.badge.plus").font(.largeTitle).foregroundStyle(Color.secondary)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        PlayerName(nickname: displayName ?? "Oyuncu bekleniyor", cosmetics: cosmetics).font(.headline)
                        if let player {
                            Label("\(player.trophies) kupa", systemImage: "trophy.fill")
                                .font(.subheadline).foregroundStyle(Palette.saffron)
                        } else { Text("Birazdan burada").font(.subheadline).foregroundStyle(Color.secondary) }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(player.map { "\(index + 1). koltuk, \(displayName ?? $0.nickname), \($0.trophies) kupa, hazır" } ?? "\(index + 1). koltuk, oyuncu bekleniyor")
                Spacer(minLength: 0)
                if let target, !isSelf {
                    Menu {
                        PlayerModerationActions(target: target) { reportTarget = $0 }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                    }
                    .disabled(moderation.reporting || store.demo)
                    .accessibilityLabel("\(displayName ?? "") için bildir veya engelle")
                }
                if player != nil {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.mint).accessibilityHidden(true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .contextMenu {
            if let target, !isSelf, !store.demo {
                PlayerModerationActions(target: target) { reportTarget = $0 }
            }
        }
    }
}

@MainActor
struct MatchCountdownScreen: View {
    let game: GameController
    let model: AppModel
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 110
    @State private var confirmExit = false

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                Spacer(minLength: 44)
                Eyebrow(text: "HERKES HAZIR")
                Text("Kelimelerde buluşalım.").font(.largeTitle.bold()).multilineTextAlignment(.center)
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    let seconds = game.demo ? 3 : game.countdownSeconds
                    Text(seconds > 3 ? "Hazır" : "\(seconds)")
                        .font(.system(size: numberSize, weight: .heavy, design: .rounded))
                        .monospacedDigit().foregroundStyle(Palette.iris)
                        .frame(maxWidth: .infinity, minHeight: 180)
                        .background(Palette.iris.opacity(0.08), in: RoundedRectangle(cornerRadius: 36))
                        .accessibilityLabel("Yarışın başlamasına \(seconds) saniye")
                }
                OpponentsStrip(store: model.multiplayer, game: game)
                Text("Üç etap boyunca kasanı büyüt.\nEn yüksek puan yarışı kazanır.")
                    .font(.body).foregroundStyle(Color.secondary).multilineTextAlignment(.center)
                Button("Yarıştan ayrıl") { confirmExit = true }.frame(minHeight: 44)
            }.padding(24).frame(maxWidth: 660).frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Yarıştan çıkmak istediğine emin misin?", isPresented: $confirmExit) {
            Button("Kal", role: .cancel) {}
            Button("Çık", role: .destructive, action: model.home)
        } message: { Text("Bu yarıştaki puanın 0 olur.") }
    }
}
