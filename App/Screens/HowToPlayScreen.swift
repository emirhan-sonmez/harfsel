import SwiftUI
import HarfselKit

@MainActor
struct HowToPlayScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "BİRKAÇ İPUCU, BİNLERCE KELİME")
                    Text("Harfleri izle.\nKelimeyi bul.").font(.largeTitle.bold())
                    Text("İlk harf bizden. Beş denemede kelimeyi bul; renklerin verdiği ipuçlarını izle.")
                        .foregroundStyle(Color.secondary)
                }
                Surface {
                    VStack(alignment: .leading, spacing: 18) {
                        example
                        legend(.correct, title: "Doğru harf, doğru yer", text: "K yerini buldu. Sonraki satırda sana eşlik eder.")
                        legend(.present, title: "Harf var, yeri başka", text: "A kelimede var. Başka bir kutuda dene.")
                        legend(.absent, title: "Bu harf kelimede yok", text: "E için başka bir kelime düşün.")
                        legend(.invalid, title: "Sözlükte yok", text: "Kırmızı satır bir hak götürür; harf ipucu vermez.")
                    }
                }
                rule("01", title: "İpuçlarını yanında taşı", text: "Doğru yerde bulduğun harfler sonraki satırda hazır gelir. İstersen kutuya dokunup üzerlerine yazabilirsin. Sildiğinde ipucu geri gelir. Sözlükte olmayan tam tahminler bir hak götürür.")
                rule("02", title: "İki etap, iki hedef", text: "İlk etap: 5 tane 4 harfli kelime, her birine \(GameConfig.standard.stage1WordTimeMs / 1000) saniye. Hedef \(GameConfig.standard.stage1Threshold.trFormatted) puan. İkinci etap: 5 tane 5 harfli kelime, her birine \(GameConfig.standard.stage2WordTimeMs / 1000) saniye. Hedef \(GameConfig.standard.stage2Threshold.trFormatted) puan. Az deneme ve hızlı cevap daha çok puan getirir.")
                rule("03", title: "Kilidi erken aç", text: "Her etabın sonunda ipucuyla gelen uzun bir kilit kelime var. İlk 3 saniye ipucunu oku; istersen hemen tahmin et. Ardından her 1,5 saniyede bir harf açılır, puanı azalır. İlk kilit en çok 300, ikinci kilit 450 puan getirir. Yanlış tahminde 2 saniye beklersin. Kilit puanı da etap hedefine sayılır.")
                rule("04", title: "Zamana karşı yarış", text: "Üçüncü etapta 120 saniyen var. Kelimeler 4 ve 5 harf arasında değişir. Pas dersen 5 saniye kaybedersin. Bulduğun her kelime kasanı büyütür.")
                rule("05", title: "Finalde karar senin", text: "4, 5 ve 6 harfli kelimeler için toplam 90 saniye. Sırayla yarım kasa, bir kasa ve iki kasa kazanırsın. Her doğru kelimeden sonra kasayı alabilir ya da devam edebilirsin; karar verirken süre durur.")
                Surface {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Biraz risk, büyük ihtimal", systemImage: "sparkles").font(.headline).foregroundStyle(Palette.iris)
                        Text("Finalde kaybedersen son ulaştığın seviyenin yarısını alırsın. İlk kelimede kaybedersen kasanın dörtte birini alırsın.")
                        Text("Süper kelime: 7 harf, 5 hak, 60 saniye. Bulursan puanın iki katına çıkar; bulamazsan yarıya iner.")
                    }.font(.subheadline)
                }
                Text("Oyun sırasında uygulamadan ayrılırsan süre işlemeye devam eder. 30 saniye içinde dönmezsen oyun sona erer ve puanın liderliğe gönderilmez.")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }.padding(24).frame(maxWidth: 660).frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Nasıl oynanır")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var example: some View {
        let letters = Array("kare")
        let states = Evaluator.evaluate(guess: "kare", answer: "kral")
        return HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { index in
                LetterTile(letter: letters[index], state: states[index], animated: false)
            }
        }.frame(maxWidth: 280).frame(maxWidth: .infinity).padding(.bottom, 4)
    }

    private func legend(_ state: LetterState, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            LetterTile(letter: state == .correct ? "k" : (state == .present ? "a" : "e"), state: state, animated: false)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.bold())
                Text(text).font(.footnote).foregroundStyle(Color.secondary)
            }
        }
    }

    private func rule(_ number: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(number).font(.title2.bold()).foregroundStyle(Palette.iris).frame(width: 36)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.title3.bold())
                Text(text).font(.body).foregroundStyle(Color.secondary)
            }
        }
    }
}
