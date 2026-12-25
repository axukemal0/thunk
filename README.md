# Thunk

MacBook'una vurarak Mac'ini kontrol et. Ekranın solu, ekranın sağı, trackpad'in solu ve trackpad'in sağı ayrı ayrı çalışır; her birine tek, çift ve üçlü vuruş için farklı eylem verebilirsin.

*Control your Mac by knocking on it. Four zones, three patterns each, using the built-in motion sensors.*

![Thunk](docs/thunk.png)

## Kurulum

1. [Thunk.dmg dosyasını indir](../../releases/latest/download/Thunk.dmg) ve aç.
2. Thunk'ı Applications klasörüne sürükle ve çalıştır.
3. macOS ilk açılışta engellerse Sistem Ayarları > Gizlilik ve Güvenlik bölümünde **Yine de Aç**'a bas. Uygulama Apple tarafından onaylanmış (notarized) değildir.
4. Açılan kurulum ekranındaki adımları izle: izin ver, bölgeleri öğret.

Güncellemeden sonra izin çalışmazsa Sistem Ayarları > Gizlilik ve Güvenlik > Erişilebilirlik listesinden Thunk'ı silip yeniden ekle.

## Gerekenler

- Hareket sensörü olan Apple Silicon MacBook (M5 MacBook Pro'da denendi)
- macOS 26 veya üstü

## Neler yapar

- Sesi veya mikrofonu kapatma, oynatma, parça değiştirme
- Ekran görüntüsü, ekran kilidi, uygulama veya web sayfası açma
- Klavye kısayolu, Kestirmeler, terminal komutu
- Vurduğun yerden başlayan emoji efektleri, tam ekran uygulamaların üstünde de
- Kullanıcı profilleri: her profilin kendi eylemleri ve öğretilmiş vuruşları
- Yanlış bilinen vuruşu “Yanlış yer mi?” ile düzeltince ondan öğrenme

![Efektler](docs/effects.png)

## Gizlilik

Thunk internete bağlanmaz. Yazarken susmak için yalnızca bir tuşa basıldığını fark eder; hangi tuş olduğunu okumaz ve kaydetmez.

## Kaynaktan derleme

```sh
./build.sh
swift test
```
