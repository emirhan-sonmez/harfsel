import SwiftUI

@MainActor
struct NicknameSheet: View {
    var initial = ""
    var saveTitle = "Kaydet ve puanı gönder"
    var purpose = "Takma adın ve puanın herkese açık görünür. Oyun kaydı ve anonim cihaz kimliğin puanı doğrulamak için gönderilir."
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Takma adın", text: $draft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                } header: { Text("Seni nasıl tanıyalım?") } footer: {
                    Text("3–16 karakter. Harf, rakam, boşluk ve alt çizgi kullanabilirsin. Gerçek adını yazman gerekmez.")
                }
                if let error { Section { Text(error).foregroundStyle(Color.red) } }
                Section {
                    Text(purpose)
                    Link("Gizlilik politikası", destination: AppLinks.privacy)
                    Button(saveTitle, action: save)
                }
            }
            .navigationTitle("Takma ad seç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } } }
            .onAppear {
                if draft.isEmpty { draft = initial }
                focused = true
            }
        }
    }

    private func save() {
        let value = NicknamePolicy.clean(draft)
        if let message = NicknamePolicy().error(for: value) { error = message; return }
        onSave(value)
    }
}
