# App Store Connect bilgileri

## Yeni Uygulama formu
- Platform: iOS
- Ad: **Harfsel** (alınmışsa yedek: "Harfsel: Kelime Yarışması")
- Birincil dil: Türkçe
- Bundle ID: com.emirhansonmez.harfsel (kayıtlı)
- SKU: harfsel-ios-1
- Kullanıcı erişimi: Tam erişim

## Uygulama bilgileri
- Alt başlık (30): `Kelime bul, kasayı büyüt`
- Kategori: Oyunlar > Kelime. İkincil kategori: Oyunlar > Bulmaca
- Yaş derecelendirmesi: tüm sorulara "Hayır / Yok". Kullanıcı içeriği sorusu: liderlik takma adları filtreleniyor ve bildirilebiliyor. Sonuç 4+ olmalı.
- Telif: `© 2026 Emirhan Sönmez`
- Gizlilik politikası URL: https://harfsel.emirhansonmez.com/gizlilik
- Destek URL: https://harfsel.emirhansonmez.com/destek
- Pazarlama URL: https://harfsel.emirhansonmez.com/

## Fiyat ve bulunabilirlik
- Ücretsiz, tüm ülkeler
- AB Dijital Hizmetler Yasası: **Tacir değil**

## App Privacy (Veri gizliliği)
- "Veri topluyor musunuz?" sorusunun cevabı: Evet
  - **Tanımlayıcılar > Kullanıcı kimliği** (rastgele uygulama kimliği + takma ad)
    - Amaç: Uygulama işlevselliği
    - Kimliğinize bağlı mı: Evet. Kimlik kalıcı olduğu için Apple'ın tanımına göre bağlı sayılıyor.
    - Takip için mi: Hayır
  - **Kullanıcı içeriği > Oyun içeriği** (hamle kaydı ve skor)
    - Amaç: Uygulama işlevselliği
    - Kimliğinize bağlı mı: Evet
    - Takip için mi: Hayır
- Uygulamadaki gizlilik bildirimi (`PrivacyInfo.xcprivacy`) de bu iki türle aynı.

## Açıklama (TR)
```
Harfsel, hızlı düşünenler için Türkçe kelime yarışması. Tek başına rekor kovala ya da iki rakiple aynı kelimelerde yarış.

YARIŞ
Üç oyuncu, aynı kelimeler, tek kazanan. Kupa topla, Bronz'dan Elmas'a lig atla. Bitirdiğinde beklemen gerekmez: sonuç Bildirimler'e gelir.

TEK KİŞİLİK
• 1. Etap: İlk harfi verilen 4 harfli kelimeleri 5 denemede bul. Doğru yerdeki harf yeşil, yanlış yerdeki sarı yanar.
• Kilit kelime: Uzun kelimenin harfleri tek tek açılır. Ne kadar erken bilirsen o kadar çok puan.
• 2. Etap: 5 harfli kelimelerle zorluk artar. Barajı geçmek için hız ve isabet gerekir.
• Zamana karşı: 120 saniyede bulabildiğin kadar kelime bul.
• Final: Kasandaki puanı yarıya, tamamına ya da iki katına çıkar. Cesaretin varsa 7 harfli süper kelimeyle hepsini ikiye katla.

ÇARŞI
Oynadıkça sikke kazan; karo temaları, çerçeveler, ad renkleri, arka planlar, ses paketleri ve kutlama efektleri al. Hepsi görünüm içindir, oyunda avantaj sağlamaz. Sikke parayla satılmaz.

• Tamamen ücretsiz: reklam yok, satın alma yok, takip yok
• Her oyunda yeni, rastgele kelimeler
• Günlük, haftalık ve tüm zamanlar liderlik tabloları
• Türkçe Q klavye, karanlık ve aydınlık tema
• Renk körlüğü dostu palet, VoiceOver desteği
• iPhone ve iPad
```

## Anahtar kelimeler (100)
`kelime,oyun,türkçe,bulmaca,harf,tahmin,yarışma,kelimelik,sözcük,zeka,kelime avı,çok oyunculu,lig`

## Promosyon metni (170)
`İki rakip, aynı kelimeler, tek kazanan. Kupa topla, lig atla ya da finalde kasayı ikiye katla.`

## Yenilikler (1.0)
`Harfsel'in ilk sürümü: tek kişilik koşu, üç kişilik yarış, ligler ve Çarşı. İyi eğlenceler!`

## Kullanıcı içeriği ve veri silme
- **Opak oyuncu kimliği (`playerId`)**: Sunucu, liderlik satırları, lobi koltukları, canlı yarış oyuncuları ve maç sonuç sıralamalarında `deviceId` yerine gizli anahtarla (`HARFSEL_HANDLE_SECRET` veya veri dizinindeki `0600` izinli `handle.key`) üretilen kısaltılmış HMAC-SHA256 `playerId` döndürür; botlar kararlı sahte kimlik alır. Anonim `deviceId` hiçbir herkese açık yanıtta yer almaz.
- **Takma ad bildirimi ve otomatik gizleme**: Başka bir oyuncunun adının göründüğü her yerde (liderlik satırları, lobi koltukları, canlı rakip şeridi, yarış sonuç kürsüsü) uzun basma menüsü ve erişilebilir `...` düğmesiyle "Bildir" (`Uygunsuz ad` / `Diğer`) ve "Engelle" / "Engeli kaldır" sunulur. `POST /v1/report` aynı `(bildiren, hedef)` çifti için en fazla 1 bildirim sayar. 3 farklı cihazdan bildirim alan takma ad tüm sunucu yanıtlarında (liderlik, profil, yeni yarışlar) `OyuncuXXXX` biçiminde maskelenir ve aynı adla sonraki oyun/yarış gönderimleri `reason: "nickname"` ile reddedilerek takma ad değiştirme ekranını tetikler.
- **Engelleme**: Engellenen `playerId` listesi cihazda `blocked-players.json` dosyasında saklanır. Engellenen oyuncuların adları "Engellenen oyuncu" olarak gösterilir ve maç tepkileri gizlenir. Ayarlar > "Engellenen oyuncular" bölümünden engel kaldırılabilir.
- **Yönetim aracı**: `python3 -m harfsel_server.admin reports|unhide <playerId>|rename <playerId> <name>` doğrudan SQLite veritabanı üzerinde bildirilen adları listeler, gizlemeyi kaldırır veya yeniden adlandırır.
- **Uygulama içi veri silme**: Ayarlar > "Verilerimi sil" onaylandıktan sonra `POST /v1/me/delete` (hız sınırlı) çağrılır; sunucuda cihaza ait `devices`, `runs`, `profiles`, `inventory`, `equipped`, `reports` (ve varsa `notifications`) satırları silinir, kayıtlı `mp_matches` sıralamalarındaki adı "Silinmiş oyuncu" olarak anonimleştirilir. Sunucu onayladıktan sonra cihazdaki tüm yerel dosyalar ve tercihler temizlenir, yeni bir anonim `deviceId` üretilir ve uygulama ilk açılış durumuna döner. Çevrimdışıyken hiçbir yerel veri silinmez ve hata gösterilir.

## İnceleme notları (App Review)
```
Harfsel is a Turkish word guessing game. No login is required. The server uses a random anonymous device ID stored in Keychain (never exposed to other players; public views use an opaque per-player handle) and a user-chosen nickname filtered with a profanity list. Everywhere another player's nickname appears (leaderboard rows, lobby seats, live opponents strip, and race result podium), both a long-press context menu and an accessible "..." button provide "Bildir" (Report, with reasons "Uygunsuz ad" / "Diğer") and "Engelle" / "Engeli kaldır" (Block / Unblock). Blocked players render as "Engellenen oyuncu", their match reactions are hidden, and they can be unblocked in Settings. Nicknames reported by 3 distinct devices are automatically masked as "OyuncuXXXX" and forced to rename. Users can permanently delete all server and local data in-app via Settings > "Verilerimi sil". No ads, no tracking, no real-money purchases.
```

## Ekran görüntüleri
CI çıktısı `iphone-*-dark.png` (6.9") ve `ipad-*-dark.png` (13"). Kullanılacak sıra: match, home, stage1-hints, lock, final-choice, match-result, market, notifications.
