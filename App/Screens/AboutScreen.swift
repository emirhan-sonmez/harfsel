import SwiftUI
import UIKit

@MainActor
enum AppLinks {
    static let privacy = URL(string: "https://harfsel.emirhansonmez.com/gizlilik")!
    static let support = URL(string: "https://harfsel.emirhansonmez.com/destek")!
    static let attribution = "Kelime listeleri açık kaynak sözlüklerden derlenmiştir."
}

@MainActor
struct AboutScreen: View {
    let store: LeaderboardStore
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Harfsel").font(.largeTitle.bold())
                    Text("Her harf bir ihtimal.").foregroundStyle(Color.secondary)
                    Text("Türkçe kelimelerle düşün, ipuçlarını birleştir, kendi rekorunu aş.")
                }.padding(.vertical, 12)
                LabeledContent("Sürüm", value: version)
            }
            Section("Kelime listeleri ve lisanslar") {
                Text(AppLinks.attribution)
                Text("Ayrıntılı kaynak ve lisans bilgileri kelime listeleriyle birlikte güncellenecektir.")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
            Section {
                if let deviceID = store.deviceID {
                    Text(deviceID).font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                        .accessibilityLabel("Anonim cihaz kimliği: \(deviceID)")
                    Button {
                        UIPasteboard.general.string = deviceID
                        copied = true
                    } label: { Label(copied ? "Kopyalandı" : "Cihaz kimliğini kopyala", systemImage: copied ? "checkmark" : "doc.on.doc") }
                } else {
                    Text("Cihaz kimliğine erişilemiyor. Cihazın kilidini açıp uygulamayı yeniden aç.")
                }
            } header: { Text("Anonim cihaz kimliği") } footer: {
                Text("Verilerinin silinmesini istemek için destek talebinde bu kimliği belirt. Bu kimlik liderlik listesinde gösterilmez.")
            }
            Section("İletişim ve gizlilik") {
                Link(destination: AppLinks.privacy) { Label("Gizlilik politikası", systemImage: "hand.raised") }
                Link(destination: AppLinks.support) { Label("Destek ve veri silme talebi", systemImage: "envelope") }
            }
        }
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle("Hakkında")
    }

    private var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}
