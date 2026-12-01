# Yayın akışı

## CI
- `iOS` iş akışı: main dışındaki bir dala yapılan push'ta, commit mesajında `[ci]` varsa çalışır. Ayrıca elle de başlatılabilir (workflow_dispatch). Yaptıkları:
  - HarfselKit testlerini simülatörde çalıştırır
  - uygulamayı derler
  - `-demo -screen` ekran görüntülerini alır (artifact adı `screenshots`)
- `TestFlight` iş akışı: commit mesajında `[testflight]` varsa çalışır, ya da `gh workflow run TestFlight -R emirhan-sonmez/harfsel --ref <dal>` ile başlatılır.
- Repo public olduğu için macOS dakikaları ücretsiz. Forklardan gelen PR'lar secret'lara erişemez.

## İmza
- Apple Distribution sertifikası Kontrol ile ortak (79Z3S9GQH9, son kullanma 2027-12-01).
- Profil: "Harfsel AppStore" (GZ9GR6CDYV). App ID'ye yeni bir yetenek (capability) eklenirse profil yeniden oluşturulmalı ve `PROFILE_APP_B64` secret'ı güncellenmeli.
- Secret'lar: HARFSEL_TEAM_ID, APP_STORE_CONNECT_KEY_ID, APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_KEY_CONTENT, DIST_P12_B64, DIST_P12_PASSWORD, PROFILE_APP_B64.

## İlk yayın kontrol listesi
1. App Store Connect > Uygulamalar > + > Yeni Uygulama. Alanlar docs/APPSTORE.md'de.
2. TestFlight build'i yükle, "ben" iç test grubuna ekle.
3. App Privacy, yaş derecelendirmesi, fiyat ve AB tacir beyanı formlarını doldur.
4. Ekran görüntülerini yükle, incelemeye gönder.
