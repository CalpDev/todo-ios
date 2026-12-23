# todo-ios – Plan iOS Uygulaması ve Widget'lar

CI'da imzasız derlenen ve **ücretsiz Apple ID** ile Sideloadly üzerinden yeniden imzalanabilen Plan iOS uygulaması ve WidgetKit eklentisi (`v0.2.0`).

- **Uygulama:** `Plan` (`com.planapp.plan`)
- **Widget eklentisi:** `PlanWidget` (`com.planapp.plan.widget`)
- **Gereksinim:** iOS 17.0+, Swift 5, üçüncü parti paket yok, **hiçbir entitlement yok** (App Group, push, iCloud, Associated Domains vb. kullanılmaz), yalnızca `https://` adresleri kabul edilir.

## Özellikler

### Uygulama (`Plan`)
- **İlk kurulum ve doğrulama:** Sunucu adresi (`https://`) ve erişim anahtarını ister, `GET {adres}/api/v1/settings` (`Authorization: Bearer <anahtar>`) ile doğrular ve cihazın **Keychain** deposuna (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) kaydeder.
- **Tam ekran Web görünümü (`WKWebView`):** `{adres}/` sayfasını kalıcı veri deposuyla açar. Yalnızca sayfa kökeni (origin) yapılandırılan sunucu kökeniyle eşleştiğinde belge başlangıcında (`atDocumentStart`, yalnızca ana çerçeve) JSON kodlu `plan_token` değerini `localStorage`'a yazar. Farklı kökenlere yapılan gezinmeler WebView içinde açılmaz, Safari'ye yönlendirilir.
- **Web deneyimi:** Aşağı çekerek yenileme (pull-to-refresh), bağlantı hatasında **"Tekrar dene"** ekranı, `target="_blank"` desteği, JavaScript `alert`/`confirm`/`prompt` pencereleri, güvenli alan (safe area) ve koyu mod uyumu.
- **Ayarlar ve pano:** Web arayüzündeki Ayarlar sekmesinde "Uygulama ayarları" düğmesiyle açılır. Sunucu adresi ile anahtarı güncelleme veya silme; widget ayarlarına yapıştırmak için **yalnızca bu cihazda geçerli ve 2 dakika süreli** (`UIPasteboard` `localOnly` + `expirationDate`) kopyalama düğmeleri.
- **Arka plan yenileme:** Uygulama arka plana geçtiğinde `WidgetCenter.shared.reloadAllTimelines()` çağrılır.

### Widget'lar (`PlanWidget`)
Her widget `AppIntentConfiguration` ile sunucu adresi ve erişim anahtarı parametrelerini alır; boş bırakıldığında örnek veri gösterir ve 30 dakikada bir yenilenir (`URLCache` kullanılmaz):

1. **Sıradaki Görev (`NextTaskWidget`)** – *Küçük, Orta, Kilit Ekranı Dikdörtgen*
   - `GET /api/v1/widget/next` uç noktasından sıradaki görevi çeker (`id` veya `title` boşsa `reason` metnini boş durum olarak gösterir).
   - **"Bitti"** düğmesi `POST /api/v1/tasks/{id}/done` çağrısını `Idempotency-Key` başlığıyla yapar ve zaman çizelgesini yeniler. Örnek modda işlem yapmaz; hata oluşursa kısa Türkçe hatayı eklentinin `UserDefaults` alanında saklar ve sonraki başarılı işlemde temizler.
2. **Bugün (`TodayWidget`)** – *Orta, Büyük*
   - `Europe/Istanbul` saat dilimine göre bugünün takvimini (`GET /api/v1/calendar?from=YYYY-MM-DD&to=YYYY-MM-DD`) çeker.
   - Önce tüm gün öğelerini, ardından gün içinde yaklaşan saatli öğeleri sıralar; sığmayan öğeleri `+N daha` ile özetler. Yaklaşan öğelerin başlangıç saatleri için de zaman çizelgesi girdileri üretir.
3. **Geri Sayım (`CountdownWidget`)** – *Kilit Ekranı Dairesel, Kilit Ekranı Dikdörtgen, Küçük*
   - Önümüzdeki 60 günün etkinliklerini (`type == "event"`) tarar.
   - İsteğe bağlı **"Kelime"** parametresi (ör. `sınav`) girilirse Türkçe büyük/küçük harf duyarsız eşleşen ilk etkinliği, boşsa sıradaki ilk etkinliği bulur; kalan gün sayısını ve başlığı gösterir.

## Derleme

**GitHub Actions:** `main` dalına gönderimde veya Actions → *"Build unsigned IPA"* → *Run workflow* ile çalışır. Simge (`scripts/make_icon.py`) üretilir, `xcodegen` ile proje oluşturulur, imzasız `Plan-unsigned.ipa` derlenip artifact ve ön sürüm (prerelease) olarak yayımlanır.

**Yerelde (macOS):**

```sh
brew install xcodegen
python3 scripts/make_icon.py
xcodegen generate
open Plan.xcodeproj
```

## AltStore Kaynağı

AltStore veya SideStore'da *Sources → +* bölümüne şu adresi ekleyin:

```
https://raw.githubusercontent.com/CalpDev/todo-ios/main/altstore.json
```

Her derleme bu dosyayı `scripts/make_source.py` ile günceller, yeni sürüm mağazada güncelleme olarak görünür. Depo gizli yapılırsa kaynak çalışmaz.

## Sideloadly ile İmzalama

1. Sideloadly'yi açın, iPhone'u bağlayın ve `Plan-unsigned.ipa` dosyasını sürükleyin.
2. Ücretsiz Apple ID'nizi girin.
3. *Advanced Options* altında **uygulama eklentilerini kaldırma seçeneğinin kapalı** olduğundan emin olun (`PlanWidget.appex` korunmalıdır).
4. *Start* düğmesine basın; kurulumdan sonra iPhone'da *Ayarlar → Genel → VPN ve Aygıt Yönetimi* altından geliştirici profiline güvenin.

> Depoya asla sunucu adresi, erişim anahtarı veya kişisel veri eklemeyin.
