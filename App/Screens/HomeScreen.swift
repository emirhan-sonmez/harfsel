import SwiftUI

@MainActor
struct HomeScreen: View {
    let model: AppModel

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 28) {
                    Spacer(minLength: 20)
                    HStack(alignment: .center, spacing: 12) {
                        ProfileChip(store: model.multiplayer)
                        Spacer(minLength: 8)
                        NotificationsBell(unread: model.notifications.unread)
                    }
                    VStack(spacing: 18) {
                        Eyebrow(text: "HER HARF BİR İHTİMAL")
                        HStack(spacing: 7) {
                            ForEach(Array("harfsel".enumerated()), id: \.offset) { index, letter in
                                LetterTile(letter: letter, state: index == 0 ? .correct : nil, animated: false)
                                    .rotationEffect(.degrees(index == 0 ? -7 : 0))
                            }
                        }
                        .frame(maxWidth: 470)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Harfsel")
                        Text("Bir kelimeyle başla.\nKendi rekoruna ulaş.")
                            .font(.title2.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Surface {
                        HStack(spacing: 16) {
                            Image(systemName: "sparkles").font(.title).foregroundStyle(Palette.iris)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("EN İYİ PUANIN").font(.caption.weight(.bold)).foregroundStyle(Color.secondary)
                                ScoreCounter(value: model.stats.value.bestScore)
                            }
                            Spacer()
                            Image(systemName: "crown").font(.title2).foregroundStyle(Palette.saffron)
                        }
                    }
                    VStack(spacing: 12) {
                        RaceButton(model: model)
                        Button(action: model.play) {
                            HStack { Text("Tek kişilik"); Image(systemName: "arrow.right") }
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.bordered)
                        if let error = model.bankError {
                            VStack(spacing: 6) {
                                Label(error, systemImage: "exclamationmark.circle").font(.subheadline.bold())
                                Text("Biraz sonra yeniden dene. Nasıl oynandığına göz atabilirsin.")
                                    .font(.footnote).foregroundStyle(Color.secondary)
                                Button("Yeniden dene", action: model.loadBank).padding(6)
                            }.multilineTextAlignment(.center)
                        }
                        NavigationLink(value: AppRoute.howto) {
                            Label("Nasıl oynanır", systemImage: "questionmark.circle")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }.buttonStyle(.bordered)
                        HStack(spacing: 12) {
                            NavigationLink(value: AppRoute.leaderboard) {
                                Label("Liderlik", systemImage: "chart.bar.xaxis").frame(maxWidth: .infinity, minHeight: 44)
                            }
                            NavigationLink(value: AppRoute.market) {
                                Label("Çarşı", systemImage: "bag").frame(maxWidth: .infinity, minHeight: 44)
                            }
                            NavigationLink(value: AppRoute.settings) {
                                Label("Ayarlar", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity, minHeight: 44)
                            }
                        }.font(.subheadline).buttonStyle(.bordered)
                    }
                    Text("Aynı kelimeler · Üç oyuncu · Bir kazanan")
                        .font(.footnote).foregroundStyle(Color.secondary)
                    Spacer(minLength: 12)
                }
                .padding(24)
                .frame(maxWidth: 540)
                .frame(minHeight: geometry.size.height)
                .frame(maxWidth: .infinity)
            }
        }
        .background { AppBackground() }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { Task { await model.notifications.refresh() } }
        .task { await model.multiplayer.refreshProfile() }
    }
}
