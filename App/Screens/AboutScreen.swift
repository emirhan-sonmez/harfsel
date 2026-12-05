import SwiftUI
import UIKit

@MainActor
enum AppLinks {
    static let privacy = URL(string: "https://harfsel.emirhansonmez.com/gizlilik")!
    static let support = URL(string: "https://harfsel.emirhansonmez.com/destek")!
    static let attribution = "Türkçe kelime listeleri Zemberek-NLP (Apache 2.0, Ahmet A. Akın, Mehmet D. Akın) ve Nuve (MIT, Harun Reşit Zafer) sözlüklerinden derlenmiştir. Kelime yaygınlık sıralamasında FrequencyWords (CC BY-SA 4.0) yalnızca sıralama ve eleme için kullanılmıştır."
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
                NavigationLink("Lisans metinleri") { LicensesScreen() }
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
                Text("Bu kimlik puanların, yarış profilin ve çarşı eşyaların için sunucuda kullanılır; diğer oyunculara gösterilmez. Tüm verilerini Ayarlar > Verilerimi sil üzerinden anında silebilir veya destek talebinde bu kimliği belirtebilirsin.")
            }
            Section("İletişim ve gizlilik") {
                Link(destination: AppLinks.privacy) { Label("Gizlilik politikası", systemImage: "hand.raised") }
                Link(destination: AppLinks.support) { Label("Destek ve veri silme talebi", systemImage: "envelope") }
            }
        }
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle("Hakkında")
        .onAppear { store.reloadIfNeeded() }
    }

    private var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

@MainActor
struct LicensesScreen: View {
    private let text: String = {
        guard let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt"),
              let value = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return value
    }()

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .background { AppBackground() }
        .navigationTitle("Lisanslar")
    }
}
