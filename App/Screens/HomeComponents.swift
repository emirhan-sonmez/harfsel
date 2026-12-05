import SwiftUI

@MainActor
struct HomeTopBar: View {
    let model: AppModel
    @Environment(\.cosmetics) private var cosmetics
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("nickname") private var nickname = ""
    @State private var showNickname = false

    private var displayName: String {
        if model.demo { return model.multiplayer.profile?.nickname ?? "Oyuncu" }
        return nickname.isEmpty ? "Takma ad seç" : nickname
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                expanded
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        identity.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        utilities.fixedSize(horizontal: true, vertical: false)
                    }
                    expanded
                }
            }
        }
        .sheet(isPresented: $showNickname) {
            NicknameSheet(initial: model.demo ? displayName : nickname, saveTitle: "Kaydet",
                          purpose: "Takma adın yarışlarda ve liderlikte görünür.") { value in
                if !model.demo { nickname = value }
                showNickname = false
            }
        }
    }

    private var expanded: some View {
        VStack(alignment: .leading, spacing: 12) {
            identity
            utilities
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var identity: some View {
        Button { showNickname = true } label: {
            HStack(spacing: 8) {
                PlayerAvatar(nickname: displayName, cosmetics: cosmetics.publicStyle, size: 44)
                PlayerName(nickname: displayName, cosmetics: cosmetics.publicStyle)
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Profil, \(displayName)")
        .accessibilityHint("Takma adını düzenler.")
    }

    private var utilities: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                coins.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                helpAndInbox
            }
            VStack(alignment: .leading, spacing: 8) {
                coins
                helpAndInbox
            }
        }
    }

    private var coins: some View {
        Label {
            Text(model.market.coins.trFormatted).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: "circle.circle.fill").foregroundStyle(Palette.saffron)
        }
        .font(.caption.bold()).monospacedDigit()
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel("\(model.market.coins.trFormatted) sikke")
    }

    private var helpAndInbox: some View {
        HStack(spacing: 8) {
            NavigationLink(value: AppRoute.howto) {
                Image(systemName: "questionmark")
                    .font(.title3.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44)
                    .background(Palette.iris.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Nasıl oynanır")
            NotificationsBell(unread: model.notifications.unread)
        }
    }
}

@MainActor
struct HomeWordmark: View {
    let animate: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var highlighted = 0
    @State private var flipping = 0
    @State private var angle = 0.0

    private var motionEnabled: Bool { animate && !reduceMotion && scenePhase == .active }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(Array("harfsel".enumerated()), id: \.offset) { index, letter in
                    LetterTile(letter: letter, state: index == highlighted ? .correct : nil, animated: false)
                        .rotation3DEffect(.degrees(index == flipping && motionEnabled ? angle : 0),
                                          axis: (x: 1, y: 0, z: 0), perspective: 0.4)
                }
            }
            .frame(maxWidth: 390)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Harfsel")
            .accessibilityAddTraits(.isHeader)
            Text("Kelimeyi bul. Öne geç.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .task(id: motionEnabled) { @MainActor in
            highlighted = 0
            flipping = 0
            angle = 0
            guard motionEnabled else { return }
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(4))
                    try Task.checkCancellation()
                    flipping = (highlighted + 1) % 7
                    withAnimation(.easeIn(duration: 0.25)) { angle = 90 }
                    try await Task.sleep(for: .milliseconds(250))
                    try Task.checkCancellation()
                    highlighted = flipping
                    withAnimation(.easeOut(duration: 0.3)) { angle = 0 }
                }
            } catch {}
        }
    }
}

@MainActor
struct HomeRaceCard: View {
    let model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var unreadResult: InboxNotification? {
        model.notifications.items
            .filter { $0.isUnread && $0.kind == "matchResult" }
            .max { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Yarış")
                    .font(.largeTitle.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Text("Aynı kelimeler · Üç oyuncu · Bir kazanan")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
            if let profile = model.multiplayer.profile {
                leagueSummary(profile)
            } else {
                Label("Lig bilgisi bekleniyor", systemImage: "shield.lefthalf.filled")
                    .font(.subheadline).foregroundStyle(Color.secondary)
            }
            if model.multiplayer.profileOffline {
                Text(model.multiplayer.profile == nil ? "Profil için bağlantı bekleniyor" : "Son kaydedilen profil")
                    .font(.caption).foregroundStyle(Color.secondary)
            }
            RaceButton(model: model, title: "Yarışa katıl")
                .accessibilityHint("Üç kişilik bir kelime yarışına katılır.")
            if let result = unreadResult {
                resultLink(result)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 28)
                .fill(Palette.surface(scheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 28)
                        .fill(LinearGradient(colors: [Palette.iris.opacity(0.16), .clear, Palette.mint.opacity(0.06)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Palette.iris.opacity(scheme == .dark ? 0.35 : 0.20))
        }
        .shadow(color: Palette.ink.opacity(scheme == .dark ? 0.18 : 0.06), radius: 16, y: 8)
    }

    private func leagueSummary(_ profile: PlayerProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                HStack(spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.title2)
                        .foregroundStyle(Palette.iris)
                        .frame(width: 44, height: 48)
                        .background(Palette.iris.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    Text("\(profile.league) ligi")
                        .font(.headline)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Label(profile.trophies.trFormatted, systemImage: "trophy.fill")
                    .font(.title3.bold()).monospacedDigit()
                    .accessibilityLabel("\(profile.trophies.trFormatted) kupa")
            }
            HomeLeagueProgress(trophies: profile.trophies)
        }
    }

    private func resultLink(_ item: InboxNotification) -> some View {
        Button { model.openNotification(item) } label: {
            HStack(spacing: 10) {
                Circle().fill(Palette.iris).frame(width: 6, height: 6)
                Text("Son yarış: \(item.payload.rank). · \(MatchResultNotification.signed(item.payload.trophiesDelta)) kupa")
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            .foregroundStyle(Color.primary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Okunmamış yarış sonucu, \(item.payload.rank). sıra, \(MatchResultNotification.signed(item.payload.trophiesDelta)) kupa")
        .accessibilityHint("Yarış sonucunu açar.")
    }
}

@MainActor
private struct HomeLeagueProgress: View {
    let trophies: Int
    private var league: LeagueTrack { LeagueTrack(trophies: trophies) }

    private var remaining: String {
        guard let ceiling = league.ceiling, let next = league.next else { return "En yüksek ligdesin" }
        let destination = next == "Gümüş" ? "Gümüş'e" : next == "Altın" ? "Altın'a" : "Elmas'a"
        return "\(destination) \((ceiling - trophies).trFormatted) kupa"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: progress)
                .tint(Palette.iris)
                .accessibilityLabel("Lig ilerlemesi")
                .accessibilityValue(remaining)
            Text(remaining)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.secondary)
                .accessibilityHidden(true)
        }
    }

    private var progress: Double {
        guard let ceiling = league.ceiling else { return 1 }
        return min(1, max(0, Double(trophies - league.floor) / Double(ceiling - league.floor)))
    }
}

@MainActor
struct HomeSoloCard: View {
    let bestScore: Int
    let play: @MainActor () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Surface {
            if typeSize.isAccessibilitySize {
                expanded
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        summary.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        playButton.fixedSize(horizontal: true, vertical: false)
                    }
                    expanded
                }
            }
        }
    }

    private var expanded: some View {
        VStack(alignment: .leading, spacing: 16) {
            summary
            playButton
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tek kişilik").font(.headline).accessibilityAddTraits(.isHeader)
            Text("En iyi puanın").font(.caption).foregroundStyle(Color.secondary)
            ScoreCounter(value: bestScore)
                .accessibilityLabel("En iyi puanın, \(bestScore.trFormatted)")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var playButton: some View {
        Button(action: play) {
            Label("Oyna", systemImage: "arrow.right")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Palette.iris.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tek kişilik oyna")
    }
}

@MainActor
struct HomeDestinations: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        layout {
            tile("Liderlik", symbol: "chart.bar.xaxis", route: .leaderboard)
            tile("Çarşı", symbol: "bag", route: .market)
            tile("Ayarlar", symbol: "slider.horizontal.3", route: .settings)
        }
    }

    private func tile(_ title: String, symbol: String, route: AppRoute) -> some View {
        NavigationLink(value: route) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(spacing: 14))
                : AnyLayout(VStackLayout(spacing: 10))
            layout {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.iris)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8).padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(Palette.surface(scheme).opacity(0.8), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.primary.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
