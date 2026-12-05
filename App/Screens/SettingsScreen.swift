import SwiftUI

@MainActor
struct SettingsScreen: View {
    let model: AppModel
    @AppStorage("nickname") private var nickname = ""
    @AppStorage("sound") private var sound = true
    @AppStorage("haptics") private var haptics = true
    @AppStorage("colourBlind") private var colourBlind = false
    @State private var draft = ""
    @State private var nicknameMessage: String?
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var deleteError: String?

    var body: some View {
        Form {
            Section {
                TextField("Takma ad", text: $draft)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done).onSubmit(saveNickname)
                    .disabled(model.demo)
                Button("Takma adı kaydet", action: saveNickname).disabled(model.demo || draft == nickname)
                if let nicknameMessage { Text(nicknameMessage).font(.footnote).foregroundStyle(Color.secondary) }
            } header: { Text("Liderlik profili") } footer: {
                Text("3–16 karakter. Takma adın gönderdiğin yeni puanlarla birlikte listede görünür.")
            }
            Section("Oyun deneyimi") {
                Toggle(isOn: model.demo ? .constant(true) : $sound) { Label("Sesler", systemImage: "speaker.wave.2") }
                Toggle(isOn: model.demo ? .constant(true) : $haptics) { Label("Dokunsal geri bildirim", systemImage: "hand.tap") }
                Toggle(isOn: model.demo ? .constant(false) : $colourBlind) { Label("Renk körlüğü paleti", systemImage: "eye") }
                Text("Hareketi Azalt ayarın otomatik olarak uygulanır.").font(.footnote).foregroundStyle(Color.secondary)
            }
            Section("Yarış") {
                LabeledContent("Oynanan yarış", value: "\(model.multiplayer.profile?.matches ?? 0)")
                LabeledContent("Kazanılan yarış", value: "\(model.multiplayer.profile?.wins ?? 0)")
                LabeledContent("Kupa", value: "\(model.multiplayer.profile?.trophies ?? 0) · \(model.multiplayer.profile?.league ?? "Bronz")")
                LabeledContent("Sikke", value: (model.multiplayer.profile?.coins ?? 0).trFormatted)
            }
            Section("Tek kişilik") {
                LabeledContent("Oynanan oyun", value: "\(model.stats.value.runs)")
                LabeledContent("Geçilen 1. etap", value: "\(model.stats.value.stage1Passes)")
                LabeledContent("Geçilen 2. etap", value: "\(model.stats.value.stage2Passes)")
                LabeledContent("Ulaşılan final", value: "\(model.stats.value.finalsReached)")
                LabeledContent("En iyi puan", value: model.stats.value.bestScore.trFormatted)
            }
            if !model.leaderboard.pending.isEmpty {
                Section("Bekleyen puanlar") {
                    Text("\(model.leaderboard.pending.count) oyun gönderilmeyi bekliyor.")
                    Button("Şimdi yeniden dene") { Task { await model.leaderboard.retryPending() } }
                        .disabled(model.leaderboard.sending)
                    if let message = model.leaderboard.submissionMessage { Text(message).font(.footnote) }
                }
            }
            if !model.moderation.blockedPlayers.isEmpty {
                Section("Engellenen oyuncular") {
                    ForEach(model.moderation.blockedPlayers) { player in
                        HStack {
                            Text(player.label)
                            Spacer()
                            Button("Engeli kaldır") {
                                model.moderation.unblock(playerId: player.playerId)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            if !model.leaderboard.blockedNames.isEmpty {
                Section("Gizlenen takma adlar") {
                    Text("\(model.leaderboard.blockedNames.count) takma ad bu cihazda gizli.")
                    Button("Gizlenen adları yeniden göster", action: model.leaderboard.unblockAll)
                }
            }
            Section {
                NavigationLink(value: AppRoute.about) { Label("Hakkında", systemImage: "info.circle") }
                Link(destination: AppLinks.support) { Label("Destek", systemImage: "bubble.left") }
            }
            Section {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    if deleting {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Veriler siliniyor…")
                        }
                    } else {
                        Label("Verilerimi sil", systemImage: "trash")
                    }
                }
                .disabled(model.demo || deleting)
            } footer: {
                Text("Sunucudaki tüm kayıtlarını ve bu cihazdaki istatistiklerini kalıcı olarak siler.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle("Ayarlar")
        .task { await model.multiplayer.refreshProfile() }
        .onAppear { draft = model.demo ? "İnceFikir" : nickname }
        .onChange(of: sound) { _, enabled in if !enabled { model.game?.sounds.stop() } }
        .confirmationDialog("Tüm verilerini silmek istiyor musun?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Verilerimi sil", role: .destructive) {
                deleting = true
                Task { @MainActor in
                    let error = await model.deleteAllData()
                    deleting = false
                    if let error {
                        deleteError = error
                    } else {
                        draft = ""
                    }
                }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Sunucudaki puanların, yarış profilin, kupaların, sikkelerin, çarşı eşyaların ve bu cihazdaki istatistiklerin ile takma adın kalıcı olarak silinir. Bu işlem geri alınamaz.")
        }
        .alert(
            "Veriler silinemedi",
            isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })
        ) {
            Button("Tamam") { deleteError = nil }
        } message: {
            Text(deleteError ?? "")
        }
    }

    private func saveNickname() {
        let value = NicknamePolicy.clean(draft)
        if let error = NicknamePolicy().error(for: value) { nicknameMessage = error; return }
        nickname = value
        draft = value
        nicknameMessage = "Takma adın kaydedildi."
    }
}
