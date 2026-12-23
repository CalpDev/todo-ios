# todo-ios – Widget fizibilite prototipi

Amaç: CI'da imzasız derlenen IPA'nın, **ücretsiz Apple ID** ile Sideloadly üzerinden yeniden imzalandığında WidgetKit eklentisinin çalıştığını kanıtlamak.

- Uygulama: `Plan` (`com.planapp.plan`)
- Widget eklentisi: `PlanWidget` (`com.planapp.plan.widget`)
- iOS 17.0+, hiçbir entitlement yok (App Group, push, iCloud vb. yok).

## Derleme

**GitHub Actions:** Actions → "Build unsigned IPA" → *Run workflow*. Bitince `Plan-unsigned-ipa` artifact'ını indirip açın; içinde `Plan-unsigned.ipa` var.

**Yerelde (macOS):**

```sh
brew install xcodegen
xcodegen generate
open Plan.xcodeproj
```

## Sideloadly ile imzalama

1. Sideloadly'yi açın, iPhone'u bağlayın, `Plan-unsigned.ipa` dosyasını sürükleyin.
2. Ücretsiz Apple ID'nizi girin.
3. *Advanced Options* içinde **app extension'ları kaldırma seçeneğinin KAPALI** olduğundan emin olun (eklentiler korunmalı). Bundle ID'yi değiştirmeyin ya da değiştirirseniz eklentinin de uyumlu değiştiğini kontrol edin.
4. *Start*. Telefonda Ayarlar → Genel → VPN ve Aygıt Yönetimi'nden geliştiriciye güvenin.

Not: Ücretsiz hesapla imza 7 gün geçerlidir; sonra yeniden imzalayın.

## Neler test edilmeli

1. Uygulama açılıyor mu, "Plan çalışıyor" ve sürüm görünüyor mu?
2. Ana ekrana küçük ve orta, kilit ekranına dikdörtgen widget eklenebiliyor mu?
3. Ayar girilmeden **örnek veri** görünüyor mu?
4. **"Bitti"** düğmesine dokununca "Dokunma" sayacı artıyor mu? (Etkileşim kanıtı.)
5. Widget'ı düzenleyip https sunucu adresi ve erişim anahtarı girin: gerçek görev geliyor mu? Yanlış adres/anahtarla kısa Türkçe hata görünüyor mu? `http://` adresi reddediliyor mu?
6. Uygulamadaki "Widget'ları yenile" düğmesi widget'ı güncelliyor mu?

Sunucu uç noktası: `GET {adres}/api/widget/next`, başlık `Authorization: Bearer <anahtar>`, yanıt:

```json
{"id": 1, "title": "…", "reason": "…", "due": null, "minutes": null}
```

> Depoya asla sunucu adresi, anahtar veya kişisel veri koymayın; bunlar yalnızca widget ayarlarından girilir.
