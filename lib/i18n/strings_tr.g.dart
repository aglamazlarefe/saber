///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:slang/generated.dart';
import 'strings.g.dart';

// Path: <root>
class TranslationsTr extends Translations with BaseTranslations<AppLocale, Translations> {
	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	TranslationsTr({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  _meta = meta ?? TranslationMetadata(
		    locale: AppLocale.tr,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  ),
		  super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

	/// Metadata for the translations of <tr>.
	final TranslationMetadata<AppLocale, Translations> _meta;
	@override TranslationMetadata<AppLocale, Translations> get $meta => _meta;

	late final TranslationsTr _root = this; // ignore: unused_field

	@override 
	TranslationsTr $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => TranslationsTr(meta: meta ?? this.$meta);

	// Translations
	@override late final _Translations$common$tr common = _Translations$common$tr._(_root);
	@override late final _Translations$home$tr home = _Translations$home$tr._(_root);
	@override late final _Translations$sentry$tr sentry = _Translations$sentry$tr._(_root);
	@override late final _Translations$settings$tr settings = _Translations$settings$tr._(_root);
	@override late final _Translations$backup$tr backup = _Translations$backup$tr._(_root);
	@override late final _Translations$logs$tr logs = _Translations$logs$tr._(_root);
	@override late final _Translations$login$tr login = _Translations$login$tr._(_root);
	@override late final _Translations$profile$tr profile = _Translations$profile$tr._(_root);
	@override late final _Translations$appInfo$tr appInfo = _Translations$appInfo$tr._(_root);
	@override late final _Translations$update$tr update = _Translations$update$tr._(_root);
	@override late final _Translations$editor$tr editor = _Translations$editor$tr._(_root);
	@override late final _Translations$wordImport$tr wordImport = _Translations$wordImport$tr._(_root);
	@override late final _Translations$mcp$tr mcp = _Translations$mcp$tr._(_root);
	@override late final _Translations$bulkImport$tr bulkImport = _Translations$bulkImport$tr._(_root);
	@override late final _Translations$mergeNotes$tr mergeNotes = _Translations$mergeNotes$tr._(_root);
	@override late final _Translations$storage$tr storage = _Translations$storage$tr._(_root);
	@override late final _Translations$noteSearch$tr noteSearch = _Translations$noteSearch$tr._(_root);
	@override late final _Translations$flashcards$tr flashcards = _Translations$flashcards$tr._(_root);
}

// Path: common
class _Translations$common$tr extends Translations$common$en {
	_Translations$common$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get done => 'Tamamlandı';
	@override String get continueBtn => 'Devam';
	@override String get cancel => 'İptal';
}

// Path: home
class _Translations$home$tr extends Translations$home$en {
	_Translations$home$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override late final _Translations$home$tabs$tr tabs = _Translations$home$tabs$tr._(_root);
	@override late final _Translations$home$titles$tr titles = _Translations$home$titles$tr._(_root);
	@override late final _Translations$home$tooltips$tr tooltips = _Translations$home$tooltips$tr._(_root);
	@override late final _Translations$home$create$tr create = _Translations$home$create$tr._(_root);
	@override late final _Translations$home$library$tr library = _Translations$home$library$tr._(_root);
	@override String get welcome => 'Hoş geldiniz';
	@override String get invalidFormat => 'Seçtiğiniz dosya desteklenmiyor. Lütfen bir .sbn, .sbn2, .sba veya .pdf dosyası seçin.';
	@override String get noFiles => 'Dosya yok';
	@override String get noPreviewAvailable => 'Önizleme mevcut değil';
	@override String get createNewNote => 'Yeni bir not oluşturmak için + butonuna tıklayınız';
	@override String get backFolder => 'Önceki klasöre dön';
	@override late final _Translations$home$newFolder$tr newFolder = _Translations$home$newFolder$tr._(_root);
	@override late final _Translations$home$renameNote$tr renameNote = _Translations$home$renameNote$tr._(_root);
	@override late final _Translations$home$moveNote$tr moveNote = _Translations$home$moveNote$tr._(_root);
	@override String get deleteNote => 'Notu sil';
	@override late final _Translations$home$deleteNoteDialog$tr deleteNoteDialog = _Translations$home$deleteNoteDialog$tr._(_root);
	@override late final _Translations$home$trash$tr trash = _Translations$home$trash$tr._(_root);
	@override late final _Translations$home$renameFolder$tr renameFolder = _Translations$home$renameFolder$tr._(_root);
	@override late final _Translations$home$deleteFolder$tr deleteFolder = _Translations$home$deleteFolder$tr._(_root);
	@override late final _Translations$home$sort$tr sort = _Translations$home$sort$tr._(_root);
	@override late final _Translations$home$layout$tr layout = _Translations$home$layout$tr._(_root);
}

// Path: sentry
class _Translations$sentry$tr extends Translations$sentry$en {
	_Translations$sentry$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override late final _Translations$sentry$consent$tr consent = _Translations$sentry$consent$tr._(_root);
}

// Path: settings
class _Translations$settings$tr extends Translations$settings$en {
	_Translations$settings$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override late final _Translations$settings$prefCategories$tr prefCategories = _Translations$settings$prefCategories$tr._(_root);
	@override late final _Translations$settings$prefLabels$tr prefLabels = _Translations$settings$prefLabels$tr._(_root);
	@override late final _Translations$settings$prefDescriptions$tr prefDescriptions = _Translations$settings$prefDescriptions$tr._(_root);
	@override late final _Translations$settings$themeModes$tr themeModes = _Translations$settings$themeModes$tr._(_root);
	@override late final _Translations$settings$layoutSizes$tr layoutSizes = _Translations$settings$layoutSizes$tr._(_root);
	@override late final _Translations$settings$accentColorPicker$tr accentColorPicker = _Translations$settings$accentColorPicker$tr._(_root);
	@override String get systemLanguage => 'Sistem dili';
	@override List<String> get axisDirections => [
		'Üst',
		'Sağ',
		'Aşağı',
		'Sol',
	];
	@override late final _Translations$settings$penTest$tr penTest = _Translations$settings$penTest$tr._(_root);
	@override late final _Translations$settings$reset$tr reset = _Translations$settings$reset$tr._(_root);
	@override String get resyncEverything => 'Her şeyi yeniden senkronize et';
	@override String get openDataDir => 'Not klasörünü aç';
	@override late final _Translations$settings$customDataDir$tr customDataDir = _Translations$settings$customDataDir$tr._(_root);
	@override String get autosaveDisabled => 'Asla';
	@override String get shapeRecognitionDisabled => 'Asla';
}

// Path: backup
class _Translations$backup$tr extends Translations$backup$en {
	_Translations$backup$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Yedekleme ve geri yükleme';
	@override String get subtitle => 'Notlarınızın kopyalarını bu cihazda ve Google Drive\'da saklayın';
	@override String get ok => 'Tamam';
	@override late final _Translations$backup$status$tr status = _Translations$backup$status$tr._(_root);
	@override String get backUpNow => 'Şimdi yedekle';
	@override String get backUpNowDescription => 'Son silinenler yedeğe girmez';
	@override String get unchanged => 'Son yedekten beri hiçbir şey değişmedi, yedek hâlâ güncel.';
	@override late final _Translations$backup$phases$tr phases = _Translations$backup$phases$tr._(_root);
	@override late final _Translations$backup$schedule$tr schedule = _Translations$backup$schedule$tr._(_root);
	@override late final _Translations$backup$drive$tr drive = _Translations$backup$drive$tr._(_root);
	@override late final _Translations$backup$list$tr list = _Translations$backup$list$tr._(_root);
	@override late final _Translations$backup$restore$tr restore = _Translations$backup$restore$tr._(_root);
	@override late final _Translations$backup$errors$tr errors = _Translations$backup$errors$tr._(_root);
	@override late final _Translations$backup$driveErrors$tr driveErrors = _Translations$backup$driveErrors$tr._(_root);
}

// Path: logs
class _Translations$logs$tr extends Translations$logs$en {
	_Translations$logs$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get logs => 'Kayıtlar';
	@override String get viewLogs => 'Kayıtları görüntüle';
	@override String get debuggingInfo => 'Kayıtlar, hata ayıklama ve geliştirme için yardımcı veriler içerir';
	@override String get noLogs => 'Hiçbir kayıt yok!';
	@override String get useTheApp => 'Uygulama kullanıldıkça kayıtlar burada oluşacak';
}

// Path: login
class _Translations$login$tr extends Translations$login$en {
	_Translations$login$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Giriş yap';
	@override late final _Translations$login$form$tr form = _Translations$login$form$tr._(_root);
	@override TextSpan signup({required InlineSpanBuilder linkToSignup}) => TextSpan(children: [
		const TextSpan(text: 'Henüz hesabınız yok mu? '),
		linkToSignup('Hesap oluşturmak için tıklayın'),
		const TextSpan(text: '!'),
	]);
	@override TextSpan notYou({required InlineSpanBuilder undoLogin}) => TextSpan(children: [
		const TextSpan(text: 'Siz değil misiniz? '),
		undoLogin('Başka bir hesap seçin'),
		const TextSpan(text: '.'),
	]);
	@override late final _Translations$login$status$tr status = _Translations$login$status$tr._(_root);
	@override late final _Translations$login$ncLoginStep$tr ncLoginStep = _Translations$login$ncLoginStep$tr._(_root);
	@override late final _Translations$login$encLoginStep$tr encLoginStep = _Translations$login$encLoginStep$tr._(_root);
}

// Path: profile
class _Translations$profile$tr extends Translations$profile$en {
	_Translations$profile$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Profilim';
	@override String get logout => 'Çıkış yap';
	@override String quotaUsage({required Object total, required Object used, required Object percent}) => 'Toplam ${total} alanın ${used} kadarını (${percent}%) kullandınız';
	@override String quotaUsageUncapped({required Object used}) => '${used} kullanıyorsunuz';
	@override String get connectedTo => 'Bağlanılan sunucu';
	@override late final _Translations$profile$quickLinks$tr quickLinks = _Translations$profile$quickLinks$tr._(_root);
	@override String get faqTitle => 'Sıkça sorulan sorular';
	@override List<dynamic> get faq => [
		_Translations$profile$faq$0$tr._(_root),
		_Translations$profile$faq$1$tr._(_root),
		_Translations$profile$faq$2$tr._(_root),
		_Translations$profile$faq$3$tr._(_root),
	];
}

// Path: appInfo
class _Translations$appInfo$tr extends Translations$appInfo$en {
	_Translations$appInfo$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get basedOnSaber => 'Bu uygulama, Adil Hanney\'nin Saber uygulamasının (github.com/saber-notes/saber) değiştirilmiş bir sürümüdür (2026) ve GNU GPL v3 ile lisanslanmıştır. Resmi Saber uygulaması değildir.';
	@override String licenseNotice({required Object buildYear}) => 'Saber  Copyright © 2022-${buildYear}  Adil Hanney\nBu program hiçbir şeyi garanti etmez ve güvence vermez.\nBu program özgür (free) bir yazılımdır ve belli koşullar sağlandığında yeniden dağıtıma müsaittir.';
	@override String get debug => 'DEBUG';
	@override String get sponsorButton => 'Beni sponsorlamak veya daha fazla alan satın almak için buraya tıkla';
	@override String get licenseButton => 'Lisans bilgisinin detaylarını görmek için buraya tıkla';
	@override String get privacyPolicyButton => 'Gizlilik Politikasını görmek için buraya tıkla';
}

// Path: update
class _Translations$update$tr extends Translations$update$en {
	_Translations$update$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get updateAvailable => 'Güncelleme var';
	@override String get updateAvailableDescription => 'Uygulamanın şu değişiklikleri içeren yeni bir sürümü mevcut:';
	@override String get update => 'Güncelle';
	@override String get downloadNotAvailableYet => 'Bu indirme platformunuz için henüz hazır değil. Lütfen daha sonra tekrar deneyiniz.';
}

// Path: editor
class _Translations$editor$tr extends Translations$editor$en {
	_Translations$editor$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override late final _Translations$editor$toolbar$tr toolbar = _Translations$editor$toolbar$tr._(_root);
	@override late final _Translations$editor$pens$tr pens = _Translations$editor$pens$tr._(_root);
	@override late final _Translations$editor$penOptions$tr penOptions = _Translations$editor$penOptions$tr._(_root);
	@override late final _Translations$editor$lasso$tr lasso = _Translations$editor$lasso$tr._(_root);
	@override late final _Translations$editor$colors$tr colors = _Translations$editor$colors$tr._(_root);
	@override late final _Translations$editor$imageOptions$tr imageOptions = _Translations$editor$imageOptions$tr._(_root);
	@override late final _Translations$editor$selectionBar$tr selectionBar = _Translations$editor$selectionBar$tr._(_root);
	@override late final _Translations$editor$menu$tr menu = _Translations$editor$menu$tr._(_root);
	@override late final _Translations$editor$photoPdfError$tr photoPdfError = _Translations$editor$photoPdfError$tr._(_root);
	@override late final _Translations$editor$readOnlyBanner$tr readOnlyBanner = _Translations$editor$readOnlyBanner$tr._(_root);
	@override late final _Translations$editor$versionTooNew$tr versionTooNew = _Translations$editor$versionTooNew$tr._(_root);
	@override late final _Translations$editor$quill$tr quill = _Translations$editor$quill$tr._(_root);
	@override late final _Translations$editor$eraserOptions$tr eraserOptions = _Translations$editor$eraserOptions$tr._(_root);
	@override late final _Translations$editor$textBox$tr textBox = _Translations$editor$textBox$tr._(_root);
	@override late final _Translations$editor$navigation$tr navigation = _Translations$editor$navigation$tr._(_root);
	@override late final _Translations$editor$tape$tr tape = _Translations$editor$tape$tr._(_root);
	@override late final _Translations$editor$hud$tr hud = _Translations$editor$hud$tr._(_root);
	@override String get pages => 'Sayfalar';
	@override String get untitled => 'İsimsiz';
	@override String get needsToSaveBeforeExiting => 'Değişiklikler kaydediliyor… kayıt tamamlandığında editörden güvenli biçimde çıkabilirsiniz.';
	@override late final _Translations$editor$tabs$tr tabs = _Translations$editor$tabs$tr._(_root);
}

// Path: wordImport
class _Translations$wordImport$tr extends Translations$wordImport$en {
	_Translations$wordImport$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get converting => 'Word belgesi dönüştürülüyor';
	@override String get errorTitle => 'Word dosyası içe aktarılamadı';
	@override String get unsupported => 'Word dosyaları bu cihazda açılamıyor.';
	@override String get busy => 'Başka bir Word dosyası hâlâ dönüştürülüyor. Lütfen bitmesini bekleyin.';
	@override String get timeout => 'Dönüştürme çok uzun sürdüğü için durduruldu.';
	@override String get crashed => 'Dönüştürücü beklenmedik şekilde durdu. Dosya bozuk veya çok büyük olabilir.';
	@override String get encrypted => 'Bu dosya parola korumalı. Word\'de parolayı kaldırıp tekrar deneyin.';
	@override String get corrupt => 'Bu dosya bozuk veya desteklenen bir Word belgesi değil.';
	@override String get noSpace => 'Dosyayı dönüştürmek için yeterli boş depolama alanı yok. Biraz yer açıp tekrar deneyin.';
	@override String get failed => 'Dosya dönüştürülemedi. Bozuk veya parola korumalı olabilir.';
}

// Path: mcp
class _Translations$mcp$tr extends Translations$mcp$en {
	_Translations$mcp$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Yapay zekâ bağlantısı';
	@override String get menu => 'Yapay zekâ';
	@override String get enable => 'Yapay zekâ bağlantısına izin ver';
	@override String get enableSubtitle => 'Claude Code\'un izin verdiğiniz klasörleri okumasını, düzenleme önermesini, yeni not ve tekrar kartı eklemesini sağlar. Mevcut notlarınızı değiştiremez veya silemez. Varsayılan olarak kapalıdır.';
	@override String get status => 'Durum';
	@override String get statusOff => 'Kapalı';
	@override String statusIdle({required Object n}) => 'Kapalı. Pil harcamamak için ${n} dakika istek gelmeyince kendiliğinden kapandı.';
	@override String statusOn({required Object port}) => 'Açık, 127.0.0.1:${port} üzerinde dinliyor';
	@override String errorPortUnavailable({required Object port}) => '${port} numarası meşgul. Başka bir port seçin.';
	@override String get errorFailed => 'Bağlantı başlatılamadı.';
	@override String get lastRequest => 'Son istek';
	@override String get noRequest => 'Henüz yok';
	@override String get port => 'Port';
	@override String get portInvalid => '1024 ile 65535 arasında bir sayı girin.';
	@override String get folders => 'Claude\'un görebileceği klasörler';
	@override String get noFolders => 'Klasör seçilmedi. Claude hiçbir notu görmüyor.';
	@override String get addFolder => 'Klasör ekle';
	@override String get chooseFolders => 'Klasör seç';
	@override String get noFolderAvailable => 'Henüz klasör yok. Önce uygulamada bir klasör oluşturun.';
	@override String get removeFolder => 'Kaldır';
	@override String get allNotes => 'Tüm notlar (çöp kutusu hariç)';
	@override String get allNotesWarning => 'Claude her notu okuyabilir. Bunu yalnızca tüm notlarınızın okunmasında sakınca yoksa açın.';
	@override String get token => 'Erişim anahtarı';
	@override String get tokenSubtitle => 'Her istek bunu gerektirir. Yeni anahtardan sonra aşağıdaki komutu güncelleyin.';
	@override String get newToken => 'Yeni anahtar';
	@override String get newTokenConfirm => 'Mevcut anahtar hemen çalışmayı bırakır. Claude Code\'un yeni komuta ihtiyacı olacak.';
	@override String get command => 'Claude Code için komut';
	@override String get commandSubtitle => 'Bu tablette, Claude Code\'un kurulu olduğu yerde bir kez çalıştırın (ör. Termux içindeki Ubuntu).';
	@override String get copy => 'Kopyala';
	@override String get copied => 'Kopyalandı';
	@override String get privacy => 'Claude\'un okuduğu metin, aşağıda izin verirseniz sayfa görüntüleri de, kullanıldığında Anthropic\'e gönderilir. Uygulamanın kendisi hiçbir yere bir şey göndermez.';
	@override String get battery => 'Bağlantı açıkken bir bildirim, Termux önde olsa bile uygulamayı çalışır tutar. Pil ayarları (Huawei\'de uygulama başlatma ve pil optimizasyonu seçenekleri) yine de durdurabilir. Bu uygulamaya izin verin.';
	@override String get notificationsOff => 'Bildirimler kapalı; Android bağlantıyı arka planda durdurabilir.';
	@override String get proposals => 'Düzenleme önerileri';
	@override String proposalsPending({required Object n}) => '${n} öneri incelemeyi bekliyor';
	@override String get proposalsTitle => 'Öneriler';
	@override String get noProposals => 'Claude henüz bir öneride bulunmadı.';
	@override String moveTo({required Object folder}) => '${folder} klasörüne taşı';
	@override String get reason => 'Gerekçe';
	@override String get apply => 'Seçilenleri uygula';
	@override String applyDone({required Object n}) => '${n} not taşındı.';
	@override String applyMissing({required Object n}) => '${n} not artık yok.';
	@override String applyRejected({required Object n}) => '${n} öneriye artık izin verilmiyor.';
	@override String applyRenamed({required Object name}) => 'Üzerine yazılmaması için ${name} adı değiştirildi.';
	@override String get undo => 'Geri al';
	@override String undoDone({required Object n}) => '${n} not eski yerine taşındı.';
	@override String get statusPending => 'Bekliyor';
	@override String get statusApplied => 'Uygulandı';
	@override String get statusUndone => 'Geri alındı';
	@override String get statusMissing => 'Not yok';
	@override String get statusRejected => 'İzin yok';
	@override String get createNotes => 'Claude yeni not oluşturabilsin';
	@override String get createNotesSubtitle => 'Örneğin izin verdiğiniz klasörlere özet veya alıştırma soruları ekler. Yalnızca yeni not ekler, mevcut notlarınızı asla değiştirmez.';
	@override String get viewPages => 'Claude sayfaları görüntü olarak görebilsin';
	@override String get viewPagesSubtitle => 'Claude\'un el yazısını, çizimleri ve taranmış sayfaları okumasını sağlar. Açıkken Claude\'un istediği her sayfanın görüntüsü Anthropic\'e gönderilir. Bantla kapattığınız yerler görüntüde kapalı kalır. Varsayılan olarak kapalıdır.';
	@override String createdSource({required Object note}) => 'Kaynak: ${note}';
	@override String noteCreated({required Object name}) => 'Claude yeni bir not oluşturdu: ${name}';
	@override String notesCreated({required Object n}) => 'Claude ${n} yeni not oluşturdu';
	@override String get openNote => 'Aç';
	@override String get createFlashcards => 'Claude tekrar kartı ekleyebilsin';
	@override String get createFlashcardsSubtitle => 'Yalnızca yeni kart ekler, mevcut kartlarınızı değiştiremez veya silemez. Eklediklerini destenin sayfasından tek seferde kaldırabilirsiniz.';
	@override String flashcardsCreated({required Object deck, required Object n}) => 'Claude "${deck}" destesine ${n} kart ekledi';
}

// Path: bulkImport
class _Translations$bulkImport$tr extends Translations$bulkImport$en {
	_Translations$bulkImport$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Toplu dosya ekle';
	@override String targetFolder({required Object folder}) => 'Notların ekleneceği yer: ${folder}';
	@override String get loading => 'Dosyalar aranıyor';
	@override String get pickFailed => 'Dosyalar açılamadı.';
	@override String get nothingFound => 'Burada eklenebilecek dosya yok.';
	@override String truncated({required Object n}) => 'Çok fazla dosya var. Yalnızca ilk ${n} dosya listelendi.';
	@override String get keepSubfolders => 'Alt klasörleri koru';
	@override String get mode => 'PDF ve Word dosyaları';
	@override String get separate => 'Ayrı notlar';
	@override String get groups => 'Önerilen gruplar';
	@override String get single => 'Hepsi tek notta';
	@override String get noteName => 'Not adı';
	@override String get otherFiles => 'Diğer dosyalar (ayrı notlar olarak)';
	@override String get fileOptions => 'Dosya seçenekleri';
	@override String get reorder => 'Sırayı değiştirmek için sürükleyin';
	@override String moveTo({required Object name}) => '"${name}" grubuna taşı';
	@override String get newGroup => 'Yeni gruba taşı';
	@override String get takeOut => 'Ayrı not yap';
	@override String get notSupported => 'Eklenemeyenler';
	@override String get unsupportedType => 'Bu dosya türü desteklenmiyor.';
	@override String get unsafeName => 'Dosya adı güvenli değil.';
	@override String add({required Object n}) => 'Not oluştur: ${n}';
	@override String adding({required Object current, required Object total}) => 'Dosya ${current} / ${total}';
	@override String get cancelling => 'İptal ediliyor';
	@override String get finished => 'Tamamlandı';
	@override String get cancelled => 'İptal edildi. Tamamlanan notlar duruyor.';
	@override String added({required Object n}) => 'Eklenen not: ${n}';
	@override String failed({required Object n}) => 'Eklenemeyen dosya: ${n}';
	@override String skipped({required Object n}) => 'Atlanan dosya: ${n}';
	@override String get notSelected => 'Seçilmedi';
	@override late final _Translations$bulkImport$errors$tr errors = _Translations$bulkImport$errors$tr._(_root);
}

// Path: mergeNotes
class _Translations$mergeNotes$tr extends Translations$mergeNotes$en {
	_Translations$mergeNotes$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get merge => 'Birleştir';
	@override String get mergeIntoNew => 'Yeni bir notta birleştir';
	@override String get hint => 'Seçilen notlar değişmez. Yeni not, ilk notun kağıt stilini kullanır.';
	@override String get merging => 'Notlar birleştiriliyor';
	@override String merged({required Object name}) => '"${name}" oluşturuldu';
	@override String get refused => 'Şu notlar birleştirilemediği için not oluşturulmadı:';
}

// Path: storage
class _Translations$storage$tr extends Translations$storage$en {
	_Translations$storage$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Depolama';
	@override String get subtitle => 'Neyin yer kapladığını görün ve kullanılmayan dosyaları silin';
	@override String get refresh => 'Yeniden hesapla';
	@override String scanning({required Object n}) => 'Dosyalar inceleniyor: ${n}';
	@override String get scanFailed => 'Dosyalar incelenemedi. Lütfen tekrar deneyin.';
	@override String get incomplete => 'Bazı dosyalar okunamadı, gerçek boyutlar daha büyük olabilir.';
	@override String get total => 'Toplam';
	@override late final _Translations$storage$categories$tr categories = _Translations$storage$categories$tr._(_root);
	@override late final _Translations$storage$cleanUp$tr cleanUp = _Translations$storage$cleanUp$tr._(_root);
	@override String get largestNotes => 'En büyük notlar';
	@override String get noNotes => 'Henüz not yok';
	@override String get moveToTrash => 'Son silinenler\'e taşı';
}

// Path: noteSearch
class _Translations$noteSearch$tr extends Translations$noteSearch$en {
	_Translations$noteSearch$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get hint => 'Notlarda arayın';
	@override String get inNotes => 'Not içinde';
	@override String reading({required Object done, required Object total}) => 'Notlar okunuyor: ${done} / ${total}';
	@override String page({required Object n}) => 'Sayfa ${n}';
	@override String more({required Object n}) => '${n} sayfa daha göster';
	@override String get nothingInside => 'Notlarınızın içinde bir şey bulunamadı. El yazısı aranamaz.';
	@override String limited({required Object n}) => 'Yalnızca ilk ${n} not listelendi. Daraltmak için biraz daha yazın.';
	@override String get failed => 'Notlarınızın içinde arama yapılamadı.';
}

// Path: flashcards
class _Translations$flashcards$tr extends Translations$flashcards$en {
	_Translations$flashcards$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Tekrar kartları';
	@override String get noDecks => 'Henüz deste yok. Bir deste oluşturun ya da not açıkken menüden "Tekrar kartı ekle"yi seçin.';
	@override String get noCards => 'Bu destede henüz kart yok.';
	@override String get newDeck => 'Yeni deste';
	@override String get deckName => 'Deste adı';
	@override String get deckNameEmpty => 'Deste adını yazın';
	@override String get deckNameTaken => 'Bu adda bir deste zaten var';
	@override String get renameDeck => 'Adını değiştir';
	@override String get deleteDeck => 'Desteyi sil';
	@override String confirmDeleteDeck({required Object name, required Object n}) => '"${name}" destesi ve içindeki ${n} kart kalıcı olarak silinsin mi?';
	@override String cardCount({required Object n}) => '${n} kart';
	@override String dueToday({required Object n}) => 'Bugün ${n} kart';
	@override String get doneToday => 'Bugünlük bitti';
	@override String dueDetails({required Object fresh, required Object learning, required Object review}) => '${fresh} yeni, ${learning} öğrenilen, ${review} tekrar';
	@override String newLimit({required Object n}) => 'Her desteden günde en fazla ${n} yeni kart gösterilir.';
	@override String get study => 'Çalış';
	@override String get addCard => 'Kart ekle';
	@override String get addFromNote => 'Tekrar kartı ekle';
	@override String get editCard => 'Kartı düzenle';
	@override String get deleteCard => 'Kartı sil';
	@override String get cardDeleted => 'Kart silindi';
	@override String cardAdded({required Object deck}) => 'Kart "${deck}" destesine eklendi';
	@override String get front => 'Ön yüz (soru)';
	@override String get back => 'Arka yüz (cevap)';
	@override String get textEmpty => 'Bu alanı doldurun';
	@override String get deck => 'Deste';
	@override String get deckFull => 'Bu destede daha fazla kart olamaz. Başka bir deste seçin.';
	@override String get save => 'Kaydet';
	@override String get undo => 'Geri al';
	@override String get openNote => 'Nottan aç';
	@override String get noteNotFound => 'Not bulunamadı. Taşınmış, adı değişmiş veya silinmiş olabilir.';
	@override String get showAnswer => 'Cevabı görmek için dokunun';
	@override late final _Translations$flashcards$answers$tr answers = _Translations$flashcards$answers$tr._(_root);
	@override String minutes({required Object n}) => '${n} dk';
	@override String days({required Object n}) => '${n} gün';
	@override String get finished => 'Bugünlük bu kadar!';
	@override String finishedCount({required Object n}) => '${n} cevap verdiniz.';
	@override String get undoLast => 'Son cevabı geri al';
	@override String get fromClaude => 'Claude ekledi';
	@override String get claudeBatches => 'Claude\'un ekledikleri';
	@override String batch({required Object date, required Object n}) => '${date}, ${n} kart';
	@override String get removeBatch => 'Kaldır';
	@override String confirmRemoveBatch({required Object n}) => 'Claude\'un birlikte eklediği ${n} kart silinsin mi?';
	@override String get damagedDeck => 'Bu deste okunamadı ve olduğu gibi bırakıldı. Bir yedekten geri yükleyebilirsiniz.';
	@override String get newerDeck => 'Bu deste uygulamanın daha yeni bir sürümüyle kaydedilmiş. Uygulamayı güncelleyin.';
	@override String get loadFailed => 'Desteler okunamadı.';
	@override String get saveFailed => 'Kaydedilemedi. Lütfen tekrar deneyin.';
	@override String restoreDecks({required Object n}) => '${n} deste. Var olan desteleriniz değiştirilmez.';
	@override String get restoredAsCopy => 'ayrı bir deste olarak';
}

// Path: home.tabs
class _Translations$home$tabs$tr extends Translations$home$tabs$en {
	_Translations$home$tabs$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get home => 'Giriş';
	@override String get browse => 'Göz at';
	@override String get whiteboard => 'Beyaz tahta';
	@override String get settings => 'Ayarlar';
}

// Path: home.titles
class _Translations$home$titles$tr extends Translations$home$titles$en {
	_Translations$home$titles$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get home => 'Son notlar';
	@override String get browse => 'Göz at';
	@override String get whiteboard => 'Beyaz tahta';
	@override String get settings => 'Ayarlar';
}

// Path: home.tooltips
class _Translations$home$tooltips$tr extends Translations$home$tooltips$en {
	_Translations$home$tooltips$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get newNote => 'Yeni not';
	@override String get showUpdateDialog => 'Güncelleme diyalogunu göster';
	@override String get exportNote => 'Notu dışa aktar';
}

// Path: home.create
class _Translations$home$create$tr extends Translations$home$create$en {
	_Translations$home$create$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get newNote => 'Yeni not';
	@override String get importNote => 'Notu içeri aktar';
}

// Path: home.library
class _Translations$home$library$tr extends Translations$home$library$en {
	_Translations$home$library$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get myNotes => 'Notlarım';
	@override String get allNotes => 'Tüm notlar';
	@override String get recent => 'Son notlar';
	@override String get favourites => 'Favoriler';
	@override String get addFavourite => 'Favorilere ekle';
	@override String get removeFavourite => 'Favorilerden çıkar';
	@override String get noFavourites => 'Favori not yok';
	@override String get search => 'Ara';
	@override String get searchHint => 'Notları ada göre ara';
	@override String get noResults => 'Eşleşen not yok';
	@override String get more => 'Diğer seçenekler';
	@override String get selectNotes => 'Not seç';
	@override String nSelected({required Object n}) => '${n} seçildi';
	@override String get listView => 'Liste görünümü';
	@override String get shelfView => 'Raf görünümü';
	@override String get noteOptions => 'Not seçenekleri';
	@override String get folderOptions => 'Klasör seçenekleri';
	@override String get exportPdf => 'PDF olarak dışa aktar';
	@override String get exportSba => 'Saber notu olarak dışa aktar';
	@override String get importPdf => 'PDF içe aktar';
	@override String get importWord => 'Word belgesi içe aktar';
	@override String get importSaber => 'Saber notu içe aktar';
	@override String get importFiles => 'Birden fazla dosya';
	@override String get importFolder => 'Klasör';
	@override String get doubleTapHint => 'Hemen not oluşturmak için "+" işaretine çift dokunun';
}

// Path: home.newFolder
class _Translations$home$newFolder$tr extends Translations$home$newFolder$en {
	_Translations$home$newFolder$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get newFolder => 'Yeni klasör';
	@override String get folderName => 'Klasör adı';
	@override String get create => 'Oluştur';
	@override String get folderNameEmpty => 'Klasör adı boş bırakılamaz';
	@override String get folderNameContainsSlash => 'Klasör adı eğik çizgi işareti içeremez';
	@override String get folderNameExists => 'Bu isimde bir klasör zaten var';
}

// Path: home.renameNote
class _Translations$home$renameNote$tr extends Translations$home$renameNote$en {
	_Translations$home$renameNote$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get renameNote => 'Notu yeniden adlandır';
	@override String get noteName => 'Not adı';
	@override String get rename => 'Yeniden adlandır';
	@override String get noteNameEmpty => 'Not adı boş bırakılamaz';
	@override String get noteNameExists => 'Bu isimde bir not zaten var';
	@override String get noteNameForbiddenCharacters => 'Not adında izin verilmeyen karakterler bulunuyor';
	@override String get noteNameReserved => 'Not adı kaydedildi';
}

// Path: home.moveNote
class _Translations$home$moveNote$tr extends Translations$home$moveNote$en {
	_Translations$home$moveNote$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get moveNote => 'Notu taşı';
	@override String moveNotes({required Object n}) => '${n} tane notu taşı';
	@override String moveName({required Object f}) => '${f} dosyasını taşı';
	@override String get move => 'Taşı';
	@override String renamedTo({required Object newName}) => 'Not ${newName} olarak yeniden adlandırılacak';
	@override String get multipleRenamedTo => 'Bu notlar yeniden adlandırılacak:';
	@override String numberRenamedTo({required Object n}) => '${n} tane not çakışma olmaması için yeniden adlandırılacak';
}

// Path: home.deleteNoteDialog
class _Translations$home$deleteNoteDialog$tr extends Translations$home$deleteNoteDialog$en {
	_Translations$home$deleteNoteDialog$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String deleteNotes({required Object n}) => '${n} notu sil';
	@override String deleteName({required Object f}) => '${f}\'i sil';
	@override String confirmDelete({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('tr'))(n,
		one: 'Seçili notu kalıcı olarak sil?',
		other: 'Seçili notları kalıcı olarak sil?',
	);
	@override String get delete => 'Sil';
}

// Path: home.trash
class _Translations$home$trash$tr extends Translations$home$trash$en {
	_Translations$home$trash$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Son silinenler';
	@override String get empty => 'Silinen not yok';
	@override String get emptyTrash => 'Çöpü boşalt';
	@override String get restore => 'Geri yükle';
	@override String get deleteForever => 'Kalıcı olarak sil';
	@override String confirmMove({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('tr'))(n,
		one: 'Seçili not Son silinenler\'e taşınsın mı?',
		other: 'Seçili notlar Son silinenler\'e taşınsın mı?',
	);
	@override String confirmDeleteForever({required Object name}) => '${name} kalıcı olarak silinsin mi? Bu işlem geri alınamaz.';
	@override String get confirmEmpty => 'Son silinenler\'deki her şey kalıcı olarak silinsin mi? Bu işlem geri alınamaz.';
	@override String daysLeft({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('tr'))(n,
		one: '${n} gün kaldı',
		other: '${n} gün kaldı',
	);
	@override String get keptUntilDeleted => 'Siz silene kadar saklanır';
	@override String get rootFolder => 'Ana klasör';
	@override String get moveFailed => 'Son silinenler\'e taşınamadı. Hiçbir şey silinmedi.';
	@override String get restoreFailed => 'Not geri yüklenemedi. Hâlâ Son silinenler\'de duruyor.';
	@override String get deleteFailed => 'Silinemedi. Lütfen tekrar deneyin.';
}

// Path: home.renameFolder
class _Translations$home$renameFolder$tr extends Translations$home$renameFolder$en {
	_Translations$home$renameFolder$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get renameFolder => 'Klasörü adlandır';
	@override String get folderName => 'Klasör ismi';
	@override String get rename => 'Yeniden adlandır';
	@override String get folderNameEmpty => 'Klasör ismi boş bırakılamaz';
	@override String get folderNameContainsSlash => 'Klasör isminde slash kullanılamaz';
	@override String get folderNameExists => 'Bu isme sahip bir klasör zaten var';
}

// Path: home.deleteFolder
class _Translations$home$deleteFolder$tr extends Translations$home$deleteFolder$en {
	_Translations$home$deleteFolder$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get deleteFolder => 'Klasörü sil';
	@override String deleteName({required Object f}) => '${f} silinecek';
	@override String get delete => 'Sil';
	@override String get alsoDeleteContents => 'Bu klasördeki tüm notları da sil';
}

// Path: home.sort
class _Translations$home$sort$tr extends Translations$home$sort$en {
	_Translations$home$sort$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get sortBy => 'Sıralama ölçütü';
	@override String get nameAToZ => 'İsim (A-Z)';
	@override String get nameZToA => 'İsim (Z-A)';
	@override String get lastModifiedNewToOld => 'Düzenlenme (Önce en yeni)';
	@override String get lastModifiedOldToNew => 'Düzenlenme (Önce en eski)';
}

// Path: home.layout
class _Translations$home$layout$tr extends Translations$home$layout$en {
	_Translations$home$layout$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get layout => 'Düzen';
	@override String get masonryGrid => 'Tuğla düzeni';
	@override String get simpleGrid => 'Basit düzen';
}

// Path: sentry.consent
class _Translations$sentry$consent$tr extends Translations$sentry$consent$en {
	_Translations$sentry$consent$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Saber\'i iyileştirmeye yardım et?';
	@override late final _Translations$sentry$consent$description$tr description = _Translations$sentry$consent$description$tr._(_root);
	@override late final _Translations$sentry$consent$answers$tr answers = _Translations$sentry$consent$answers$tr._(_root);
}

// Path: settings.prefCategories
class _Translations$settings$prefCategories$tr extends Translations$settings$prefCategories$en {
	_Translations$settings$prefCategories$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get general => 'Genel';
	@override String get writing => 'Yazım';
	@override String get editor => 'Editör';
	@override String get performance => 'Performans';
	@override String get advanced => 'Gelişmiş';
}

// Path: settings.prefLabels
class _Translations$settings$prefLabels$tr extends Translations$settings$prefLabels$en {
	_Translations$settings$prefLabels$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get locale => 'Uygulama dili';
	@override String get appTheme => 'Uygulama teması';
	@override String get platform => 'Tema tipi';
	@override String get layoutSize => 'Yerleşim tipi';
	@override String get customAccentColor => 'Farklı ana renk';
	@override String get hyperlegibleFont => 'Hyperlegible font';
	@override String get shouldCheckForUpdates => 'Otomatik olarak Saber güncellemelerini kontrol et';
	@override String get shouldAlwaysAlertForUpdates => 'Hızlı güncellemeler';
	@override String get allowInsecureConnections => 'Güvensiz bağlantılara izin ver';
	@override String get editorToolbarAlignment => 'Editör araç çubuğunun yerleşimi';
	@override String get editorToolbarShowInFullscreen => 'Editör araç kutusunu tam ekranda göster';
	@override String get editorAutoInvert => 'Karanlık temada notların rengini tersine çevir';
	@override String get editorInvertImports => 'PDF ve resimlerin rengini de tersine çevir';
	@override String get preferGreyscale => 'Gri tonlamayı tercih et';
	@override String get maxImageSize => 'Maksimum görsel boyutu';
	@override String get autoClearWhiteboardOnExit => 'Uygulamadan çıkıldığında beyaz tahtayı temizle';
	@override String get disableEraserAfterUse => 'Silgiden kaleme geçiş';
	@override String get hideFingerDrawingToggle => 'Parmakla çizme kilidini sakla';
	@override String get autoDisableFingerDrawingWhenStylusDetected => 'Parmak çizimini otomatik olarak devre dışı bırak';
	@override String get editorPromptRename => 'Notları yeniden adlandırmak için uyar';
	@override String get recentColorsDontSavePresets => 'Ön tanımlı renkleri son kullanılanlara kaydetme';
	@override String get recentColorsLength => 'Kaç tane son kullanılan renk saklanacak';
	@override String get printPageIndicators => 'Sayfa belirteçlerini yazdır';
	@override String get autosave => 'Otomatik kayıt';
	@override String get shapeRecognitionDelay => 'Şekil tanıma gecikmesi';
	@override String get autoStraightenLines => 'Çizgileri otomatik düzleştir';
	@override String get customDataDir => 'Özel not klasörü';
	@override String get slowScreenWhenIdle => 'Dokunulmayınca ekranı yavaşlat';
	@override String get compressOldNotes => 'Eski notları sıkıştır';
	@override String get sentry => 'Hata raporlama';
}

// Path: settings.prefDescriptions
class _Translations$settings$prefDescriptions$tr extends Translations$settings$prefDescriptions$en {
	_Translations$settings$prefDescriptions$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get hyperlegibleFont => 'Atkinson Hyperlegible, görme sorunu yaşayanların okumasını kolaylaştıran bir fonttur';
	@override String get allowInsecureConnections => '(Önerilmez) Uygulamanın kendinden imzalı/güvensiz sertifika kullanan sunuculara bağlanmasına izin verir';
	@override String get preferGreyscale => 'E-mürekkep ekranlar için';
	@override String get editorInvertImports => 'Kapalıyken içe aktarılan dosyalar özgün renklerinde kalır';
	@override String get autoClearWhiteboardOnExit => 'Diğer cihazlarınıza senkronize edilmeye devam edecek';
	@override String get disableEraserAfterUse => 'Silgiyi kullandıktan sonra otomatik olarak kaleme geçer';
	@override String get maxImageSize => 'Bundan daha büyük görseller sıkıştırılacak';
	@override late final _Translations$settings$prefDescriptions$hideFingerDrawing$tr hideFingerDrawing = _Translations$settings$prefDescriptions$hideFingerDrawing$tr._(_root);
	@override String get autoDisableFingerDrawingWhenStylusDetected => 'Kalem algılandığında parmakla çizimi devre dışı bırak';
	@override String get editorPromptRename => 'Notlarınızı daha sonra da yeniden adlandırabilirsiniz';
	@override String get printPageIndicators => 'Çıktılarda sayfa belirteçlerini göster';
	@override String get autosave => 'Kısa bir bekleme sonrasında otomatik kaydet, ya da asla';
	@override String get shapeRecognitionDelay => 'Çizilen şekilleri tanımlama sıklığını belirler';
	@override String get autoStraightenLines => 'Şekil aracını kullanmadığınızda da çizgileri düzleştirir';
	@override String get shouldAlwaysAlertForUpdates => 'Güncelleme mevcut olduğu gibi bana haber ver';
	@override String get slowScreenWhenIdle => 'Okurken pil kazandırır. Ekrana dokunduğun anda yeniden hızlanır';
	@override String get compressOldNotes => 'Bir aydır açılmayan notlar daha az yer kaplar. Hiçbir şey kaybolmaz, her zamanki gibi açılırlar';
	@override late final _Translations$settings$prefDescriptions$sentry$tr sentry = _Translations$settings$prefDescriptions$sentry$tr._(_root);
}

// Path: settings.themeModes
class _Translations$settings$themeModes$tr extends Translations$settings$themeModes$en {
	_Translations$settings$themeModes$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get system => 'Sistem teması';
	@override String get light => 'Aydınlık';
	@override String get dark => 'Karanlık';
}

// Path: settings.layoutSizes
class _Translations$settings$layoutSizes$tr extends Translations$settings$layoutSizes$en {
	_Translations$settings$layoutSizes$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get auto => 'Otomatik';
	@override String get phone => 'Telefon';
	@override String get tablet => 'Tablet';
}

// Path: settings.accentColorPicker
class _Translations$settings$accentColorPicker$tr extends Translations$settings$accentColorPicker$en {
	_Translations$settings$accentColorPicker$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get pickAColor => 'Bir renk seçin';
}

// Path: settings.penTest
class _Translations$settings$penTest$tr extends Translations$settings$penTest$en {
	_Translations$settings$penTest$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Kalem testi';
	@override String get subtitle => 'Kalemin gönderdiği tuş kodlarını gör';
	@override String get instructions => 'Kalemine iki kez dokun; alınan her tuş olayı aşağıda görünür.';
	@override String get clear => 'Temizle';
}

// Path: settings.reset
class _Translations$settings$reset$tr extends Translations$settings$reset$en {
	_Translations$settings$reset$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Ayarı sıfırlamak istiyor musunuz?';
	@override String get button => 'Sıfırla';
}

// Path: settings.customDataDir
class _Translations$settings$customDataDir$tr extends Translations$settings$customDataDir$en {
	_Translations$settings$customDataDir$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get cancel => 'İptal';
	@override String get select => 'Seç';
	@override String get mustBeEmpty => 'Seçilen klasör boş olmalı';
	@override String get mustBeDoneSyncing => 'Klasörü değiştirmeden önce senkronizasyonun tamamlandığından emin olun';
	@override String get unsupported => 'Bu özellik anlık olarak sadece geliştiriciler için. Kullanımı muhtemel veri kaybına sebep olur.';
}

// Path: backup.status
class _Translations$backup$status$tr extends Translations$backup$status$en {
	_Translations$backup$status$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Son yedek';
	@override String get never => 'Henüz yedek alınmadı';
	@override String complete({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('tr'))(n,
		one: '${n} not yedeklendi',
		other: '${n} not yedeklendi',
	);
	@override String get incomplete => 'Eksik: bazı notlar okunamadı ve bu yedekte yok:';
	@override String get failed => 'Son yedekleme başarısız oldu';
	@override String lastComplete({required Object date}) => 'Son eksiksiz yedek: ${date}';
	@override String andMore({required Object n}) => 've ${n} not daha';
}

// Path: backup.phases
class _Translations$backup$phases$tr extends Translations$backup$phases$en {
	_Translations$backup$phases$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get preparing => 'Hazırlanıyor…';
	@override String get copying => 'Notlar yedekleniyor ve kontrol ediliyor…';
	@override String get uploading => 'Google Drive\'a yükleniyor…';
	@override String get downloading => 'Google Drive\'dan indiriliyor…';
	@override String get restoring => 'Geri yükleniyor…';
}

// Path: backup.schedule
class _Translations$backup$schedule$tr extends Translations$backup$schedule$en {
	_Translations$backup$schedule$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Otomatik yedekleme';
	@override String get label => 'Otomatik yedekle';
	@override String get description => 'Yalnızca bir şey değiştiyse. Sistem uygulamayı arka planda durdurursa yedek, uygulamayı bir sonraki açışınızda alınır.';
	@override String get disabled => 'Kapalı';
	@override String get daily => 'Günlük';
	@override String get weekly => 'Haftalık';
	@override String get onlyOnWifi => 'Yalnızca Wi-Fi\'da yükle';
	@override String get onlyOnWifiDescription => 'Cihazdaki yedekler için bağlantı gerekmez';
	@override String get keep => 'Saklanacak yedek sayısı';
	@override String get keepDescription => 'Eskiler, yeni yedek kontrol edildikten sonra silinir';
}

// Path: backup.drive
class _Translations$backup$drive$tr extends Translations$backup$drive$en {
	_Translations$backup$drive$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Google Drive';
	@override String get notConfigured => 'Google Drive bu sürümde ayarlanmamış';
	@override String get notConfiguredDescription => 'Yedekler yalnızca bu cihazda saklanır. Başka bir yere kaydetmek için "Kopyasını kaydet"i kullanın.';
	@override String get signIn => 'Google ile oturum aç';
	@override String get signInDescription => 'Tarayıcınızı açar. Sonraki yedekler Google Drive\'ınıza yüklenir.';
	@override String get signingIn => 'Oturum açmayı tarayıcınızda tamamlayın';
	@override String get signedInAs => 'Oturum açık';
	@override String get signOut => 'Oturumu kapat';
	@override String get signOutDescription => 'Google Drive\'daki yedekler silinmez';
	@override String get notEncrypted => 'Google Drive\'daki yedekler uygulama tarafından şifrelenmez. Google hesabınıza erişebilen herkes onları okuyabilir.';
	@override String lastUpload({required Object date}) => 'Son yükleme: ${date}';
	@override String get neverUploaded => 'Henüz bir şey yüklenmedi';
	@override String get waiting => 'Son yedek yüklenmeyi bekliyor';
	@override String uploadFailed({required Object reason}) => 'Son yedek yüklenemedi: ${reason}';
	@override String get uploadNow => 'Şimdi yükle';
	@override String get noWifi => 'Wi-Fi bağlantısı yok. Bağlantı kurulunca yedek yüklenecek.';
}

// Path: backup.list
class _Translations$backup$list$tr extends Translations$backup$list$en {
	_Translations$backup$list$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get local => 'Bu cihazdaki yedekler';
	@override String get localDescription => 'Uygulamayı kaldırırsanız veya verilerini silerseniz bunlar da silinir';
	@override String get noLocal => 'Bu cihazda yedek yok';
	@override String get remote => 'Google Drive\'daki yedekler';
	@override String get noRemote => 'Google Drive\'da yedek yok';
	@override String get loading => 'Yükleniyor…';
	@override String get retry => 'Tekrar dene';
	@override String notes({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('tr'))(n,
		one: '${n} not',
		other: '${n} not',
	);
	@override String get incomplete => 'eksik';
	@override String get options => 'Yedek seçenekleri';
	@override String get restore => 'Geri yükle';
	@override String get saveCopy => 'Kopyasını kaydet';
	@override String get delete => 'Sil';
	@override String confirmDelete({required Object date}) => '${date} tarihli yedek silinsin mi? Notlarınız etkilenmez.';
	@override String get fromFile => 'Dosyadan geri yükle';
	@override String get fromFileDescription => 'Daha önce kaydedilmiş bir yedek ZIP\'i seçin';
}

// Path: backup.restore
class _Translations$backup$restore$tr extends Translations$backup$restore$en {
	_Translations$backup$restore$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Notları geri yükle';
	@override String madeOn({required Object date}) => '${date} tarihli yedek';
	@override String get explanation => 'Mevcut notlarınız hiçbir zaman değiştirilmez. Aynısı zaten varsa not atlanır; aynı adda farklı bir not varsa yedekteki, yanına numarayla eklenir, örneğin "Not (2)".';
	@override String get incompleteBackup => 'Bu yedek eksik; şu notlar içinde yok';
	@override String get empty => 'Bu yedekte hiç not yok';
	@override String get selectAll => 'Tümünü seç';
	@override String restoreAll({required Object n}) => 'Tümünü geri yükle (${n})';
	@override String restoreSelected({required Object n}) => 'Seçilenleri geri yükle (${n})';
	@override String get done => 'Geri yükleme bitti';
	@override String restored({required Object n}) => 'Geri yüklenen: ${n}';
	@override String renamed({required Object n}) => 'Yeni adla geri yüklenen: ${n}';
	@override String identical({required Object n}) => 'Zaten güncel olan: ${n}';
	@override String failed({required Object n}) => 'Geri yüklenemeyen: ${n}';
}

// Path: backup.errors
class _Translations$backup$errors$tr extends Translations$backup$errors$en {
	_Translations$backup$errors$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get busy => 'Başka bir yedekleme veya geri yükleme sürüyor. Birazdan tekrar deneyin.';
	@override String get noNotes => 'Yedeklenecek not yok.';
	@override String get folderUnavailable => 'Not klasörü okunamadı.';
	@override String get noSpace => 'Cihazda yeterli boş alan yok.';
	@override String get verificationFailed => 'Yeni yedek bozuk çıktı ve silindi. Önceki yedekler duruyor.';
	@override String get notABackup => 'Bu dosya bu uygulamanın yedeği değil veya yarım kalmış.';
	@override String get damaged => 'Bu yedek bozuk.';
	@override String get unsafe => 'Bu dosyada güvenli olmayan dosya adları var, bu yüzden açılmadı.';
	@override String get tooLarge => 'Bu yedek izin verilenden büyük.';
	@override String get newerVersion => 'Bu yedek uygulamanın daha yeni bir sürümüyle alınmış. Önce uygulamayı güncelleyin.';
	@override String get other => 'Bir şeyler ters gitti. Ayrıntılar ayarlardaki günlüklerde.';
}

// Path: backup.driveErrors
class _Translations$backup$driveErrors$tr extends Translations$backup$driveErrors$en {
	_Translations$backup$driveErrors$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get signInNeeded => 'Lütfen Google\'da yeniden oturum açın.';
	@override String get cancelled => 'İptal edildi.';
	@override String get network => 'Google Drive\'a ulaşılamadı. İnternet bağlantınızı kontrol edin.';
	@override String get quotaExceeded => 'Google Drive alanınız dolu.';
	@override String get corrupted => 'Dosya aktarılırken bozuldu. Lütfen tekrar deneyin.';
	@override String get other => 'Google Drive bir hata bildirdi. Daha sonra tekrar deneyin.';
}

// Path: login.form
class _Translations$login$form$tr extends Translations$login$form$en {
	_Translations$login$form$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override TextSpan agreeToPrivacyPolicy({required InlineSpanBuilder linkToPrivacyPolicy}) => TextSpan(children: [
		const TextSpan(text: 'Giriş yaparak '),
		linkToPrivacyPolicy('Gizlilik Politikasını'),
		const TextSpan(text: ' kabul edersiniz.'),
	]);
}

// Path: login.status
class _Translations$login$status$tr extends Translations$login$status$en {
	_Translations$login$status$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get loggedOut => 'Çıkış yapıldı';
	@override String get tapToLogin => 'Nextcloud oturumu açmak için tıklayın';
	@override String hi({required Object u}) => 'Merhaba, ${u}!';
	@override String get almostDone => 'Senkronizasyona hazırız, giriş yapmayı tamamlamak için tıklayın';
	@override String get loggedIn => 'Nextcloud\'a giriş yapıldı';
}

// Path: login.ncLoginStep
class _Translations$login$ncLoginStep$tr extends Translations$login$ncLoginStep$en {
	_Translations$login$ncLoginStep$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get whereToStoreData => 'Verilerinizi nerede saklamak istediğinizi seçin:';
	@override String get saberNcServer => 'Saber\'ın resmi Nextcloud sunucus';
	@override String get otherNcServer => 'Diğer Nextcloud sunucusu';
	@override String get serverUrl => 'Sunucu URL\'i';
	@override String get loginWithSaber => 'Saber ile giriş yap';
	@override String get loginWithNextcloud => 'Nextcloud ile giriş yap';
	@override late final _Translations$login$ncLoginStep$loginFlow$tr loginFlow = _Translations$login$ncLoginStep$loginFlow$tr._(_root);
}

// Path: login.encLoginStep
class _Translations$login$encLoginStep$tr extends Translations$login$encLoginStep$en {
	_Translations$login$encLoginStep$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get enterEncPassword => 'Verilerinizi korumak için lütfen şifreleme parolanızı girin:';
	@override String get newToSaber => 'Saber\'da ilk seferiniz mi? Yeni bir şifreleme parolası girin.';
	@override String get encPassword => 'Şifreleme parolası';
	@override String get encFaqTitle => 'Sıkça sorulan sorular';
	@override String get wrongEncPassword => 'Verilen parola ile şifre çözülemedi. Lütfen parolayı tekrar girin.';
	@override String get connectionFailed => 'Sunucuya bağlanılamadı. Lütfen daha sonra tekrar deneyin.';
	@override List<dynamic> get encFaq => [
		_Translations$login$encLoginStep$encFaq$0$tr._(_root),
		_Translations$login$encLoginStep$encFaq$1$tr._(_root),
		_Translations$login$encLoginStep$encFaq$2$tr._(_root),
	];
}

// Path: profile.quickLinks
class _Translations$profile$quickLinks$tr extends Translations$profile$quickLinks$en {
	_Translations$profile$quickLinks$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get serverHomepage => 'Sunucu anasayfası';
	@override String get deleteAccount => 'Hesabı sil';
}

// Path: profile.faq.0
class _Translations$profile$faq$0$tr extends Translations$profile$faq$0$en {
	_Translations$profile$faq$0$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Çıkış yaparsam notlarımı kaybedecek miyim?';
	@override String get a => 'Hayır. Notlarınız hem cihazınızda hem de sunucuda tutuluyor olacak. Siz tekrardan giriş yapana dek notlarınız senkronize edilmeyecek. Veri kaybı yaşamamak için çıkış yapmadan önce senkronizasyonun tamamlandığından emin olun (ana sayfada senkronizasyon ilerlemesini görebilirsiniz).';
}

// Path: profile.faq.1
class _Translations$profile$faq$1$tr extends Translations$profile$faq$1$en {
	_Translations$profile$faq$1$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Nextcloud parolamı nasıl değiştirebilirim?';
	@override String get a => 'Sunucu websitesine gidin ve hesabınıza giriş yapın. Arayüzde Ayarlar > Güvenlik > Parola değiştir yolunu takip edin. Parolanızı değiştirdikten sonra uygulamadan çıkış yapıp tekrardan giriş yapmanız gerekecek.';
}

// Path: profile.faq.2
class _Translations$profile$faq$2$tr extends Translations$profile$faq$2$en {
	_Translations$profile$faq$2$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Şifreleme parolamı nasıl değiştirebilirim?';
	@override String get a => '"1. Uygulamadan çıkış yap. Veri kaybı yaşamamak için çıkış yapmadan önce senkronizasyonun tamamlandığından emin olun (ana sayfada senkronizasyon ilerlemesini görebilirsiniz)."\n2. Sunucu websitesine gidin ve \'Saber\' klasörünü silin. Bu sunucudaki tüm notları silecek.\n"3. Uygulamaya giriş yap. Tekrar giriş yaparken yeni şifreleme parolanızı belirleyebilirsiniz.\n4. Diğer cihazlarınızda da uygulamadan çıkış yapıp tekrar giriş yapmayı unutmayın.';
}

// Path: profile.faq.3
class _Translations$profile$faq$3$tr extends Translations$profile$faq$3$en {
	_Translations$profile$faq$3$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Hesabımı nasıl silebilirim?';
	@override String get a => 'Üstte yer alan "${_root.profile.quickLinks.deleteAccount}" butonuna tıklayın, gerekirse giriş yapın.\nEğer resmi Saber sunucusunu kullanıyorsanız hesabınız 1 haftalık bekleme süresinden sonra silinecek. adilhanney@disroot.org adresinden benimle iletişime geçerek silinme talebini iptal edebilirsiniz.\nEğer üçüncü parti bir sunucu kullanıyorsanız hesabınızı silme seçeneği sunulmuyor olabilir: daha fazla bilgi için ilgili sunucunun gizlilik politikasını inceleyin.';
}

// Path: editor.toolbar
class _Translations$editor$toolbar$tr extends Translations$editor$toolbar$en {
	_Translations$editor$toolbar$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get move => 'Araç çubuğunu taşımak için sürükle';
	@override String get eraser => 'Silgi';
	@override String get toggleColors => 'Renklere geç (Ctrl C)';
	@override String get select => 'Seç';
	@override String get toggleEraser => 'Silgiyi aktifleştir (Ctrl E)';
	@override String get photo => 'Fotoğraf';
	@override String get text => 'Metin';
	@override String get toggleFingerDrawing => 'Parmakla çizimi aktifleştir (Ctrl F)';
	@override String get undo => 'Geri al';
	@override String get redo => 'Yeniden yap';
	@override String get export => 'Dışa aktar (Ctrl Shift S)';
	@override String get exportAs => 'Farklı formatta dışa aktar:';
	@override String get fullscreen => 'Tam ekrana geç (F11)';
}

// Path: editor.pens
class _Translations$editor$pens$tr extends Translations$editor$pens$en {
	_Translations$editor$pens$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get fountainPen => 'Dolma kalem';
	@override String get ballpointPen => 'Tükenmez kalem';
	@override String get feltTipPen => 'Keçeli kalem';
	@override String get brushPen => 'Fırça';
	@override String get highlighter => 'İşaretleme kalemi';
	@override String get pencil => 'Kalem';
	@override String get shapePen => 'Şekil kalemi';
	@override String get laserPointer => 'Lazer işaretçi';
}

// Path: editor.penOptions
class _Translations$editor$penOptions$tr extends Translations$editor$penOptions$en {
	_Translations$editor$penOptions$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get size => 'Boyut';
	@override String get opacity => 'Saydamlık';
	@override String get straightLine => 'Düz çizgi';
	@override String get addFavourite => 'Favorilere ekle';
	@override String get removeFavourite => 'Favorilerden çıkar';
	@override String get showFavourites => 'Favori çubuğunu göster';
	@override String favourite({required Object pen, required Object size}) => 'Favori ${pen}, boyut ${size}. Kaldırmak için basılı tut.';
}

// Path: editor.lasso
class _Translations$editor$lasso$tr extends Translations$editor$lasso$en {
	_Translations$editor$lasso$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get selectImages => 'Görselleri seç';
}

// Path: editor.colors
class _Translations$editor$colors$tr extends Translations$editor$colors$en {
	_Translations$editor$colors$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get colorPicker => 'Renk seçici';
	@override String customBrightnessHue({required Object b, required Object h}) => 'Seçili ${b} ${h}';
	@override String customHue({required Object h}) => 'Seçili ${h}';
	@override String get dark => 'karanlık';
	@override String get light => 'aydınlık';
	@override String get black => 'Siyah';
	@override String get darkGrey => 'Koyu gri';
	@override String get grey => 'Gri';
	@override String get lightGrey => 'Açık gri';
	@override String get white => 'Beyaz';
	@override String get red => 'Kırmızı';
	@override String get green => 'Yeşil';
	@override String get cyan => 'Turkuaz';
	@override String get blue => 'Mavi';
	@override String get yellow => 'Sarı';
	@override String get purple => 'Mor';
	@override String get pink => 'Pembe';
	@override String get orange => 'Turuncu';
	@override String get pastelRed => 'Pastel kırmızı';
	@override String get pastelOrange => 'Pastel turuncu';
	@override String get pastelYellow => 'Pastel sarı';
	@override String get pastelGreen => 'Pastel yeşil';
	@override String get pastelCyan => 'Pastel camgöbeği';
	@override String get pastelBlue => 'Pastel mavi';
	@override String get pastelPurple => 'Pastel mor';
	@override String get pastelPink => 'Pastel pembe';
}

// Path: editor.imageOptions
class _Translations$editor$imageOptions$tr extends Translations$editor$imageOptions$en {
	_Translations$editor$imageOptions$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Görüntü ayarları';
	@override String get invertible => '(Rengi) Tersine çevrilebilir';
	@override String get download => 'İndir';
	@override String get setAsBackground => 'Arkaplan olarak ayarla';
	@override String get removeAsBackground => 'Arkaplanı kaldır';
	@override String get delete => 'Sil';
}

// Path: editor.selectionBar
class _Translations$editor$selectionBar$tr extends Translations$editor$selectionBar$en {
	_Translations$editor$selectionBar$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get hint => 'Seçmek için çevresini çizin';
	@override String get delete => 'Sil';
	@override String get duplicate => 'Çoğalt';
}

// Path: editor.menu
class _Translations$editor$menu$tr extends Translations$editor$menu$en {
	_Translations$editor$menu$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get pageOptions => 'Sayfa seçenekleri';
	@override String clearPage({required Object page, required Object totalPages}) => '${page}/${totalPages} numaralı sayfayı temizle';
	@override String get clearAllPages => 'Tüm sayfaları temizle';
	@override String get insertPage => 'Aşağıya sayfa ekle';
	@override String get duplicatePage => 'Sayfayı çoğalt';
	@override String get deletePage => 'Sayfayı sil';
	@override String get lineHeight => 'Satır aralığı';
	@override String get lineHeightDescription => 'Klavye girişi olan notların metin boyutunu da kontrol eder';
	@override String get lineThickness => 'Çizgi kalınlığı';
	@override String get lineThicknessDescription => 'Arka çizgi kalınlığı';
	@override String get backgroundImageFit => 'Arkaplan görüntüsünü sığdır';
	@override String get backgroundPattern => 'Arkaplan deseni';
	@override String get import => 'İçe aktar';
	@override String get watchServer => 'Sunucudaki değişiklikleri izle';
	@override String get watchServerReadOnly => 'Sunucu izlenirken düzenleme yapılamaz';
	@override late final _Translations$editor$menu$boxFits$tr boxFits = _Translations$editor$menu$boxFits$tr._(_root);
	@override late final _Translations$editor$menu$bgPatterns$tr bgPatterns = _Translations$editor$menu$bgPatterns$tr._(_root);
}

// Path: editor.photoPdfError
class _Translations$editor$photoPdfError$tr extends Translations$editor$photoPdfError$en {
	_Translations$editor$photoPdfError$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Hata';
	@override String get message => 'PDF dosyaları görsel olarak eklenemez. "${_root.editor.menu.import} > PDF" özelliğini kullanınız.';
}

// Path: editor.readOnlyBanner
class _Translations$editor$readOnlyBanner$tr extends Translations$editor$readOnlyBanner$en {
	_Translations$editor$readOnlyBanner$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Yalnızca okunabilir mod';
	@override String get watchingServer => 'Şu an sunucudaki güncellemeler için bekliyorsunuz. Bu modda düzenleme devre dışıdır.';
	@override String get corrupted => 'Not açılamadı. Bozulmuş veya hala indirilmekte olabilir.';
}

// Path: editor.versionTooNew
class _Translations$editor$versionTooNew$tr extends Translations$editor$versionTooNew$en {
	_Translations$editor$versionTooNew$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Bu not uygulamanın daha yeni bir sürümünde düzenlenmiş';
	@override String get subtitle => 'Bu notu düzenlemek veri kaybına sebep olabilir. Bunu görmezden gelerek düzenlemek ister misiniz?';
	@override String get allowEditing => 'Düzenlemeye izin ver';
}

// Path: editor.quill
class _Translations$editor$quill$tr extends Translations$editor$quill$en {
	_Translations$editor$quill$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get typeSomething => 'Buraya bir şey yaz…';
}

// Path: editor.eraserOptions
class _Translations$editor$eraserOptions$tr extends Translations$editor$eraserOptions$en {
	_Translations$editor$eraserOptions$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get wholeStrokes => 'Tüm çizgiyi sil';
	@override String get onlyHighlighter => 'Yalnızca fosforluyu sil';
	@override String get clearStrokes => 'Yazıları temizle';
	@override String get clearStrokesDescription => 'Bu sayfadaki tüm çizimler silinecek. Resimler ve metinler kalacak.';
}

// Path: editor.textBox
class _Translations$editor$textBox$tr extends Translations$editor$textBox$en {
	_Translations$editor$textBox$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get move => 'Metin kutusunu taşı';
	@override String get resize => 'Genişliği değiştir';
	@override String get smaller => 'Yazıyı küçült';
	@override String get larger => 'Yazıyı büyüt';
	@override String get color => 'Yazı rengi';
	@override String get bold => 'Kalın';
	@override String get delete => 'Metin kutusunu sil';
}

// Path: editor.navigation
class _Translations$editor$navigation$tr extends Translations$editor$navigation$en {
	_Translations$editor$navigation$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Yer imleri ve içindekiler';
	@override String get bookmarks => 'Yer imleri';
	@override String get contents => 'İçindekiler';
	@override String get addBookmark => 'Bu sayfaya yer imi ekle';
	@override String get removeBookmark => 'Yer imini kaldır';
	@override String get renameBookmark => 'Yer imini yeniden adlandır';
	@override String get bookmarkName => 'Ad (isteğe bağlı)';
	@override String get noBookmarks => 'Bu notta henüz yer imi yok';
	@override String page({required Object page}) => 'Sayfa ${page}';
	@override String get goToPage => 'Sayfaya git';
	@override String pageRange({required Object total}) => '1 ile ${total} arasında bir sayı girin';
	@override String pdf({required Object n}) => 'PDF ${n}';
	@override String get noContents => 'Bu PDF\'in içindekiler tablosu yok';
	@override String get noPdf => 'Bu notta PDF yok';
	@override String get loadFailed => 'İçindekiler tablosu okunamadı';
}

// Path: editor.tape
class _Translations$editor$tape$tr extends Translations$editor$tape$en {
	_Translations$editor$tape$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get tape => 'Bant';
	@override String get color => 'Bant rengi';
	@override String get hint => 'Bir şeyi kapatmak için sürükleyin. Açmak veya kapatmak için banda dokunun.';
	@override String get coverAll => 'Tüm bantları kapat';
	@override String get revealAll => 'Tüm bantları aç';
}

// Path: editor.hud
class _Translations$editor$hud$tr extends Translations$editor$hud$en {
	_Translations$editor$hud$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get unlockZoom => 'Yakınlaştırma kilidini aç';
	@override String get lockZoom => 'Yakınlaştırmayı kilitle';
	@override String get unlockSingleFingerPan => 'Tek parmakla kaydırma kilidini aç';
	@override String get lockSingleFingerPan => 'Tek parmakla kaydırmayı kilitle';
	@override String get unlockAxisAlignedPan => 'Yatay ve dikey hareket kilidini aç';
	@override String get lockAxisAlignedPan => 'Yatay ve dikey hareketi kilitle';
}

// Path: editor.tabs
class _Translations$editor$tabs$tr extends Translations$editor$tabs$en {
	_Translations$editor$tabs$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get newNote => 'Yeni not';
	@override String get closeTab => 'Sekmeyi kapat';
	@override String get saveFailed => 'Bu not kaydedilemedi, bu yüzden açık kalıyor. Depolamayı kontrol edip tekrar deneyin.';
	@override String get noteNotFound => 'Bu not artık yok, bu yüzden sekmesi kapatıldı.';
	@override String get noteRemoved => 'Bu not taşındı veya silindi, bu yüzden sekmesi kapatıldı.';
}

// Path: bulkImport.errors
class _Translations$bulkImport$errors$tr extends Translations$bulkImport$errors$en {
	_Translations$bulkImport$errors$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get unreadable => 'Dosya okunamadı veya kaydedilemedi.';
	@override String get corrupt => 'Dosya bozuk.';
	@override String get encrypted => 'Dosya parola korumalı. Parolayı kaldırıp tekrar deneyin.';
	@override String get empty => 'Dosyada sayfa yok.';
	@override String get missingAssets => 'Bu notun görselleri veya PDF\'leri eksik. Bunun yerine notu .sba dosyası olarak dışa aktarın.';
	@override String get tooNew => 'Bu not uygulamanın daha yeni bir sürümüyle oluşturulmuş.';
	@override String get noSpace => 'Yeterli boş depolama alanı yok.';
	@override String get failed => 'Bir sorun oluştu.';
}

// Path: storage.categories
class _Translations$storage$categories$tr extends Translations$storage$categories$en {
	_Translations$storage$categories$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get notes => 'El yazıları';
	@override String get assets => 'Notlardaki görseller ve PDF\'ler';
	@override String get covers => 'Not kapakları';
	@override String get trash => 'Son silinenler';
	@override String get temporary => 'Geçici dosyalar';
	@override String get backups => 'Bu cihazdaki yedekler';
	@override String get other => 'Not klasöründeki diğer dosyalar';
}

// Path: storage.cleanUp
class _Translations$storage$cleanUp$tr extends Translations$storage$cleanUp$en {
	_Translations$storage$cleanUp$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get title => 'Temizlik';
	@override String get nothing => 'Temizlenecek kullanılmayan dosya yok.';
	@override String covers({required Object n}) => 'Artık olmayan notların kapakları: ${n}';
	@override String temporary({required Object n}) => 'Geride kalan eski geçici dosyalar: ${n}';
	@override String parts({required Object n}) => 'Notu bulunamayan görseller ve PDF\'ler: ${n}';
	@override String partsHint({required Object days}) => 'Bunlar bir nottan geriye kalan tek şey olabilir. Seçerseniz Son silinenler\'e taşınır ve ${days} gün sonra kalıcı olarak silinir.';
	@override String canBeFreed({required Object size}) => 'Boşaltılabilecek alan: ${size}';
	@override String get button => 'Temizle';
	@override String confirmDelete({required Object size}) => 'Kullanılmayan dosyalar kalıcı olarak silinecek. Boşalacak alan: ${size}. Notlarınız etkilenmez.';
	@override String confirmParts({required Object n}) => 'Son silinenler\'e taşınacak, notu bulunamayan görseller ve PDF\'ler: ${n}';
	@override String freed({required Object size}) => 'Boşaltılan alan: ${size}';
	@override String moved({required Object n}) => 'Son silinenler\'e taşınan: ${n}';
	@override String skipped({required Object n}) => 'Kullanılıyor olabileceği için dokunulmayan: ${n}';
	@override String failed({required Object n}) => 'Temizlenemeyen: ${n}';
}

// Path: flashcards.answers
class _Translations$flashcards$answers$tr extends Translations$flashcards$answers$en {
	_Translations$flashcards$answers$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get again => 'Tekrar';
	@override String get hard => 'Zor';
	@override String get good => 'İyi';
	@override String get easy => 'Kolay';
}

// Path: sentry.consent.description
class _Translations$sentry$consent$description$tr extends Translations$sentry$consent$description$en {
	_Translations$sentry$consent$description$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get question => 'Öngörülemeyen hataları otomatik olarak raporlamak ister misiniz? Bu sorunları tanımamıza ve çzömemize destek olur.';
	@override String get scope => 'Raporlar cihazınız ve aldığınız hata hakkında bilgi içerir. Kişisel verilerin filtrelenmesi için elimizden geleni yapmamıza rağmen bir kısmı raporlarda kalabilir.';
	@override String get currentlyOff => 'Eğer onaylarsanız hata raporlama uygulama tekrar başlatıldığı zaman aktif hale gelecek.';
	@override String get currentlyOn => 'Eğer onayınızı geri çekerseniz rapor gönderiminin devre dışı kalması için uygulamayı yeniden başlatın.';
	@override TextSpan learnMoreInPrivacyPolicy({required InlineSpanBuilder link}) => TextSpan(children: [
		const TextSpan(text: 'Daha fazlası '),
		link('privacy policy'),
		const TextSpan(text: '\'de öğrenin.'),
	]);
}

// Path: sentry.consent.answers
class _Translations$sentry$consent$answers$tr extends Translations$sentry$consent$answers$en {
	_Translations$sentry$consent$answers$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get yes => 'Onayla';
	@override String get no => 'Onaylama';
	@override String get later => 'Daha sonra sor';
}

// Path: settings.prefDescriptions.hideFingerDrawing
class _Translations$settings$prefDescriptions$hideFingerDrawing$tr extends Translations$settings$prefDescriptions$hideFingerDrawing$en {
	_Translations$settings$prefDescriptions$hideFingerDrawing$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get shown => 'Yanlışlıkla değiştirilmesini engeller';
	@override String get fixedOn => 'Parmakla çizim izni verildi ve sabitlendi';
	@override String get fixedOff => 'Parmakla çizim izni verilmedi ve sabitlendi';
}

// Path: settings.prefDescriptions.sentry
class _Translations$settings$prefDescriptions$sentry$tr extends Translations$settings$prefDescriptions$sentry$en {
	_Translations$settings$prefDescriptions$sentry$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get active => 'Aktif';
	@override String get inactive => 'Devre dışı';
	@override String get activeUntilRestart => 'Uygulama tekrar başlatılana kadar aktif';
	@override String get inactiveUntilRestart => 'Uygulama tekrar başlatılana kadar devre dışı';
}

// Path: login.ncLoginStep.loginFlow
class _Translations$login$ncLoginStep$loginFlow$tr extends Translations$login$ncLoginStep$loginFlow$en {
	_Translations$login$ncLoginStep$loginFlow$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get pleaseAuthorize => 'Lütfen Saber\'ın Nextcloud hesabınıza erişmesine izin verin';
	@override String get followPrompts => 'Lütfen Nextcloud arayüzündeki aşamaları takip edin';
	@override String get browserDidntOpen => 'Giriş sayfası açılmadıysa buraya tıklayın';
}

// Path: login.encLoginStep.encFaq.0
class _Translations$login$encLoginStep$encFaq$0$tr extends Translations$login$encLoginStep$encFaq$0$en {
	_Translations$login$encLoginStep$encFaq$0$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Şifreleme parolası nedir? Neden iki parola kullanıyorum?';
	@override String get a => 'Nextcloud parolası bulutta oturum açmak için kullanılıyor. Şifreleme parolası ise verilerinizi buluta aktarmadan önce gizlemek için kullanılıyor.\nEğer birisi Nextcloud hesabınızı ele geçirseydi bile notlarınız güvenli ve şifreli kalmaya devam edecekti. Böylece ikinci bir güvenlik katmanı sağlamış oluyoruz.\nBuluttaki verilerinize, şifreleme parolası olmayan kimse erişemez; dolayısıyla bu parolayı kaybetmeniz durumunda siz de erişemezsiniz.';
}

// Path: login.encLoginStep.encFaq.1
class _Translations$login$encLoginStep$encFaq$1$tr extends Translations$login$encLoginStep$encFaq$1$en {
	_Translations$login$encLoginStep$encFaq$1$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Henüz bir şifreleme parolası belirlemedim. Nereden alacağım?';
	@override String get a => 'Yeni bir şifreleme parolası belirleyip yukarıya yazın.\nUygulama şifreleme anahtarını bu parolayı kullanarak üretecek.';
}

// Path: login.encLoginStep.encFaq.2
class _Translations$login$encLoginStep$encFaq$2$tr extends Translations$login$encLoginStep$encFaq$2$en {
	_Translations$login$encLoginStep$encFaq$2$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get q => 'Nextcloud parolamla şifreleme parolam aynı olabilir mi?';
	@override String get a => 'Evet fakat unutmayın ki bu durumda Nextcloud parolanıza sahip herhangi birisi notlarınıza da erişebilir.';
}

// Path: editor.menu.boxFits
class _Translations$editor$menu$boxFits$tr extends Translations$editor$menu$boxFits$en {
	_Translations$editor$menu$boxFits$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get fill => 'Yaydır';
	@override String get cover => 'Kapla';
	@override String get contain => 'İçer';
}

// Path: editor.menu.bgPatterns
class _Translations$editor$menu$bgPatterns$tr extends Translations$editor$menu$bgPatterns$en {
	_Translations$editor$menu$bgPatterns$tr._(TranslationsTr root) : this._root = root, super.internal(root);

	final TranslationsTr _root; // ignore: unused_field

	// Translations
	@override String get none => 'Boş';
	@override String get college => 'Std. çizgili defter';
	@override String get collegeRtl => 'Std. çizgili defter (Tersine çevrik)';
	@override String get lined => 'Çizgili';
	@override String get grid => 'Kareli';
	@override String get dots => 'Noktalı';
	@override String get staffs => 'Porte (müzik)';
	@override String get tablature => 'Nota kağıdı';
	@override String get cornell => 'Cornell not şablonu';
}
