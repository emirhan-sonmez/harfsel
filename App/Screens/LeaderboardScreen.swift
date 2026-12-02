import SwiftUI

@MainActor
struct LeaderboardScreen: View {
    let store: LeaderboardStore
    @State private var period: LeaderboardPeriod = .day
    @State private var reportTarget: LeaderboardEntry?
    @State private var showReport = false
    @State private var reportMessage: String?
    @State private var reporting = false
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
                            ForEach(board.entries.filter { !store.blockedNames.contains($0.nickname) }) { entry in row(entry) }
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
        .confirmationDialog("Bu takma adı bildirmek istiyor musun?", isPresented: $showReport,
                            titleVisibility: .visible, presenting: reportTarget) { entry in
            Button("Uygunsuz takma adı bildir", role: .destructive) {
                reporting = true
                Task { @MainActor in
                    reportMessage = await store.report(entry.nickname)
                    reporting = false
                }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: { entry in Text("\(entry.nickname) incelenmek üzere gönderilecek.") }
        .alert("Bildirim", isPresented: Binding(get: { reportMessage != nil }, set: { if !$0 { reportMessage = nil } })) {
            Button("Tamam") { reportMessage = nil }
        } message: { Text(reportMessage ?? "") }
    }

    private func row(_ entry: LeaderboardEntry) -> some View {
        Surface {
            HStack(spacing: 12) {
                Text(String(format: "%02d", entry.rank)).font(.title3.bold()).monospacedDigit()
                    .foregroundStyle(entry.rank <= 3 ? Palette.iris : Color.secondary).frame(width: 38)
                PlayerAvatar(nickname: entry.nickname, cosmetics: entry.cosmetics, size: 28)
                PlayerName(nickname: String(entry.nickname.prefix(16)), cosmetics: entry.cosmetics)
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Text(entry.score.trFormatted).font(.headline).monospacedDigit()
                    .accessibilityLabel("\(entry.score) \(period == .trophies ? "kupa" : "puan")")
                Menu {
                    Button(role: .destructive) {
                        reportTarget = entry
                        showReport = true
                    } label: { Label("Uygunsuz adı bildir", systemImage: "flag") }
                    Button("Bu adı gizle", systemImage: "eye.slash") { store.block(entry.nickname) }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .disabled(reporting || store.demo)
                .accessibilityLabel("\(entry.nickname) için bildir veya gizle")
            }
        }
    }
}
