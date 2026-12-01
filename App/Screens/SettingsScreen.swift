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
            Section("İstatistiklerin") {
                LabeledContent("Oynanan oyun", value: "\(model.stats.value.runs)")
                LabeledContent("Geçilen 1. etap", value: "\(model.stats.value.stage1Passes)")
                LabeledContent("Geçilen 2. etap", value: "\(model.stats.value.stage2Passes)")
                LabeledContent("Ulaşılan final", value: "\(model.stats.value.finalsReached)")
                LabeledContent("En iyi puan", value: model.stats.value.bestScore.formatted())
            }
            if !model.leaderboard.pending.isEmpty {
                Section("Bekleyen puanlar") {
                    Text("\(model.leaderboard.pending.count) oyun gönderilmeyi bekliyor.")
                    Button("Şimdi yeniden dene") { Task { await model.leaderboard.retryPending() } }
                        .disabled(model.leaderboard.sending)
                    if let message = model.leaderboard.submissionMessage { Text(message).font(.footnote) }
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
        }
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle("Ayarlar")
        .onAppear { draft = model.demo ? "İnceFikir" : nickname }
        .onChange(of: sound) { _, enabled in if !enabled { model.game?.sounds.stop() } }
    }

    private func saveNickname() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        if let error = NicknamePolicy().error(for: value) { nicknameMessage = error; return }
        nickname = value
        draft = value
        nicknameMessage = "Takma adın kaydedildi."
    }
}
