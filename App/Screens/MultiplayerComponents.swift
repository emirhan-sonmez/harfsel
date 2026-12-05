import SwiftUI

@MainActor
struct RaceButton: View {
    let model: AppModel
    var title = "Yarış"
    var forceNickname = false
    @AppStorage("nickname") private var nickname = ""
    @State private var showNickname = false

    var body: some View {
        Button {
            if !model.demo, forceNickname || NicknamePolicy().error(for: nickname) != nil { showNickname = true }
            else { model.race(nickname: nickname) }
        } label: {
            Label(title, systemImage: "flag.checkered")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 10)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(model.bankError != nil || model.multiplayer.joining || model.multiplayer.leaving)
        .sheet(isPresented: $showNickname) {
            NicknameSheet(initial: nickname, saveTitle: "Kaydet ve yarışa katıl",
                          purpose: "Takma adın, kupaların ve yarış ilerlemen diğer oyunculara görünür. Anonim cihaz kimliğin eşleşme ve ödüller için gönderilir.") { value in
                nickname = value
                showNickname = false
                model.race(nickname: value)
            }
        }
    }
}

@MainActor
struct ProfileChip: View {
    let store: MatchmakingStore
    @Environment(\.cosmetics) private var cosmetics
    @Environment(MarketStore.self) private var market
    @AppStorage("nickname") private var nickname = "H"

    var body: some View {
        VStack(spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { avatar; trophies; coins }
                VStack(spacing: 10) { avatar; trophies; coins }
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(Palette.iris.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
            if store.profileOffline {
                Text(store.profile == nil ? "Profil için bağlantı bekleniyor" : "Son kaydedilen profil")
                    .font(.caption).foregroundStyle(Color.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var avatar: some View {
        PlayerAvatar(nickname: nickname.isEmpty ? "H" : nickname, cosmetics: cosmetics.publicStyle, size: 32)
    }

    private var trophies: some View {
        Label {
            Text("\(store.profile?.trophies.trFormatted ?? "—") · \(store.profile?.league ?? "Profil")")
        } icon: { Image(systemName: "trophy.fill").foregroundStyle(Palette.saffron) }
        .accessibilityLabel("\(store.profile?.trophies.trFormatted ?? "Bilinmiyor") kupa, \(store.profile?.league ?? "lig bilgisi bekleniyor")")
    }

    private var coins: some View {
        Label {
            Text(market.coins.trFormatted)
        } icon: { Image(systemName: "circle.circle.fill").foregroundStyle(Palette.saffron) }
            .accessibilityLabel("\(market.coins.trFormatted) sikke")
    }
}

struct LeagueTrack {
    let trophies: Int
    var name: String {
        switch trophies {
        case ..<300: return "Bronz"
        case ..<800: return "Gümüş"
        case ..<1500: return "Altın"
        default: return "Elmas"
        }
    }
    var floor: Int { trophies < 300 ? 0 : trophies < 800 ? 300 : trophies < 1500 ? 800 : 1500 }
    var ceiling: Int? { trophies < 300 ? 300 : trophies < 800 ? 800 : trophies < 1500 ? 1500 : nil }
    var next: String? { trophies < 300 ? "Gümüş" : trophies < 800 ? "Altın" : trophies < 1500 ? "Elmas" : nil }
}

@MainActor
struct LeagueProgressView: View {
    let trophies: Int
    let leagueName: String
    private var league: LeagueTrack { LeagueTrack(trophies: trophies) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("\(leagueName) ligi", systemImage: "shield.lefthalf.filled").font(.headline)
            if let ceiling = league.ceiling, let next = league.next {
                ProgressView(value: Double(trophies - league.floor), total: Double(ceiling - league.floor))
                    .tint(Palette.iris)
                    .accessibilityLabel("\(next) ligine ilerleme")
                    .accessibilityValue("\(ceiling - trophies) kupa kaldı")
                Text("\(next) ligine \(ceiling - trophies) kupa kaldı")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            } else {
                ProgressView(value: 1.0).tint(Palette.iris).accessibilityLabel("En yüksek lig")
                Text("Zirvedesin. Her yarış yeni bir meydan okuma.")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
