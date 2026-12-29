# <img src="assets/icon/icon.png" width="30" height="30" alt=""> Mürekkep

Kalemle not almak için bir Android tablet uygulaması. [Saber](https://github.com/saber-notes/saber) 1.38.0 üzerine kuruludur ve Huawei Notlar'a benzer bir düzen kullanır. Huawei MatePad 11.5 ve M-Pencil için geliştiriliyor.

*[English summary below](#english)*

<img src="metadata/en-US/images/flathubScreenshots/1_home.png" width="380" alt="Ana ekran"> <img src="metadata/en-US/images/flathubScreenshots/2_editor.png" width="380" alt="Not sayfası">

## Saber'a eklenenler

**Yazma**
- Kenarda duran araç çubuğu; her araç için kalınlık, renk ve opaklık kartları
- Çizginin yalnızca dokunulan yerini silen silgi
- M-Pencil çift dokunuşuyla silgiye geçme
- Taşınabilen metin kutuları ve ezber için bant
- Koyu temada renkleri ters dönmeyen PDF'ler

**Notlar**
- Sekmeler, yer imleri ve içindekiler paneli
- Word (DOC, DOCX) ve PDF ekleme; Word dosyaları cihazda, internetsiz çevrilir
- Birçok dosyayı veya bir klasörü birden ekleme, notları birleştirme
- Yazılan metinlerde ve PDF'lerde arama (el yazısı aranmaz)
- Aralıklı tekrarla çalışan tekrar kartları

**Saklama**
- 15 gün saklayan çöp kutusu
- Yedekleme ve geri yükleme
- Bir aydır açılmayan notları kayıpsız sıkıştırma

**Claude bağlantısı (isteğe bağlı)**
- Aynı tabletteki Claude Code, izin verilen klasörlerdeki notları MCP ile okuyabilir, düzen önerebilir, not ve tekrar kartı oluşturabilir
- Bağlantı siz açmadan çalışmaz ve kullanılmayınca kendiliğinden kapanır. Claude'un okuduğu içerik Anthropic'e gönderilir

## Bilinmesi gerekenler

- Uygulama kimliği Saber ile aynıdır (`com.adilhanney.saber`), ikisi aynı cihazda birlikte kurulamaz.
- Yeni kalemlerle yazılmış veya sıkıştırılmış notlar resmi Saber'da farklı görünebilir ya da açılmayabilir. Paylaşırken notun sıkıştırılmamış hali gönderilir.
- Yalnızca Android sürümü (arm64) denenmektedir.

## Derleme

```sh
git clone --recurse-submodules https://github.com/aglamazlarefe/saber
cd saber
./submodules/flutter/bin/flutter pub get
./patches/pre/remove_proprietary_dependencies.sh
./submodules/flutter/bin/flutter build apk --target-platform android-arm64
```

Depodaki Flutter sürümü kullanılmalıdır. APK ve testler GitHub Actions'taki `android.yml` ve `tests.yml` ile de çalıştırılabilir. Ayrıntılar için [Saber'ın derleme sayfasına](https://github.com/saber-notes/saber/wiki/build) bakın.

## English

Mürekkep is a handwriting notes app for Android tablets, based on [Saber](https://github.com/saber-notes/saber) 1.38.0 and developed for the Huawei MatePad 11.5 with M-Pencil. It adds a side toolbar with tool cards, a partial eraser, text boxes, tape, tabs, bookmarks, offline Word import, text search, flashcards, a trash folder, backups, and an optional MCP connection for Claude. It shares Saber's application id, so the two can't be installed side by side.

## Lisans ve teşekkür

[GPL v3](LICENSE.md). Uygulamanın temeli Adil Hanney ve katkıda bulunanların geliştirdiği [Saber](https://github.com/saber-notes/saber)'dır. Mürekkep bağımsız bir türevdir; hatalarını Saber'a değil, bu depoya bildirin. Word dosyalarını [LibreOffice](https://www.libreoffice.org/) çevirir.
