///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

part of 'strings.g.dart';

// Path: <root>
typedef TranslationsEn = Translations; // ignore: unused_element
class Translations with BaseTranslations<AppLocale, Translations> {
	/// Returns the current translations of the given [context].
	///
	/// Usage:
	/// final t = Translations.of(context);
	static Translations of(BuildContext context) => InheritedLocaleData.of<AppLocale, Translations>(context).translations;

	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	Translations({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  _meta = meta ?? TranslationMetadata(
		    locale: AppLocale.en,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  );

	/// Metadata for the translations of <en>.
	final TranslationMetadata<AppLocale, Translations> _meta;
	@override TranslationMetadata<AppLocale, Translations> get $meta => _meta;

	late final Translations _root = this; // ignore: unused_field

	Translations $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => Translations(meta: meta ?? this.$meta);

	// Translations
	late final Translations$common$en common = Translations$common$en.internal(_root);
	late final Translations$home$en home = Translations$home$en.internal(_root);
	late final Translations$sentry$en sentry = Translations$sentry$en.internal(_root);
	late final Translations$settings$en settings = Translations$settings$en.internal(_root);
	late final Translations$backup$en backup = Translations$backup$en.internal(_root);
	late final Translations$logs$en logs = Translations$logs$en.internal(_root);
	late final Translations$login$en login = Translations$login$en.internal(_root);
	late final Translations$profile$en profile = Translations$profile$en.internal(_root);
	late final Translations$appInfo$en appInfo = Translations$appInfo$en.internal(_root);
	late final Translations$update$en update = Translations$update$en.internal(_root);
	late final Translations$editor$en editor = Translations$editor$en.internal(_root);
	late final Translations$wordImport$en wordImport = Translations$wordImport$en.internal(_root);
	late final Translations$mcp$en mcp = Translations$mcp$en.internal(_root);
	late final Translations$bulkImport$en bulkImport = Translations$bulkImport$en.internal(_root);
	late final Translations$mergeNotes$en mergeNotes = Translations$mergeNotes$en.internal(_root);
	late final Translations$storage$en storage = Translations$storage$en.internal(_root);
	late final Translations$noteSearch$en noteSearch = Translations$noteSearch$en.internal(_root);
	late final Translations$flashcards$en flashcards = Translations$flashcards$en.internal(_root);
}

// Path: common
class Translations$common$en {
	Translations$common$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Done'
	String get done => 'Done';

	/// en: 'Continue'
	String get continueBtn => 'Continue';

	/// en: 'Cancel'
	String get cancel => 'Cancel';
}

// Path: home
class Translations$home$en {
	Translations$home$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$home$tabs$en tabs = Translations$home$tabs$en.internal(_root);
	late final Translations$home$titles$en titles = Translations$home$titles$en.internal(_root);
	late final Translations$home$tooltips$en tooltips = Translations$home$tooltips$en.internal(_root);
	late final Translations$home$create$en create = Translations$home$create$en.internal(_root);
	late final Translations$home$library$en library = Translations$home$library$en.internal(_root);

	/// en: 'Welcome'
	String get welcome => 'Welcome';

	/// en: 'The file you selected is not supported. Please select an sbn, sbn2, sba, or pdf file.'
	String get invalidFormat => 'The file you selected is not supported. Please select an sbn, sbn2, sba, or pdf file.';

	/// en: 'No files found'
	String get noFiles => 'No files found';

	/// en: 'No preview available'
	String get noPreviewAvailable => 'No preview available';

	/// en: 'Tap the + button to create a new note'
	String get createNewNote => 'Tap the + button to create a new note';

	/// en: 'Go back to the previous folder'
	String get backFolder => 'Go back to the previous folder';

	late final Translations$home$newFolder$en newFolder = Translations$home$newFolder$en.internal(_root);
	late final Translations$home$renameNote$en renameNote = Translations$home$renameNote$en.internal(_root);
	late final Translations$home$moveNote$en moveNote = Translations$home$moveNote$en.internal(_root);

	/// en: 'Delete note'
	String get deleteNote => 'Delete note';

	late final Translations$home$deleteNoteDialog$en deleteNoteDialog = Translations$home$deleteNoteDialog$en.internal(_root);
	late final Translations$home$trash$en trash = Translations$home$trash$en.internal(_root);
	late final Translations$home$renameFolder$en renameFolder = Translations$home$renameFolder$en.internal(_root);
	late final Translations$home$deleteFolder$en deleteFolder = Translations$home$deleteFolder$en.internal(_root);
	late final Translations$home$sort$en sort = Translations$home$sort$en.internal(_root);
	late final Translations$home$layout$en layout = Translations$home$layout$en.internal(_root);
}

// Path: sentry
class Translations$sentry$en {
	Translations$sentry$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$sentry$consent$en consent = Translations$sentry$consent$en.internal(_root);
}

// Path: settings
class Translations$settings$en {
	Translations$settings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$settings$prefCategories$en prefCategories = Translations$settings$prefCategories$en.internal(_root);
	late final Translations$settings$prefLabels$en prefLabels = Translations$settings$prefLabels$en.internal(_root);
	late final Translations$settings$prefDescriptions$en prefDescriptions = Translations$settings$prefDescriptions$en.internal(_root);
	late final Translations$settings$themeModes$en themeModes = Translations$settings$themeModes$en.internal(_root);
	late final Translations$settings$layoutSizes$en layoutSizes = Translations$settings$layoutSizes$en.internal(_root);
	late final Translations$settings$accentColorPicker$en accentColorPicker = Translations$settings$accentColorPicker$en.internal(_root);

	/// en: 'Auto'
	String get systemLanguage => 'Auto';

	List<String> get axisDirections => [
		'Top',
		'Right',
		'Bottom',
		'Left',
	];
	late final Translations$settings$penTest$en penTest = Translations$settings$penTest$en.internal(_root);
	late final Translations$settings$reset$en reset = Translations$settings$reset$en.internal(_root);

	/// en: 'Resync everything'
	String get resyncEverything => 'Resync everything';

	/// en: 'Open notes folder'
	String get openDataDir => 'Open notes folder';

	late final Translations$settings$customDataDir$en customDataDir = Translations$settings$customDataDir$en.internal(_root);

	/// en: 'Never'
	String get autosaveDisabled => 'Never';

	/// en: 'Never'
	String get shapeRecognitionDisabled => 'Never';
}

// Path: backup
class Translations$backup$en {
	Translations$backup$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Backup and restore'
	String get title => 'Backup and restore';

	/// en: 'Keep copies of your notes on this device and in Google Drive'
	String get subtitle => 'Keep copies of your notes on this device and in Google Drive';

	/// en: 'OK'
	String get ok => 'OK';

	late final Translations$backup$status$en status = Translations$backup$status$en.internal(_root);

	/// en: 'Back up now'
	String get backUpNow => 'Back up now';

	/// en: 'Recently deleted notes are not included'
	String get backUpNowDescription => 'Recently deleted notes are not included';

	/// en: 'Nothing has changed since the last backup, so it is still up to date.'
	String get unchanged => 'Nothing has changed since the last backup, so it is still up to date.';

	late final Translations$backup$phases$en phases = Translations$backup$phases$en.internal(_root);
	late final Translations$backup$schedule$en schedule = Translations$backup$schedule$en.internal(_root);
	late final Translations$backup$drive$en drive = Translations$backup$drive$en.internal(_root);
	late final Translations$backup$list$en list = Translations$backup$list$en.internal(_root);
	late final Translations$backup$restore$en restore = Translations$backup$restore$en.internal(_root);
	late final Translations$backup$errors$en errors = Translations$backup$errors$en.internal(_root);
	late final Translations$backup$driveErrors$en driveErrors = Translations$backup$driveErrors$en.internal(_root);
}

// Path: logs
class Translations$logs$en {
	Translations$logs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Logs'
	String get logs => 'Logs';

	/// en: 'View logs'
	String get viewLogs => 'View logs';

	/// en: 'Logs contain information useful for debugging and development'
	String get debuggingInfo => 'Logs contain information useful for debugging and development';

	/// en: 'No logs here!'
	String get noLogs => 'No logs here!';

	/// en: 'Logs will appear here as you use the app'
	String get useTheApp => 'Logs will appear here as you use the app';
}

// Path: login
class Translations$login$en {
	Translations$login$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Login'
	String get title => 'Login';

	late final Translations$login$form$en form = Translations$login$form$en.internal(_root);

	/// en: 'Don't have an account yet? ${linkToSignup(Sign up now)}!'
	TextSpan signup({required InlineSpanBuilder linkToSignup}) => TextSpan(children: [
		const TextSpan(text: 'Don\'t have an account yet? '),
		linkToSignup('Sign up now'),
		const TextSpan(text: '!'),
	]);

	/// en: 'Not you? ${undoLogin(Choose another account)}.'
	TextSpan notYou({required InlineSpanBuilder undoLogin}) => TextSpan(children: [
		const TextSpan(text: 'Not you? '),
		undoLogin('Choose another account'),
		const TextSpan(text: '.'),
	]);

	late final Translations$login$status$en status = Translations$login$status$en.internal(_root);
	late final Translations$login$ncLoginStep$en ncLoginStep = Translations$login$ncLoginStep$en.internal(_root);
	late final Translations$login$encLoginStep$en encLoginStep = Translations$login$encLoginStep$en.internal(_root);
}

// Path: profile
class Translations$profile$en {
	Translations$profile$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'My profile'
	String get title => 'My profile';

	/// en: 'Log out'
	String get logout => 'Log out';

	/// en: 'You're using $used of $total ($percent%)'
	String quotaUsage({required Object used, required Object total, required Object percent}) => 'You\'re using ${used} of ${total} (${percent}%)';

	/// en: 'You're using $used'
	String quotaUsageUncapped({required Object used}) => 'You\'re using ${used}';

	/// en: 'Connected to'
	String get connectedTo => 'Connected to';

	late final Translations$profile$quickLinks$en quickLinks = Translations$profile$quickLinks$en.internal(_root);

	/// en: 'Frequently asked questions'
	String get faqTitle => 'Frequently asked questions';

	List<dynamic> get faq => [
		Translations$profile$faq$0$en.internal(_root),
		Translations$profile$faq$1$en.internal(_root),
		Translations$profile$faq$2$en.internal(_root),
		Translations$profile$faq$3$en.internal(_root),
	];
}

// Path: appInfo
class Translations$appInfo$en {
	Translations$appInfo$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'This app is a modified version (2026) of Saber by Adil Hanney (github.com/saber-notes/saber), under the GNU GPL v3. It is not the official Saber app.'
	String get basedOnSaber => 'This app is a modified version (2026) of Saber by Adil Hanney (github.com/saber-notes/saber), under the GNU GPL v3. It is not the official Saber app.';

	/// en: 'Saber Copyright © 2022-$buildYear Adil Hanney This program comes with absolutely no warranty. This is free software, and you are welcome to redistribute it under certain conditions.'
	String licenseNotice({required Object buildYear}) => 'Saber  Copyright © 2022-${buildYear}  Adil Hanney\nThis program comes with absolutely no warranty. This is free software, and you are welcome to redistribute it under certain conditions.';

	/// en: 'DEBUG'
	String get debug => 'DEBUG';

	/// en: 'Tap here to sponsor me or buy more storage'
	String get sponsorButton => 'Tap here to sponsor me or buy more storage';

	/// en: 'Tap here to view more license information'
	String get licenseButton => 'Tap here to view more license information';

	/// en: 'Tap here to view the privacy policy'
	String get privacyPolicyButton => 'Tap here to view the privacy policy';
}

// Path: update
class Translations$update$en {
	Translations$update$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Update available'
	String get updateAvailable => 'Update available';

	/// en: 'A new version of the app is available:'
	String get updateAvailableDescription => 'A new version of the app is available:';

	/// en: 'Update'
	String get update => 'Update';

	/// en: 'The download isn't available yet for your platform. Please check back shortly.'
	String get downloadNotAvailableYet => 'The download isn\'t available yet for your platform. Please check back shortly.';
}

// Path: editor
class Translations$editor$en {
	Translations$editor$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$editor$toolbar$en toolbar = Translations$editor$toolbar$en.internal(_root);
	late final Translations$editor$pens$en pens = Translations$editor$pens$en.internal(_root);
	late final Translations$editor$penOptions$en penOptions = Translations$editor$penOptions$en.internal(_root);
	late final Translations$editor$lasso$en lasso = Translations$editor$lasso$en.internal(_root);
	late final Translations$editor$colors$en colors = Translations$editor$colors$en.internal(_root);
	late final Translations$editor$imageOptions$en imageOptions = Translations$editor$imageOptions$en.internal(_root);
	late final Translations$editor$selectionBar$en selectionBar = Translations$editor$selectionBar$en.internal(_root);
	late final Translations$editor$menu$en menu = Translations$editor$menu$en.internal(_root);
	late final Translations$editor$photoPdfError$en photoPdfError = Translations$editor$photoPdfError$en.internal(_root);
	late final Translations$editor$readOnlyBanner$en readOnlyBanner = Translations$editor$readOnlyBanner$en.internal(_root);
	late final Translations$editor$versionTooNew$en versionTooNew = Translations$editor$versionTooNew$en.internal(_root);
	late final Translations$editor$quill$en quill = Translations$editor$quill$en.internal(_root);
	late final Translations$editor$eraserOptions$en eraserOptions = Translations$editor$eraserOptions$en.internal(_root);
	late final Translations$editor$textBox$en textBox = Translations$editor$textBox$en.internal(_root);
	late final Translations$editor$navigation$en navigation = Translations$editor$navigation$en.internal(_root);
	late final Translations$editor$tape$en tape = Translations$editor$tape$en.internal(_root);
	late final Translations$editor$hud$en hud = Translations$editor$hud$en.internal(_root);

	/// en: 'Pages'
	String get pages => 'Pages';

	/// en: 'Untitled'
	String get untitled => 'Untitled';

	/// en: 'Saving your changes… You can safely exit the editor when it's done'
	String get needsToSaveBeforeExiting => 'Saving your changes… You can safely exit the editor when it\'s done';

	late final Translations$editor$tabs$en tabs = Translations$editor$tabs$en.internal(_root);
}

// Path: wordImport
class Translations$wordImport$en {
	Translations$wordImport$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Converting Word document'
	String get converting => 'Converting Word document';

	/// en: 'Couldn't import Word file'
	String get errorTitle => 'Couldn\'t import Word file';

	/// en: 'Word files can't be opened on this device.'
	String get unsupported => 'Word files can\'t be opened on this device.';

	/// en: 'Another Word file is still being converted. Please wait for it to finish.'
	String get busy => 'Another Word file is still being converted. Please wait for it to finish.';

	/// en: 'The conversion took too long and was stopped.'
	String get timeout => 'The conversion took too long and was stopped.';

	/// en: 'The converter stopped unexpectedly. The file may be damaged or too large.'
	String get crashed => 'The converter stopped unexpectedly. The file may be damaged or too large.';

	/// en: 'This file is password protected. Remove the password in Word, then try again.'
	String get encrypted => 'This file is password protected. Remove the password in Word, then try again.';

	/// en: 'This file is damaged or isn't a supported Word document.'
	String get corrupt => 'This file is damaged or isn\'t a supported Word document.';

	/// en: 'There isn't enough free storage space to convert the file. Free up some space and try again.'
	String get noSpace => 'There isn\'t enough free storage space to convert the file. Free up some space and try again.';

	/// en: 'The file couldn't be converted. It may be damaged or password protected.'
	String get failed => 'The file couldn\'t be converted. It may be damaged or password protected.';
}

// Path: mcp
class Translations$mcp$en {
	Translations$mcp$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'AI connection'
	String get title => 'AI connection';

	/// en: 'AI (Claude)'
	String get menu => 'AI (Claude)';

	/// en: 'Allow AI connection'
	String get enable => 'Allow AI connection';

	/// en: 'Lets Claude Code read the folders you allow, suggest how to organise them, and add new notes and flashcards. It can't change or delete your notes. Off by default.'
	String get enableSubtitle => 'Lets Claude Code read the folders you allow, suggest how to organise them, and add new notes and flashcards. It can\'t change or delete your notes. Off by default.';

	/// en: 'Status'
	String get status => 'Status';

	/// en: 'Off'
	String get statusOff => 'Off';

	/// en: 'Off. It turned itself off after $n minutes without a request, to save the battery.'
	String statusIdle({required Object n}) => 'Off. It turned itself off after ${n} minutes without a request, to save the battery.';

	/// en: 'On, listening on 127.0.0.1:$port'
	String statusOn({required Object port}) => 'On, listening on 127.0.0.1:${port}';

	/// en: 'Port $port is busy. Choose another port.'
	String errorPortUnavailable({required Object port}) => 'Port ${port} is busy. Choose another port.';

	/// en: 'The connection couldn't be started.'
	String get errorFailed => 'The connection couldn\'t be started.';

	/// en: 'Last request'
	String get lastRequest => 'Last request';

	/// en: 'None yet'
	String get noRequest => 'None yet';

	/// en: 'Port'
	String get port => 'Port';

	/// en: 'Enter a number from 1024 to 65535.'
	String get portInvalid => 'Enter a number from 1024 to 65535.';

	/// en: 'Folders Claude may see'
	String get folders => 'Folders Claude may see';

	/// en: 'No folders chosen. Claude sees no notes.'
	String get noFolders => 'No folders chosen. Claude sees no notes.';

	/// en: 'Add folder'
	String get addFolder => 'Add folder';

	/// en: 'Choose folders'
	String get chooseFolders => 'Choose folders';

	/// en: 'There are no folders yet. Create one in the app first.'
	String get noFolderAvailable => 'There are no folders yet. Create one in the app first.';

	/// en: 'Remove'
	String get removeFolder => 'Remove';

	/// en: 'All notes (except the trash)'
	String get allNotes => 'All notes (except the trash)';

	/// en: 'Claude can read every note. Turn this on only if you're happy for all your notes to be read.'
	String get allNotesWarning => 'Claude can read every note. Turn this on only if you\'re happy for all your notes to be read.';

	/// en: 'Access token'
	String get token => 'Access token';

	/// en: 'Every request needs it. After a new token, update the command below.'
	String get tokenSubtitle => 'Every request needs it. After a new token, update the command below.';

	/// en: 'New token'
	String get newToken => 'New token';

	/// en: 'The current token stops working at once. Claude Code will need the new command.'
	String get newTokenConfirm => 'The current token stops working at once. Claude Code will need the new command.';

	/// en: 'Command for Claude Code'
	String get command => 'Command for Claude Code';

	/// en: 'Run this once on this tablet, where Claude Code is installed (e.g. Ubuntu in Termux).'
	String get commandSubtitle => 'Run this once on this tablet, where Claude Code is installed (e.g. Ubuntu in Termux).';

	/// en: 'Copy'
	String get copy => 'Copy';

	/// en: 'Copied'
	String get copied => 'Copied';

	/// en: 'Text Claude reads is sent to Anthropic when you use it, and page images too if you allow them below. The app itself sends nothing anywhere.'
	String get privacy => 'Text Claude reads is sent to Anthropic when you use it, and page images too if you allow them below. The app itself sends nothing anywhere.';

	/// en: 'While the connection is on, a notification keeps the app running, even with Termux in front. Battery settings (on Huawei, the app launch and battery optimisation options) can still stop it. Allow this app there.'
	String get battery => 'While the connection is on, a notification keeps the app running, even with Termux in front. Battery settings (on Huawei, the app launch and battery optimisation options) can still stop it. Allow this app there.';

	/// en: 'Notifications are off, so Android may stop the connection in the background.'
	String get notificationsOff => 'Notifications are off, so Android may stop the connection in the background.';

	/// en: 'Organisation proposals'
	String get proposals => 'Organisation proposals';

	/// en: '$n waiting for review'
	String proposalsPending({required Object n}) => '${n} waiting for review';

	/// en: 'Proposals'
	String get proposalsTitle => 'Proposals';

	/// en: 'Claude hasn't proposed anything yet.'
	String get noProposals => 'Claude hasn\'t proposed anything yet.';

	/// en: 'Move to $folder'
	String moveTo({required Object folder}) => 'Move to ${folder}';

	/// en: 'Reason'
	String get reason => 'Reason';

	/// en: 'Apply selected'
	String get apply => 'Apply selected';

	/// en: 'Moved $n notes.'
	String applyDone({required Object n}) => 'Moved ${n} notes.';

	/// en: '$n notes no longer exist.'
	String applyMissing({required Object n}) => '${n} notes no longer exist.';

	/// en: '$n proposals are no longer allowed.'
	String applyRejected({required Object n}) => '${n} proposals are no longer allowed.';

	/// en: '$name was renamed so nothing is overwritten.'
	String applyRenamed({required Object name}) => '${name} was renamed so nothing is overwritten.';

	/// en: 'Undo'
	String get undo => 'Undo';

	/// en: 'Moved back $n notes.'
	String undoDone({required Object n}) => 'Moved back ${n} notes.';

	/// en: 'Waiting'
	String get statusPending => 'Waiting';

	/// en: 'Applied'
	String get statusApplied => 'Applied';

	/// en: 'Undone'
	String get statusUndone => 'Undone';

	/// en: 'Note missing'
	String get statusMissing => 'Note missing';

	/// en: 'Not allowed'
	String get statusRejected => 'Not allowed';

	/// en: 'Claude may create new notes'
	String get createNotes => 'Claude may create new notes';

	/// en: 'For example summaries or practice questions, in the folders you allow. It only adds notes and never changes the ones you have.'
	String get createNotesSubtitle => 'For example summaries or practice questions, in the folders you allow. It only adds notes and never changes the ones you have.';

	/// en: 'Claude may see pages as images'
	String get viewPages => 'Claude may see pages as images';

	/// en: 'Lets Claude read handwriting, drawings and scanned pages. When this is on, an image of each page Claude asks for is sent to Anthropic. Parts covered with tape stay covered in the image. Off by default.'
	String get viewPagesSubtitle => 'Lets Claude read handwriting, drawings and scanned pages. When this is on, an image of each page Claude asks for is sent to Anthropic. Parts covered with tape stay covered in the image. Off by default.';

	/// en: 'Source: $note'
	String createdSource({required Object note}) => 'Source: ${note}';

	/// en: 'Claude created a new note: $name'
	String noteCreated({required Object name}) => 'Claude created a new note: ${name}';

	/// en: 'Claude created $n new notes'
	String notesCreated({required Object n}) => 'Claude created ${n} new notes';

	/// en: 'Open'
	String get openNote => 'Open';

	/// en: 'Claude may add flashcards'
	String get createFlashcards => 'Claude may add flashcards';

	/// en: 'It only adds cards and can't change or delete the ones you have. You can remove what it added in one go on the page of the deck.'
	String get createFlashcardsSubtitle => 'It only adds cards and can\'t change or delete the ones you have. You can remove what it added in one go on the page of the deck.';

	/// en: 'Claude added flashcards to "$deck": $n'
	String flashcardsCreated({required Object deck, required Object n}) => 'Claude added flashcards to "${deck}": ${n}';
}

// Path: bulkImport
class Translations$bulkImport$en {
	Translations$bulkImport$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add several files'
	String get title => 'Add several files';

	/// en: 'Notes will be added to: $folder'
	String targetFolder({required Object folder}) => 'Notes will be added to: ${folder}';

	/// en: 'Looking for files'
	String get loading => 'Looking for files';

	/// en: 'The files couldn't be opened.'
	String get pickFailed => 'The files couldn\'t be opened.';

	/// en: 'There are no files here that can be added.'
	String get nothingFound => 'There are no files here that can be added.';

	/// en: 'There are too many files. Only the first $n are listed.'
	String truncated({required Object n}) => 'There are too many files. Only the first ${n} are listed.';

	/// en: 'Keep subfolders'
	String get keepSubfolders => 'Keep subfolders';

	/// en: 'PDF and Word files'
	String get mode => 'PDF and Word files';

	/// en: 'Separate notes'
	String get separate => 'Separate notes';

	/// en: 'Suggested groups'
	String get groups => 'Suggested groups';

	/// en: 'All in one note'
	String get single => 'All in one note';

	/// en: 'Note name'
	String get noteName => 'Note name';

	/// en: 'Other files, as separate notes'
	String get otherFiles => 'Other files, as separate notes';

	/// en: 'File options'
	String get fileOptions => 'File options';

	/// en: 'Drag to change the order'
	String get reorder => 'Drag to change the order';

	/// en: 'Move to "$name"'
	String moveTo({required Object name}) => 'Move to "${name}"';

	/// en: 'Move to a new group'
	String get newGroup => 'Move to a new group';

	/// en: 'Make it a separate note'
	String get takeOut => 'Make it a separate note';

	/// en: 'Can't be added'
	String get notSupported => 'Can\'t be added';

	/// en: 'This type of file isn't supported.'
	String get unsupportedType => 'This type of file isn\'t supported.';

	/// en: 'The file name isn't safe.'
	String get unsafeName => 'The file name isn\'t safe.';

	/// en: 'Create notes: $n'
	String add({required Object n}) => 'Create notes: ${n}';

	/// en: 'File $current of $total'
	String adding({required Object current, required Object total}) => 'File ${current} of ${total}';

	/// en: 'Cancelling'
	String get cancelling => 'Cancelling';

	/// en: 'Finished'
	String get finished => 'Finished';

	/// en: 'Cancelled. The notes that were finished are kept.'
	String get cancelled => 'Cancelled. The notes that were finished are kept.';

	/// en: 'Notes added: $n'
	String added({required Object n}) => 'Notes added: ${n}';

	/// en: 'Files that failed: $n'
	String failed({required Object n}) => 'Files that failed: ${n}';

	/// en: 'Files skipped: $n'
	String skipped({required Object n}) => 'Files skipped: ${n}';

	/// en: 'Not selected'
	String get notSelected => 'Not selected';

	late final Translations$bulkImport$errors$en errors = Translations$bulkImport$errors$en.internal(_root);
}

// Path: mergeNotes
class Translations$mergeNotes$en {
	Translations$mergeNotes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Merge'
	String get merge => 'Merge';

	/// en: 'Merge into a new note'
	String get mergeIntoNew => 'Merge into a new note';

	/// en: 'The selected notes won't change. The new note uses the paper style of the first note.'
	String get hint => 'The selected notes won\'t change. The new note uses the paper style of the first note.';

	/// en: 'Merging notes'
	String get merging => 'Merging notes';

	/// en: 'Created "$name"'
	String merged({required Object name}) => 'Created "${name}"';

	/// en: 'No note was created, because these notes can't be merged:'
	String get refused => 'No note was created, because these notes can\'t be merged:';
}

// Path: storage
class Translations$storage$en {
	Translations$storage$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Storage'
	String get title => 'Storage';

	/// en: 'See what takes up space and remove unused files'
	String get subtitle => 'See what takes up space and remove unused files';

	/// en: 'Check again'
	String get refresh => 'Check again';

	/// en: 'Checking files: $n'
	String scanning({required Object n}) => 'Checking files: ${n}';

	/// en: 'The files couldn't be checked. Please try again.'
	String get scanFailed => 'The files couldn\'t be checked. Please try again.';

	/// en: 'Some files couldn't be read, so the real sizes may be larger.'
	String get incomplete => 'Some files couldn\'t be read, so the real sizes may be larger.';

	/// en: 'Total'
	String get total => 'Total';

	late final Translations$storage$categories$en categories = Translations$storage$categories$en.internal(_root);
	late final Translations$storage$cleanUp$en cleanUp = Translations$storage$cleanUp$en.internal(_root);

	/// en: 'Largest notes'
	String get largestNotes => 'Largest notes';

	/// en: 'There are no notes yet'
	String get noNotes => 'There are no notes yet';

	/// en: 'Move to Recently deleted'
	String get moveToTrash => 'Move to Recently deleted';
}

// Path: noteSearch
class Translations$noteSearch$en {
	Translations$noteSearch$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Search in notes'
	String get hint => 'Search in notes';

	/// en: 'In notes'
	String get inNotes => 'In notes';

	/// en: 'Reading notes: $done of $total'
	String reading({required Object done, required Object total}) => 'Reading notes: ${done} of ${total}';

	/// en: 'Page $n'
	String page({required Object n}) => 'Page ${n}';

	/// en: 'Show $n more pages'
	String more({required Object n}) => 'Show ${n} more pages';

	/// en: 'Nothing was found inside your notes. Handwriting can't be searched.'
	String get nothingInside => 'Nothing was found inside your notes. Handwriting can\'t be searched.';

	/// en: 'Only the first $n notes are listed. Type more to narrow it down.'
	String limited({required Object n}) => 'Only the first ${n} notes are listed. Type more to narrow it down.';

	/// en: 'The text of your notes couldn't be searched.'
	String get failed => 'The text of your notes couldn\'t be searched.';
}

// Path: flashcards
class Translations$flashcards$en {
	Translations$flashcards$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Flashcards'
	String get title => 'Flashcards';

	/// en: 'No decks yet. Create one, or choose "Add flashcard" in the menu of an open note.'
	String get noDecks => 'No decks yet. Create one, or choose "Add flashcard" in the menu of an open note.';

	/// en: 'This deck has no cards yet.'
	String get noCards => 'This deck has no cards yet.';

	/// en: 'New deck'
	String get newDeck => 'New deck';

	/// en: 'Deck name'
	String get deckName => 'Deck name';

	/// en: 'Enter a name for the deck'
	String get deckNameEmpty => 'Enter a name for the deck';

	/// en: 'There is already a deck with this name'
	String get deckNameTaken => 'There is already a deck with this name';

	/// en: 'Rename'
	String get renameDeck => 'Rename';

	/// en: 'Delete deck'
	String get deleteDeck => 'Delete deck';

	/// en: 'Permanently delete the deck "$name" and its $n cards?'
	String confirmDeleteDeck({required Object name, required Object n}) => 'Permanently delete the deck "${name}" and its ${n} cards?';

	/// en: 'Cards: $n'
	String cardCount({required Object n}) => 'Cards: ${n}';

	/// en: 'Due today: $n'
	String dueToday({required Object n}) => 'Due today: ${n}';

	/// en: 'Done for today'
	String get doneToday => 'Done for today';

	/// en: 'New: $fresh, learning: $learning, review: $review'
	String dueDetails({required Object fresh, required Object learning, required Object review}) => 'New: ${fresh}, learning: ${learning}, review: ${review}';

	/// en: 'At most $n new cards of each deck are shown per day.'
	String newLimit({required Object n}) => 'At most ${n} new cards of each deck are shown per day.';

	/// en: 'Study'
	String get study => 'Study';

	/// en: 'Add card'
	String get addCard => 'Add card';

	/// en: 'Add flashcard'
	String get addFromNote => 'Add flashcard';

	/// en: 'Edit card'
	String get editCard => 'Edit card';

	/// en: 'Delete card'
	String get deleteCard => 'Delete card';

	/// en: 'Card deleted'
	String get cardDeleted => 'Card deleted';

	/// en: 'Card added to "$deck"'
	String cardAdded({required Object deck}) => 'Card added to "${deck}"';

	/// en: 'Front (question)'
	String get front => 'Front (question)';

	/// en: 'Back (answer)'
	String get back => 'Back (answer)';

	/// en: 'Fill this in'
	String get textEmpty => 'Fill this in';

	/// en: 'Deck'
	String get deck => 'Deck';

	/// en: 'This deck can't have more cards. Choose another one.'
	String get deckFull => 'This deck can\'t have more cards. Choose another one.';

	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Undo'
	String get undo => 'Undo';

	/// en: 'Open note'
	String get openNote => 'Open note';

	/// en: 'The note wasn't found. It may have been moved, renamed or deleted.'
	String get noteNotFound => 'The note wasn\'t found. It may have been moved, renamed or deleted.';

	/// en: 'Tap to see the answer'
	String get showAnswer => 'Tap to see the answer';

	late final Translations$flashcards$answers$en answers = Translations$flashcards$answers$en.internal(_root);

	/// en: '$n min'
	String minutes({required Object n}) => '${n} min';

	/// en: '$n d'
	String days({required Object n}) => '${n} d';

	/// en: 'That's it for today!'
	String get finished => 'That\'s it for today!';

	/// en: 'Answers given: $n'
	String finishedCount({required Object n}) => 'Answers given: ${n}';

	/// en: 'Undo last answer'
	String get undoLast => 'Undo last answer';

	/// en: 'Added by Claude'
	String get fromClaude => 'Added by Claude';

	/// en: 'Added by Claude'
	String get claudeBatches => 'Added by Claude';

	/// en: '$date, cards: $n'
	String batch({required Object date, required Object n}) => '${date}, cards: ${n}';

	/// en: 'Remove'
	String get removeBatch => 'Remove';

	/// en: 'Delete the cards that Claude added together? Cards: $n'
	String confirmRemoveBatch({required Object n}) => 'Delete the cards that Claude added together? Cards: ${n}';

	/// en: 'This deck couldn't be read and was left as it is. You can restore it from a backup.'
	String get damagedDeck => 'This deck couldn\'t be read and was left as it is. You can restore it from a backup.';

	/// en: 'This deck was saved by a newer version of the app. Please update the app.'
	String get newerDeck => 'This deck was saved by a newer version of the app. Please update the app.';

	/// en: 'The decks couldn't be read.'
	String get loadFailed => 'The decks couldn\'t be read.';

	/// en: 'Couldn't save. Please try again.'
	String get saveFailed => 'Couldn\'t save. Please try again.';

	/// en: 'Decks: $n. The decks you have are never changed.'
	String restoreDecks({required Object n}) => 'Decks: ${n}. The decks you have are never changed.';

	/// en: 'as a separate deck'
	String get restoredAsCopy => 'as a separate deck';
}

// Path: home.tabs
class Translations$home$tabs$en {
	Translations$home$tabs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Home'
	String get home => 'Home';

	/// en: 'Browse'
	String get browse => 'Browse';

	/// en: 'Whiteboard'
	String get whiteboard => 'Whiteboard';

	/// en: 'Settings'
	String get settings => 'Settings';
}

// Path: home.titles
class Translations$home$titles$en {
	Translations$home$titles$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Recent notes'
	String get home => 'Recent notes';

	/// en: 'Browse'
	String get browse => 'Browse';

	/// en: 'Whiteboard'
	String get whiteboard => 'Whiteboard';

	/// en: 'Settings'
	String get settings => 'Settings';
}

// Path: home.tooltips
class Translations$home$tooltips$en {
	Translations$home$tooltips$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'New note'
	String get newNote => 'New note';

	/// en: 'Show update dialog'
	String get showUpdateDialog => 'Show update dialog';

	/// en: 'Export note'
	String get exportNote => 'Export note';
}

// Path: home.create
class Translations$home$create$en {
	Translations$home$create$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'New note'
	String get newNote => 'New note';

	/// en: 'Import note'
	String get importNote => 'Import note';
}

// Path: home.library
class Translations$home$library$en {
	Translations$home$library$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'My notes'
	String get myNotes => 'My notes';

	/// en: 'All notes'
	String get allNotes => 'All notes';

	/// en: 'Recent notes'
	String get recent => 'Recent notes';

	/// en: 'Favourites'
	String get favourites => 'Favourites';

	/// en: 'Add to favourites'
	String get addFavourite => 'Add to favourites';

	/// en: 'Remove from favourites'
	String get removeFavourite => 'Remove from favourites';

	/// en: 'There are no favourite notes'
	String get noFavourites => 'There are no favourite notes';

	/// en: 'Search'
	String get search => 'Search';

	/// en: 'Search notes by name'
	String get searchHint => 'Search notes by name';

	/// en: 'No matching notes'
	String get noResults => 'No matching notes';

	/// en: 'More options'
	String get more => 'More options';

	/// en: 'Select notes'
	String get selectNotes => 'Select notes';

	/// en: '$n selected'
	String nSelected({required Object n}) => '${n} selected';

	/// en: 'List view'
	String get listView => 'List view';

	/// en: 'Shelf view'
	String get shelfView => 'Shelf view';

	/// en: 'Note options'
	String get noteOptions => 'Note options';

	/// en: 'Folder options'
	String get folderOptions => 'Folder options';

	/// en: 'Export as PDF'
	String get exportPdf => 'Export as PDF';

	/// en: 'Export as Saber note'
	String get exportSba => 'Export as Saber note';

	/// en: 'Import PDF'
	String get importPdf => 'Import PDF';

	/// en: 'Import Word document'
	String get importWord => 'Import Word document';

	/// en: 'Import Saber note'
	String get importSaber => 'Import Saber note';

	/// en: 'Several files'
	String get importFiles => 'Several files';

	/// en: 'Folder'
	String get importFolder => 'Folder';

	/// en: 'Double-tap "+" to create a note right away'
	String get doubleTapHint => 'Double-tap "+" to create a note right away';
}

// Path: home.newFolder
class Translations$home$newFolder$en {
	Translations$home$newFolder$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'New folder'
	String get newFolder => 'New folder';

	/// en: 'Folder name'
	String get folderName => 'Folder name';

	/// en: 'Create'
	String get create => 'Create';

	/// en: 'Folder name can't be empty'
	String get folderNameEmpty => 'Folder name can\'t be empty';

	/// en: 'Folder name can't contain a slash'
	String get folderNameContainsSlash => 'Folder name can\'t contain a slash';

	/// en: 'Folder already exists'
	String get folderNameExists => 'Folder already exists';
}

// Path: home.renameNote
class Translations$home$renameNote$en {
	Translations$home$renameNote$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Rename note'
	String get renameNote => 'Rename note';

	/// en: 'Note name'
	String get noteName => 'Note name';

	/// en: 'Rename'
	String get rename => 'Rename';

	/// en: 'Note name can't be empty'
	String get noteNameEmpty => 'Note name can\'t be empty';

	/// en: 'A note with this name already exists'
	String get noteNameExists => 'A note with this name already exists';

	/// en: 'Note name contains forbidden characters'
	String get noteNameForbiddenCharacters => 'Note name contains forbidden characters';

	/// en: 'Note name reserved'
	String get noteNameReserved => 'Note name reserved';
}

// Path: home.moveNote
class Translations$home$moveNote$en {
	Translations$home$moveNote$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Move note'
	String get moveNote => 'Move note';

	/// en: 'Move $n notes'
	String moveNotes({required Object n}) => 'Move ${n} notes';

	/// en: 'Move $f'
	String moveName({required Object f}) => 'Move ${f}';

	/// en: 'Move'
	String get move => 'Move';

	/// en: 'Note will be renamed to $newName'
	String renamedTo({required Object newName}) => 'Note will be renamed to ${newName}';

	/// en: 'The following notes will be renamed:'
	String get multipleRenamedTo => 'The following notes will be renamed:';

	/// en: '$n notes will be renamed to avoid conflicts'
	String numberRenamedTo({required Object n}) => '${n} notes will be renamed to avoid conflicts';
}

// Path: home.deleteNoteDialog
class Translations$home$deleteNoteDialog$en {
	Translations$home$deleteNoteDialog$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Delete $n notes'
	String deleteNotes({required Object n}) => 'Delete ${n} notes';

	/// en: 'Delete $f'
	String deleteName({required Object f}) => 'Delete ${f}';

	/// en: '(one) {Permanently delete the selected note?} (other) {Permanently delete the selected notes?}'
	String confirmDelete({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Permanently delete the selected note?',
		other: 'Permanently delete the selected notes?',
	);

	/// en: 'Delete'
	String get delete => 'Delete';
}

// Path: home.trash
class Translations$home$trash$en {
	Translations$home$trash$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Recently deleted'
	String get title => 'Recently deleted';

	/// en: 'There are no deleted notes'
	String get empty => 'There are no deleted notes';

	/// en: 'Empty trash'
	String get emptyTrash => 'Empty trash';

	/// en: 'Restore'
	String get restore => 'Restore';

	/// en: 'Delete forever'
	String get deleteForever => 'Delete forever';

	/// en: '(one) {Move the selected note to Recently deleted?} (other) {Move the selected notes to Recently deleted?}'
	String confirmMove({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Move the selected note to Recently deleted?',
		other: 'Move the selected notes to Recently deleted?',
	);

	/// en: 'Permanently delete $name? This cannot be undone.'
	String confirmDeleteForever({required Object name}) => 'Permanently delete ${name}? This cannot be undone.';

	/// en: 'Permanently delete everything in Recently deleted? This cannot be undone.'
	String get confirmEmpty => 'Permanently delete everything in Recently deleted? This cannot be undone.';

	/// en: '(one) {$n day left} (other) {$n days left}'
	String daysLeft({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${n} day left',
		other: '${n} days left',
	);

	/// en: 'Kept until you delete it'
	String get keptUntilDeleted => 'Kept until you delete it';

	/// en: 'Main folder'
	String get rootFolder => 'Main folder';

	/// en: 'This could not be moved to Recently deleted. Nothing was deleted.'
	String get moveFailed => 'This could not be moved to Recently deleted. Nothing was deleted.';

	/// en: 'This note could not be restored. It is still in Recently deleted.'
	String get restoreFailed => 'This note could not be restored. It is still in Recently deleted.';

	/// en: 'Could not delete. Please try again.'
	String get deleteFailed => 'Could not delete. Please try again.';
}

// Path: home.renameFolder
class Translations$home$renameFolder$en {
	Translations$home$renameFolder$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Rename folder'
	String get renameFolder => 'Rename folder';

	/// en: 'Folder name'
	String get folderName => 'Folder name';

	/// en: 'Rename'
	String get rename => 'Rename';

	/// en: 'Folder name can't be empty'
	String get folderNameEmpty => 'Folder name can\'t be empty';

	/// en: 'Folder name can't contain a slash'
	String get folderNameContainsSlash => 'Folder name can\'t contain a slash';

	/// en: 'A folder with this name already exists'
	String get folderNameExists => 'A folder with this name already exists';
}

// Path: home.deleteFolder
class Translations$home$deleteFolder$en {
	Translations$home$deleteFolder$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Delete folder'
	String get deleteFolder => 'Delete folder';

	/// en: 'Delete $f'
	String deleteName({required Object f}) => 'Delete ${f}';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Also delete all notes inside this folder'
	String get alsoDeleteContents => 'Also delete all notes inside this folder';
}

// Path: home.sort
class Translations$home$sort$en {
	Translations$home$sort$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sort by'
	String get sortBy => 'Sort by';

	/// en: 'Name (A-Z)'
	String get nameAToZ => 'Name (A-Z)';

	/// en: 'Name (Z-A)'
	String get nameZToA => 'Name (Z-A)';

	/// en: 'Edited (Newest first)'
	String get lastModifiedNewToOld => 'Edited (Newest first)';

	/// en: 'Edited (Oldest first)'
	String get lastModifiedOldToNew => 'Edited (Oldest first)';
}

// Path: home.layout
class Translations$home$layout$en {
	Translations$home$layout$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Layout'
	String get layout => 'Layout';

	/// en: 'Masonry grid'
	String get masonryGrid => 'Masonry grid';

	/// en: 'Simple grid'
	String get simpleGrid => 'Simple grid';
}

// Path: sentry.consent
class Translations$sentry$consent$en {
	Translations$sentry$consent$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Help improve Saber?'
	String get title => 'Help improve Saber?';

	late final Translations$sentry$consent$description$en description = Translations$sentry$consent$description$en.internal(_root);
	late final Translations$sentry$consent$answers$en answers = Translations$sentry$consent$answers$en.internal(_root);
}

// Path: settings.prefCategories
class Translations$settings$prefCategories$en {
	Translations$settings$prefCategories$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'General'
	String get general => 'General';

	/// en: 'Writing'
	String get writing => 'Writing';

	/// en: 'Editor'
	String get editor => 'Editor';

	/// en: 'Performance'
	String get performance => 'Performance';

	/// en: 'Advanced'
	String get advanced => 'Advanced';
}

// Path: settings.prefLabels
class Translations$settings$prefLabels$en {
	Translations$settings$prefLabels$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Language'
	String get locale => 'Language';

	/// en: 'App theme'
	String get appTheme => 'App theme';

	/// en: 'Theme type'
	String get platform => 'Theme type';

	/// en: 'Layout type'
	String get layoutSize => 'Layout type';

	/// en: 'Custom accent color'
	String get customAccentColor => 'Custom accent color';

	/// en: 'Atkinson Hyperlegible font'
	String get hyperlegibleFont => 'Atkinson Hyperlegible font';

	/// en: 'Check for Saber updates'
	String get shouldCheckForUpdates => 'Check for Saber updates';

	/// en: 'Faster updates'
	String get shouldAlwaysAlertForUpdates => 'Faster updates';

	/// en: 'Allow insecure connections'
	String get allowInsecureConnections => 'Allow insecure connections';

	/// en: 'Toolbar position'
	String get editorToolbarAlignment => 'Toolbar position';

	/// en: 'Show the toolbar in fullscreen mode'
	String get editorToolbarShowInFullscreen => 'Show the toolbar in fullscreen mode';

	/// en: 'Invert notes in dark mode'
	String get editorAutoInvert => 'Invert notes in dark mode';

	/// en: 'Also invert PDFs and images'
	String get editorInvertImports => 'Also invert PDFs and images';

	/// en: 'Prefer greyscale colors'
	String get preferGreyscale => 'Prefer greyscale colors';

	/// en: 'Maximum image size'
	String get maxImageSize => 'Maximum image size';

	/// en: 'Auto-clear the whiteboard'
	String get autoClearWhiteboardOnExit => 'Auto-clear the whiteboard';

	/// en: 'Auto-disable the eraser'
	String get disableEraserAfterUse => 'Auto-disable the eraser';

	/// en: 'Hide the finger drawing toggle'
	String get hideFingerDrawingToggle => 'Hide the finger drawing toggle';

	/// en: 'Auto-disable finger drawing'
	String get autoDisableFingerDrawingWhenStylusDetected => 'Auto-disable finger drawing';

	/// en: 'Prompt you to rename new notes'
	String get editorPromptRename => 'Prompt you to rename new notes';

	/// en: 'Don't save preset colors in recent colors'
	String get recentColorsDontSavePresets => 'Don\'t save preset colors in recent colors';

	/// en: 'How many recent colors to store'
	String get recentColorsLength => 'How many recent colors to store';

	/// en: 'Print page indicators'
	String get printPageIndicators => 'Print page indicators';

	/// en: 'Auto-save'
	String get autosave => 'Auto-save';

	/// en: 'Shape recognition delay'
	String get shapeRecognitionDelay => 'Shape recognition delay';

	/// en: 'Auto straighten lines'
	String get autoStraightenLines => 'Auto straighten lines';

	/// en: 'Custom notes folder'
	String get customDataDir => 'Custom notes folder';

	/// en: 'Slow the screen down when idle'
	String get slowScreenWhenIdle => 'Slow the screen down when idle';

	/// en: 'Compress old notes'
	String get compressOldNotes => 'Compress old notes';

	/// en: 'Error reporting'
	String get sentry => 'Error reporting';
}

// Path: settings.prefDescriptions
class Translations$settings$prefDescriptions$en {
	Translations$settings$prefDescriptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Increases legibility for users with low vision'
	String get hyperlegibleFont => 'Increases legibility for users with low vision';

	/// en: '(Not recommended) Allow the app to connect to servers with self-signed/untrusted certificates'
	String get allowInsecureConnections => '(Not recommended) Allow the app to connect to servers with self-signed/untrusted certificates';

	/// en: 'For e-ink displays'
	String get preferGreyscale => 'For e-ink displays';

	/// en: 'When off, imported files keep their original colors'
	String get editorInvertImports => 'When off, imported files keep their original colors';

	/// en: 'Clears the whiteboard after you exit the app'
	String get autoClearWhiteboardOnExit => 'Clears the whiteboard after you exit the app';

	/// en: 'Automatically switches back to the pen after using the eraser'
	String get disableEraserAfterUse => 'Automatically switches back to the pen after using the eraser';

	/// en: 'Larger images will be compressed'
	String get maxImageSize => 'Larger images will be compressed';

	late final Translations$settings$prefDescriptions$hideFingerDrawing$en hideFingerDrawing = Translations$settings$prefDescriptions$hideFingerDrawing$en.internal(_root);

	/// en: 'Turn off finger drawing when a stylus is detected'
	String get autoDisableFingerDrawingWhenStylusDetected => 'Turn off finger drawing when a stylus is detected';

	/// en: 'You can always rename notes later'
	String get editorPromptRename => 'You can always rename notes later';

	/// en: 'Show page indicators in exports'
	String get printPageIndicators => 'Show page indicators in exports';

	/// en: 'Auto-save after a short delay, or never'
	String get autosave => 'Auto-save after a short delay, or never';

	/// en: 'How often to update the shape preview'
	String get shapeRecognitionDelay => 'How often to update the shape preview';

	/// en: 'Straightens long lines without having to use the shape pen'
	String get autoStraightenLines => 'Straightens long lines without having to use the shape pen';

	/// en: 'Tell me about updates as soon as they're available'
	String get shouldAlwaysAlertForUpdates => 'Tell me about updates as soon as they\'re available';

	/// en: 'Saves battery while you read. The screen speeds up again as soon as you touch it'
	String get slowScreenWhenIdle => 'Saves battery while you read. The screen speeds up again as soon as you touch it';

	/// en: 'Notes not opened for a month take up less space. Nothing is lost, and they open as usual'
	String get compressOldNotes => 'Notes not opened for a month take up less space. Nothing is lost, and they open as usual';

	late final Translations$settings$prefDescriptions$sentry$en sentry = Translations$settings$prefDescriptions$sentry$en.internal(_root);
}

// Path: settings.themeModes
class Translations$settings$themeModes$en {
	Translations$settings$themeModes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'System'
	String get system => 'System';

	/// en: 'Light'
	String get light => 'Light';

	/// en: 'Dark'
	String get dark => 'Dark';
}

// Path: settings.layoutSizes
class Translations$settings$layoutSizes$en {
	Translations$settings$layoutSizes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Auto'
	String get auto => 'Auto';

	/// en: 'Phone'
	String get phone => 'Phone';

	/// en: 'Tablet'
	String get tablet => 'Tablet';
}

// Path: settings.accentColorPicker
class Translations$settings$accentColorPicker$en {
	Translations$settings$accentColorPicker$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pick a color'
	String get pickAColor => 'Pick a color';
}

// Path: settings.penTest
class Translations$settings$penTest$en {
	Translations$settings$penTest$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pen test'
	String get title => 'Pen test';

	/// en: 'See the key codes sent by your pen'
	String get subtitle => 'See the key codes sent by your pen';

	/// en: 'Double tap your pen; every key event received appears below.'
	String get instructions => 'Double tap your pen; every key event received appears below.';

	/// en: 'Clear'
	String get clear => 'Clear';
}

// Path: settings.reset
class Translations$settings$reset$en {
	Translations$settings$reset$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reset this setting?'
	String get title => 'Reset this setting?';

	/// en: 'Reset'
	String get button => 'Reset';
}

// Path: settings.customDataDir
class Translations$settings$customDataDir$en {
	Translations$settings$customDataDir$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Select'
	String get select => 'Select';

	/// en: 'Selected folder must be empty'
	String get mustBeEmpty => 'Selected folder must be empty';

	/// en: 'Make sure syncing is complete before changing the folder'
	String get mustBeDoneSyncing => 'Make sure syncing is complete before changing the folder';

	/// en: 'This feature is currently only for developers. Using it will likely result in data loss.'
	String get unsupported => 'This feature is currently only for developers. Using it will likely result in data loss.';
}

// Path: backup.status
class Translations$backup$status$en {
	Translations$backup$status$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Last backup'
	String get title => 'Last backup';

	/// en: 'No backup has been made yet'
	String get never => 'No backup has been made yet';

	/// en: '(one) {$n note backed up} (other) {$n notes backed up}'
	String complete({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${n} note backed up',
		other: '${n} notes backed up',
	);

	/// en: 'Incomplete: some notes could not be read and are missing from this backup:'
	String get incomplete => 'Incomplete: some notes could not be read and are missing from this backup:';

	/// en: 'The last backup failed'
	String get failed => 'The last backup failed';

	/// en: 'Last complete backup: $date'
	String lastComplete({required Object date}) => 'Last complete backup: ${date}';

	/// en: 'and $n more'
	String andMore({required Object n}) => 'and ${n} more';
}

// Path: backup.phases
class Translations$backup$phases$en {
	Translations$backup$phases$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Preparing…'
	String get preparing => 'Preparing…';

	/// en: 'Backing up and checking the notes…'
	String get copying => 'Backing up and checking the notes…';

	/// en: 'Uploading to Google Drive…'
	String get uploading => 'Uploading to Google Drive…';

	/// en: 'Downloading from Google Drive…'
	String get downloading => 'Downloading from Google Drive…';

	/// en: 'Restoring…'
	String get restoring => 'Restoring…';
}

// Path: backup.schedule
class Translations$backup$schedule$en {
	Translations$backup$schedule$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Automatic backup'
	String get title => 'Automatic backup';

	/// en: 'Back up automatically'
	String get label => 'Back up automatically';

	/// en: 'Only if something has changed. If the system stops the app in the background, the backup is made the next time you open it.'
	String get description => 'Only if something has changed. If the system stops the app in the background, the backup is made the next time you open it.';

	/// en: 'Off'
	String get disabled => 'Off';

	/// en: 'Daily'
	String get daily => 'Daily';

	/// en: 'Weekly'
	String get weekly => 'Weekly';

	/// en: 'Upload only on Wi-Fi'
	String get onlyOnWifi => 'Upload only on Wi-Fi';

	/// en: 'Backups on this device don't need a connection'
	String get onlyOnWifiDescription => 'Backups on this device don\'t need a connection';

	/// en: 'Backups to keep'
	String get keep => 'Backups to keep';

	/// en: 'Older ones are deleted after a new backup has been checked'
	String get keepDescription => 'Older ones are deleted after a new backup has been checked';
}

// Path: backup.drive
class Translations$backup$drive$en {
	Translations$backup$drive$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Google Drive'
	String get title => 'Google Drive';

	/// en: 'Google Drive is not set up in this build'
	String get notConfigured => 'Google Drive is not set up in this build';

	/// en: 'Backups are only kept on this device. Use "Save a copy" to store one somewhere else.'
	String get notConfiguredDescription => 'Backups are only kept on this device. Use "Save a copy" to store one somewhere else.';

	/// en: 'Sign in with Google'
	String get signIn => 'Sign in with Google';

	/// en: 'Opens your browser. New backups are then uploaded to your Google Drive.'
	String get signInDescription => 'Opens your browser. New backups are then uploaded to your Google Drive.';

	/// en: 'Finish signing in with your browser'
	String get signingIn => 'Finish signing in with your browser';

	/// en: 'Signed in'
	String get signedInAs => 'Signed in';

	/// en: 'Sign out'
	String get signOut => 'Sign out';

	/// en: 'Backups in Google Drive are kept'
	String get signOutDescription => 'Backups in Google Drive are kept';

	/// en: 'Backups in Google Drive are not encrypted by the app. Anyone with access to your Google account can read them.'
	String get notEncrypted => 'Backups in Google Drive are not encrypted by the app. Anyone with access to your Google account can read them.';

	/// en: 'Last upload: $date'
	String lastUpload({required Object date}) => 'Last upload: ${date}';

	/// en: 'Nothing has been uploaded yet'
	String get neverUploaded => 'Nothing has been uploaded yet';

	/// en: 'The last backup is waiting to be uploaded'
	String get waiting => 'The last backup is waiting to be uploaded';

	/// en: 'The last backup was not uploaded: $reason'
	String uploadFailed({required Object reason}) => 'The last backup was not uploaded: ${reason}';

	/// en: 'Upload now'
	String get uploadNow => 'Upload now';

	/// en: 'There is no Wi-Fi. The backup will be uploaded once there is.'
	String get noWifi => 'There is no Wi-Fi. The backup will be uploaded once there is.';
}

// Path: backup.list
class Translations$backup$list$en {
	Translations$backup$list$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Backups on this device'
	String get local => 'Backups on this device';

	/// en: 'These are deleted if you uninstall the app or clear its data'
	String get localDescription => 'These are deleted if you uninstall the app or clear its data';

	/// en: 'There are no backups on this device'
	String get noLocal => 'There are no backups on this device';

	/// en: 'Backups in Google Drive'
	String get remote => 'Backups in Google Drive';

	/// en: 'There are no backups in Google Drive'
	String get noRemote => 'There are no backups in Google Drive';

	/// en: 'Loading…'
	String get loading => 'Loading…';

	/// en: 'Try again'
	String get retry => 'Try again';

	/// en: '(one) {$n note} (other) {$n notes}'
	String notes({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${n} note',
		other: '${n} notes',
	);

	/// en: 'incomplete'
	String get incomplete => 'incomplete';

	/// en: 'Backup options'
	String get options => 'Backup options';

	/// en: 'Restore'
	String get restore => 'Restore';

	/// en: 'Save a copy'
	String get saveCopy => 'Save a copy';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Delete the backup from $date? Your notes are not affected.'
	String confirmDelete({required Object date}) => 'Delete the backup from ${date}? Your notes are not affected.';

	/// en: 'Restore from a file'
	String get fromFile => 'Restore from a file';

	/// en: 'Choose a backup ZIP saved earlier'
	String get fromFileDescription => 'Choose a backup ZIP saved earlier';
}

// Path: backup.restore
class Translations$backup$restore$en {
	Translations$backup$restore$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Restore notes'
	String get title => 'Restore notes';

	/// en: 'Backup from $date'
	String madeOn({required Object date}) => 'Backup from ${date}';

	/// en: 'Your current notes are never replaced. A note you already have is skipped, and a different note with the same name is restored next to it with a number, e.g. "Note (2)".'
	String get explanation => 'Your current notes are never replaced. A note you already have is skipped, and a different note with the same name is restored next to it with a number, e.g. "Note (2)".';

	/// en: 'This backup is incomplete; these notes are missing from it'
	String get incompleteBackup => 'This backup is incomplete; these notes are missing from it';

	/// en: 'This backup contains no notes'
	String get empty => 'This backup contains no notes';

	/// en: 'Select all'
	String get selectAll => 'Select all';

	/// en: 'Restore all ($n)'
	String restoreAll({required Object n}) => 'Restore all (${n})';

	/// en: 'Restore selected ($n)'
	String restoreSelected({required Object n}) => 'Restore selected (${n})';

	/// en: 'Restore finished'
	String get done => 'Restore finished';

	/// en: 'Restored: $n'
	String restored({required Object n}) => 'Restored: ${n}';

	/// en: 'Restored with a new name: $n'
	String renamed({required Object n}) => 'Restored with a new name: ${n}';

	/// en: 'Already up to date: $n'
	String identical({required Object n}) => 'Already up to date: ${n}';

	/// en: 'Could not be restored: $n'
	String failed({required Object n}) => 'Could not be restored: ${n}';
}

// Path: backup.errors
class Translations$backup$errors$en {
	Translations$backup$errors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Another backup or restore is running. Please try again shortly.'
	String get busy => 'Another backup or restore is running. Please try again shortly.';

	/// en: 'There are no notes to back up.'
	String get noNotes => 'There are no notes to back up.';

	/// en: 'The notes folder could not be read.'
	String get folderUnavailable => 'The notes folder could not be read.';

	/// en: 'There is not enough free space on the device.'
	String get noSpace => 'There is not enough free space on the device.';

	/// en: 'The new backup turned out to be damaged and was discarded. Earlier backups were kept.'
	String get verificationFailed => 'The new backup turned out to be damaged and was discarded. Earlier backups were kept.';

	/// en: 'This file is not a backup of this app, or it is cut off.'
	String get notABackup => 'This file is not a backup of this app, or it is cut off.';

	/// en: 'This backup is damaged.'
	String get damaged => 'This backup is damaged.';

	/// en: 'This file contains unsafe file names, so it was not opened.'
	String get unsafe => 'This file contains unsafe file names, so it was not opened.';

	/// en: 'This backup is larger than allowed.'
	String get tooLarge => 'This backup is larger than allowed.';

	/// en: 'This backup was made by a newer version of the app. Please update the app first.'
	String get newerVersion => 'This backup was made by a newer version of the app. Please update the app first.';

	/// en: 'Something went wrong. The logs in the settings have more details.'
	String get other => 'Something went wrong. The logs in the settings have more details.';
}

// Path: backup.driveErrors
class Translations$backup$driveErrors$en {
	Translations$backup$driveErrors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Please sign in to Google again.'
	String get signInNeeded => 'Please sign in to Google again.';

	/// en: 'Cancelled.'
	String get cancelled => 'Cancelled.';

	/// en: 'Google Drive could not be reached. Check your internet connection.'
	String get network => 'Google Drive could not be reached. Check your internet connection.';

	/// en: 'Your Google Drive is full.'
	String get quotaExceeded => 'Your Google Drive is full.';

	/// en: 'The file was damaged on the way. Please try again.'
	String get corrupted => 'The file was damaged on the way. Please try again.';

	/// en: 'Google Drive reported an error. Please try again later.'
	String get other => 'Google Drive reported an error. Please try again later.';
}

// Path: login.form
class Translations$login$form$en {
	Translations$login$form$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'By logging in, you agree to the ${linkToPrivacyPolicy(Privacy Policy)}.'
	TextSpan agreeToPrivacyPolicy({required InlineSpanBuilder linkToPrivacyPolicy}) => TextSpan(children: [
		const TextSpan(text: 'By logging in, you agree to the '),
		linkToPrivacyPolicy('Privacy Policy'),
		const TextSpan(text: '.'),
	]);
}

// Path: login.status
class Translations$login$status$en {
	Translations$login$status$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Logged out'
	String get loggedOut => 'Logged out';

	/// en: 'Tap to log in with Nextcloud'
	String get tapToLogin => 'Tap to log in with Nextcloud';

	/// en: 'Hi, $u!'
	String hi({required Object u}) => 'Hi, ${u}!';

	/// en: 'Almost ready for syncing, tap to finish logging in'
	String get almostDone => 'Almost ready for syncing, tap to finish logging in';

	/// en: 'Logged in with Nextcloud'
	String get loggedIn => 'Logged in with Nextcloud';
}

// Path: login.ncLoginStep
class Translations$login$ncLoginStep$en {
	Translations$login$ncLoginStep$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Choose where you want to store your data:'
	String get whereToStoreData => 'Choose where you want to store your data:';

	/// en: 'Saber's Nextcloud server'
	String get saberNcServer => 'Saber\'s Nextcloud server';

	/// en: 'Other Nextcloud server'
	String get otherNcServer => 'Other Nextcloud server';

	/// en: 'Server URL'
	String get serverUrl => 'Server URL';

	/// en: 'Login with Saber'
	String get loginWithSaber => 'Login with Saber';

	/// en: 'Login with Nextcloud'
	String get loginWithNextcloud => 'Login with Nextcloud';

	late final Translations$login$ncLoginStep$loginFlow$en loginFlow = Translations$login$ncLoginStep$loginFlow$en.internal(_root);
}

// Path: login.encLoginStep
class Translations$login$encLoginStep$en {
	Translations$login$encLoginStep$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'To protect your data, please enter your encryption password:'
	String get enterEncPassword => 'To protect your data, please enter your encryption password:';

	/// en: 'New to Saber? Just enter a new encryption password.'
	String get newToSaber => 'New to Saber? Just enter a new encryption password.';

	/// en: 'Encryption password'
	String get encPassword => 'Encryption password';

	/// en: 'Frequently asked questions'
	String get encFaqTitle => 'Frequently asked questions';

	/// en: 'Decryption failed with the provided password. Please try entering it again.'
	String get wrongEncPassword => 'Decryption failed with the provided password. Please try entering it again.';

	/// en: 'Something went wrong connecting to the server. Please try again later.'
	String get connectionFailed => 'Something went wrong connecting to the server. Please try again later.';

	List<dynamic> get encFaq => [
		Translations$login$encLoginStep$encFaq$0$en.internal(_root),
		Translations$login$encLoginStep$encFaq$1$en.internal(_root),
		Translations$login$encLoginStep$encFaq$2$en.internal(_root),
	];
}

// Path: profile.quickLinks
class Translations$profile$quickLinks$en {
	Translations$profile$quickLinks$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Server homepage'
	String get serverHomepage => 'Server homepage';

	/// en: 'Delete account'
	String get deleteAccount => 'Delete account';
}

// Path: profile.faq.0
class Translations$profile$faq$0$en {
	Translations$profile$faq$0$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Will I lose my notes if I log out?'
	String get q => 'Will I lose my notes if I log out?';

	/// en: 'No. Your notes will remain both on your device and on the server. They won't be synced with the server until you log back in. Make sure syncing is complete before logging out so you don't lose any data (see the sync progress on the home screen).'
	String get a => 'No. Your notes will remain both on your device and on the server. They won\'t be synced with the server until you log back in. Make sure syncing is complete before logging out so you don\'t lose any data (see the sync progress on the home screen).';
}

// Path: profile.faq.1
class Translations$profile$faq$1$en {
	Translations$profile$faq$1$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'How do I change my Nextcloud password?'
	String get q => 'How do I change my Nextcloud password?';

	/// en: 'Go to your server website and log in. Then go to Settings > Security > Change password. You'll need to log out and log back in to the app after changing your password.'
	String get a => 'Go to your server website and log in. Then go to Settings > Security > Change password. You\'ll need to log out and log back in to the app after changing your password.';
}

// Path: profile.faq.2
class Translations$profile$faq$2$en {
	Translations$profile$faq$2$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'How do I change my encryption password?'
	String get q => 'How do I change my encryption password?';

	/// en: '0. Make sure syncing is complete (see the sync progress on the home screen). 1. Log out of the app. 2. Go to your server website and delete your 'Saber' folder. This will delete all your notes from the server. 3. Log back in to the app. You can choose a new encryption password when logging in. 4. Don't forget to log out and log back in on your other devices too.'
	String get a => '0. Make sure syncing is complete (see the sync progress on the home screen).\n1. Log out of the app.\n2. Go to your server website and delete your \'Saber\' folder. This will delete all your notes from the server.\n3. Log back in to the app. You can choose a new encryption password when logging in.\n4. Don\'t forget to log out and log back in on your other devices too.';
}

// Path: profile.faq.3
class Translations$profile$faq$3$en {
	Translations$profile$faq$3$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'How can I delete my account?'
	String get q => 'How can I delete my account?';

	/// en: 'Tap on the "Delete account" button above, and login if needed. If you are using the official Saber server, your account will be deleted after a 1 week grace period. You can contact me at adilhanney@disroot.org during this period to cancel the deletion. If you are using a third party server, there might not be an option to delete your account: you'll need to consult the server's privacy policy for more information.'
	String get a => 'Tap on the "${_root.profile.quickLinks.deleteAccount}" button above, and login if needed.\nIf you are using the official Saber server, your account will be deleted after a 1 week grace period. You can contact me at adilhanney@disroot.org during this period to cancel the deletion.\nIf you are using a third party server, there might not be an option to delete your account: you\'ll need to consult the server\'s privacy policy for more information.';
}

// Path: editor.toolbar
class Translations$editor$toolbar$en {
	Translations$editor$toolbar$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Drag to move the toolbar'
	String get move => 'Drag to move the toolbar';

	/// en: 'Eraser'
	String get eraser => 'Eraser';

	/// en: 'Toggle colors (Ctrl C)'
	String get toggleColors => 'Toggle colors (Ctrl C)';

	/// en: 'Select'
	String get select => 'Select';

	/// en: 'Toggle eraser (Ctrl E)'
	String get toggleEraser => 'Toggle eraser (Ctrl E)';

	/// en: 'Images'
	String get photo => 'Images';

	/// en: 'Text'
	String get text => 'Text';

	/// en: 'Toggle finger drawing (Ctrl F)'
	String get toggleFingerDrawing => 'Toggle finger drawing (Ctrl F)';

	/// en: 'Undo'
	String get undo => 'Undo';

	/// en: 'Redo'
	String get redo => 'Redo';

	/// en: 'Export (Ctrl Shift S)'
	String get export => 'Export (Ctrl Shift S)';

	/// en: 'Export as:'
	String get exportAs => 'Export as:';

	/// en: 'Toggle fullscreen (F11)'
	String get fullscreen => 'Toggle fullscreen (F11)';
}

// Path: editor.pens
class Translations$editor$pens$en {
	Translations$editor$pens$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Fountain pen'
	String get fountainPen => 'Fountain pen';

	/// en: 'Ballpoint pen'
	String get ballpointPen => 'Ballpoint pen';

	/// en: 'Felt-tip pen'
	String get feltTipPen => 'Felt-tip pen';

	/// en: 'Brush'
	String get brushPen => 'Brush';

	/// en: 'Highlighter'
	String get highlighter => 'Highlighter';

	/// en: 'Pencil'
	String get pencil => 'Pencil';

	/// en: 'Shape pen'
	String get shapePen => 'Shape pen';

	/// en: 'Laser pointer'
	String get laserPointer => 'Laser pointer';
}

// Path: editor.penOptions
class Translations$editor$penOptions$en {
	Translations$editor$penOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Size'
	String get size => 'Size';

	/// en: 'Opacity'
	String get opacity => 'Opacity';

	/// en: 'Straight line'
	String get straightLine => 'Straight line';

	/// en: 'Add to favorites'
	String get addFavourite => 'Add to favorites';

	/// en: 'Remove from favorites'
	String get removeFavourite => 'Remove from favorites';

	/// en: 'Show favorites bar'
	String get showFavourites => 'Show favorites bar';

	/// en: 'Favorite $pen, size $size. Long press to remove.'
	String favourite({required Object pen, required Object size}) => 'Favorite ${pen}, size ${size}. Long press to remove.';
}

// Path: editor.lasso
class Translations$editor$lasso$en {
	Translations$editor$lasso$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Select images'
	String get selectImages => 'Select images';
}

// Path: editor.colors
class Translations$editor$colors$en {
	Translations$editor$colors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Color picker'
	String get colorPicker => 'Color picker';

	/// en: 'Custom $b $h'
	String customBrightnessHue({required Object b, required Object h}) => 'Custom ${b} ${h}';

	/// en: 'Custom $h'
	String customHue({required Object h}) => 'Custom ${h}';

	/// en: 'dark'
	String get dark => 'dark';

	/// en: 'light'
	String get light => 'light';

	/// en: 'Black'
	String get black => 'Black';

	/// en: 'Dark grey'
	String get darkGrey => 'Dark grey';

	/// en: 'Grey'
	String get grey => 'Grey';

	/// en: 'Light grey'
	String get lightGrey => 'Light grey';

	/// en: 'White'
	String get white => 'White';

	/// en: 'Red'
	String get red => 'Red';

	/// en: 'Green'
	String get green => 'Green';

	/// en: 'Cyan'
	String get cyan => 'Cyan';

	/// en: 'Blue'
	String get blue => 'Blue';

	/// en: 'Yellow'
	String get yellow => 'Yellow';

	/// en: 'Purple'
	String get purple => 'Purple';

	/// en: 'Pink'
	String get pink => 'Pink';

	/// en: 'Orange'
	String get orange => 'Orange';

	/// en: 'Pastel red'
	String get pastelRed => 'Pastel red';

	/// en: 'Pastel orange'
	String get pastelOrange => 'Pastel orange';

	/// en: 'Pastel yellow'
	String get pastelYellow => 'Pastel yellow';

	/// en: 'Pastel green'
	String get pastelGreen => 'Pastel green';

	/// en: 'Pastel cyan'
	String get pastelCyan => 'Pastel cyan';

	/// en: 'Pastel blue'
	String get pastelBlue => 'Pastel blue';

	/// en: 'Pastel purple'
	String get pastelPurple => 'Pastel purple';

	/// en: 'Pastel pink'
	String get pastelPink => 'Pastel pink';
}

// Path: editor.imageOptions
class Translations$editor$imageOptions$en {
	Translations$editor$imageOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Image options'
	String get title => 'Image options';

	/// en: 'Invertible'
	String get invertible => 'Invertible';

	/// en: 'Download'
	String get download => 'Download';

	/// en: 'Set as background'
	String get setAsBackground => 'Set as background';

	/// en: 'Remove as background'
	String get removeAsBackground => 'Remove as background';

	/// en: 'Delete'
	String get delete => 'Delete';
}

// Path: editor.selectionBar
class Translations$editor$selectionBar$en {
	Translations$editor$selectionBar$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Circle something to select it'
	String get hint => 'Circle something to select it';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Duplicate'
	String get duplicate => 'Duplicate';
}

// Path: editor.menu
class Translations$editor$menu$en {
	Translations$editor$menu$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Page options'
	String get pageOptions => 'Page options';

	/// en: 'Clear page $page/$totalPages'
	String clearPage({required Object page, required Object totalPages}) => 'Clear page ${page}/${totalPages}';

	/// en: 'Clear all pages'
	String get clearAllPages => 'Clear all pages';

	/// en: 'Insert page below'
	String get insertPage => 'Insert page below';

	/// en: 'Duplicate page'
	String get duplicatePage => 'Duplicate page';

	/// en: 'Delete page'
	String get deletePage => 'Delete page';

	/// en: 'Line height'
	String get lineHeight => 'Line height';

	/// en: 'Also controls the text size for typed notes'
	String get lineHeightDescription => 'Also controls the text size for typed notes';

	/// en: 'Line thickness'
	String get lineThickness => 'Line thickness';

	/// en: 'Background line thickness'
	String get lineThicknessDescription => 'Background line thickness';

	/// en: 'Background image fit'
	String get backgroundImageFit => 'Background image fit';

	/// en: 'Background pattern'
	String get backgroundPattern => 'Background pattern';

	/// en: 'Import'
	String get import => 'Import';

	/// en: 'Watch for updates on the server'
	String get watchServer => 'Watch for updates on the server';

	/// en: 'Editing is disabled while watching the server'
	String get watchServerReadOnly => 'Editing is disabled while watching the server';

	late final Translations$editor$menu$boxFits$en boxFits = Translations$editor$menu$boxFits$en.internal(_root);
	late final Translations$editor$menu$bgPatterns$en bgPatterns = Translations$editor$menu$bgPatterns$en.internal(_root);
}

// Path: editor.photoPdfError
class Translations$editor$photoPdfError$en {
	Translations$editor$photoPdfError$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Error'
	String get title => 'Error';

	/// en: 'PDF files cannot be added as image. Use "Import > PDF" for that.'
	String get message => 'PDF files cannot be added as image. Use "${_root.editor.menu.import} > PDF" for that.';
}

// Path: editor.readOnlyBanner
class Translations$editor$readOnlyBanner$en {
	Translations$editor$readOnlyBanner$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Read-only mode'
	String get title => 'Read-only mode';

	/// en: 'You are currently watching for updates on the server. Editing is disabled in this mode.'
	String get watchingServer => 'You are currently watching for updates on the server. Editing is disabled in this mode.';

	/// en: 'Failed to load note. It may be corrupted or still being downloaded.'
	String get corrupted => 'Failed to load note. It may be corrupted or still being downloaded.';
}

// Path: editor.versionTooNew
class Translations$editor$versionTooNew$en {
	Translations$editor$versionTooNew$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'This note was edited using a newer version of the app'
	String get title => 'This note was edited using a newer version of the app';

	/// en: 'Editing this note may result in some information being lost. Do you want to ignore this and edit it anyway?'
	String get subtitle => 'Editing this note may result in some information being lost. Do you want to ignore this and edit it anyway?';

	/// en: 'Allow editing'
	String get allowEditing => 'Allow editing';
}

// Path: editor.quill
class Translations$editor$quill$en {
	Translations$editor$quill$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Type something here…'
	String get typeSomething => 'Type something here…';
}

// Path: editor.eraserOptions
class Translations$editor$eraserOptions$en {
	Translations$editor$eraserOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Erase whole strokes'
	String get wholeStrokes => 'Erase whole strokes';

	/// en: 'Only erase highlighter'
	String get onlyHighlighter => 'Only erase highlighter';

	/// en: 'Clear strokes'
	String get clearStrokes => 'Clear strokes';

	/// en: 'Everything drawn on this page will be erased. Images and text stay.'
	String get clearStrokesDescription => 'Everything drawn on this page will be erased. Images and text stay.';
}

// Path: editor.textBox
class Translations$editor$textBox$en {
	Translations$editor$textBox$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Move text box'
	String get move => 'Move text box';

	/// en: 'Change width'
	String get resize => 'Change width';

	/// en: 'Smaller text'
	String get smaller => 'Smaller text';

	/// en: 'Larger text'
	String get larger => 'Larger text';

	/// en: 'Text color'
	String get color => 'Text color';

	/// en: 'Bold'
	String get bold => 'Bold';

	/// en: 'Delete text box'
	String get delete => 'Delete text box';
}

// Path: editor.navigation
class Translations$editor$navigation$en {
	Translations$editor$navigation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Bookmarks and contents'
	String get title => 'Bookmarks and contents';

	/// en: 'Bookmarks'
	String get bookmarks => 'Bookmarks';

	/// en: 'Contents'
	String get contents => 'Contents';

	/// en: 'Bookmark this page'
	String get addBookmark => 'Bookmark this page';

	/// en: 'Remove bookmark'
	String get removeBookmark => 'Remove bookmark';

	/// en: 'Rename bookmark'
	String get renameBookmark => 'Rename bookmark';

	/// en: 'Name (optional)'
	String get bookmarkName => 'Name (optional)';

	/// en: 'No bookmarks in this note yet'
	String get noBookmarks => 'No bookmarks in this note yet';

	/// en: 'Page $page'
	String page({required Object page}) => 'Page ${page}';

	/// en: 'Go to page'
	String get goToPage => 'Go to page';

	/// en: 'Enter a number from 1 to $total'
	String pageRange({required Object total}) => 'Enter a number from 1 to ${total}';

	/// en: 'PDF $n'
	String pdf({required Object n}) => 'PDF ${n}';

	/// en: 'This PDF has no table of contents'
	String get noContents => 'This PDF has no table of contents';

	/// en: 'This note has no PDF'
	String get noPdf => 'This note has no PDF';

	/// en: 'The table of contents couldn't be read'
	String get loadFailed => 'The table of contents couldn\'t be read';
}

// Path: editor.tape
class Translations$editor$tape$en {
	Translations$editor$tape$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Tape'
	String get tape => 'Tape';

	/// en: 'Tape color'
	String get color => 'Tape color';

	/// en: 'Drag to cover something. Tap a tape to reveal or cover it.'
	String get hint => 'Drag to cover something. Tap a tape to reveal or cover it.';

	/// en: 'Cover all tapes'
	String get coverAll => 'Cover all tapes';

	/// en: 'Reveal all tapes'
	String get revealAll => 'Reveal all tapes';
}

// Path: editor.hud
class Translations$editor$hud$en {
	Translations$editor$hud$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Unlock zoom'
	String get unlockZoom => 'Unlock zoom';

	/// en: 'Lock zoom'
	String get lockZoom => 'Lock zoom';

	/// en: 'Enable single-finger panning'
	String get unlockSingleFingerPan => 'Enable single-finger panning';

	/// en: 'Disable single-finger panning'
	String get lockSingleFingerPan => 'Disable single-finger panning';

	/// en: 'Unlock panning to horizontal or vertical'
	String get unlockAxisAlignedPan => 'Unlock panning to horizontal or vertical';

	/// en: 'Lock panning to horizontal or vertical'
	String get lockAxisAlignedPan => 'Lock panning to horizontal or vertical';
}

// Path: editor.tabs
class Translations$editor$tabs$en {
	Translations$editor$tabs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'New note'
	String get newNote => 'New note';

	/// en: 'Close tab'
	String get closeTab => 'Close tab';

	/// en: 'Couldn't save this note, so it stays open. Check the storage and try again.'
	String get saveFailed => 'Couldn\'t save this note, so it stays open. Check the storage and try again.';

	/// en: 'This note no longer exists, so its tab was closed.'
	String get noteNotFound => 'This note no longer exists, so its tab was closed.';

	/// en: 'This note was moved or deleted, so its tab was closed.'
	String get noteRemoved => 'This note was moved or deleted, so its tab was closed.';
}

// Path: bulkImport.errors
class Translations$bulkImport$errors$en {
	Translations$bulkImport$errors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'The file couldn't be read or saved.'
	String get unreadable => 'The file couldn\'t be read or saved.';

	/// en: 'The file is damaged.'
	String get corrupt => 'The file is damaged.';

	/// en: 'The file is password protected. Remove the password, then try again.'
	String get encrypted => 'The file is password protected. Remove the password, then try again.';

	/// en: 'The file has no pages.'
	String get empty => 'The file has no pages.';

	/// en: 'The images or PDFs of this note are missing. Export it as an .sba file instead.'
	String get missingAssets => 'The images or PDFs of this note are missing. Export it as an .sba file instead.';

	/// en: 'This note was made by a newer version of the app.'
	String get tooNew => 'This note was made by a newer version of the app.';

	/// en: 'There isn't enough free storage space.'
	String get noSpace => 'There isn\'t enough free storage space.';

	/// en: 'Something went wrong.'
	String get failed => 'Something went wrong.';
}

// Path: storage.categories
class Translations$storage$categories$en {
	Translations$storage$categories$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Handwriting'
	String get notes => 'Handwriting';

	/// en: 'Images and PDFs in notes'
	String get assets => 'Images and PDFs in notes';

	/// en: 'Note covers'
	String get covers => 'Note covers';

	/// en: 'Recently deleted'
	String get trash => 'Recently deleted';

	/// en: 'Temporary files'
	String get temporary => 'Temporary files';

	/// en: 'Backups on this device'
	String get backups => 'Backups on this device';

	/// en: 'Other files in the notes folder'
	String get other => 'Other files in the notes folder';
}

// Path: storage.cleanUp
class Translations$storage$cleanUp$en {
	Translations$storage$cleanUp$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Clean up'
	String get title => 'Clean up';

	/// en: 'There are no unused files to clean up.'
	String get nothing => 'There are no unused files to clean up.';

	/// en: 'Covers of notes that no longer exist: $n'
	String covers({required Object n}) => 'Covers of notes that no longer exist: ${n}';

	/// en: 'Old temporary files left behind: $n'
	String temporary({required Object n}) => 'Old temporary files left behind: ${n}';

	/// en: 'Images and PDFs whose note is missing: $n'
	String parts({required Object n}) => 'Images and PDFs whose note is missing: ${n}';

	/// en: 'These could be all that is left of a note. If you select them, they are moved to Recently deleted and permanently deleted after $days days.'
	String partsHint({required Object days}) => 'These could be all that is left of a note. If you select them, they are moved to Recently deleted and permanently deleted after ${days} days.';

	/// en: 'Can be freed: $size'
	String canBeFreed({required Object size}) => 'Can be freed: ${size}';

	/// en: 'Clean up'
	String get button => 'Clean up';

	/// en: 'Unused files will be permanently deleted. Space freed: $size. Your notes won't be affected.'
	String confirmDelete({required Object size}) => 'Unused files will be permanently deleted. Space freed: ${size}. Your notes won\'t be affected.';

	/// en: 'Images and PDFs whose note is missing will be moved to Recently deleted: $n'
	String confirmParts({required Object n}) => 'Images and PDFs whose note is missing will be moved to Recently deleted: ${n}';

	/// en: 'Space freed: $size'
	String freed({required Object size}) => 'Space freed: ${size}';

	/// en: 'Moved to Recently deleted: $n'
	String moved({required Object n}) => 'Moved to Recently deleted: ${n}';

	/// en: 'Kept because they may be in use: $n'
	String skipped({required Object n}) => 'Kept because they may be in use: ${n}';

	/// en: 'Couldn't be cleaned up: $n'
	String failed({required Object n}) => 'Couldn\'t be cleaned up: ${n}';
}

// Path: flashcards.answers
class Translations$flashcards$answers$en {
	Translations$flashcards$answers$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Again'
	String get again => 'Again';

	/// en: 'Hard'
	String get hard => 'Hard';

	/// en: 'Good'
	String get good => 'Good';

	/// en: 'Easy'
	String get easy => 'Easy';
}

// Path: sentry.consent.description
class Translations$sentry$consent$description$en {
	Translations$sentry$consent$description$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Would you like to automatically report unexpected errors? This helps me identify and fix issues faster.'
	String get question => 'Would you like to automatically report unexpected errors? This helps me identify and fix issues faster.';

	/// en: 'The reports may contain information about the error and your device. I've made every effort to filter out personal data but some may remain.'
	String get scope => 'The reports may contain information about the error and your device. I\'ve made every effort to filter out personal data but some may remain.';

	/// en: 'If you grant consent, error reporting will be enabled after you restart the app.'
	String get currentlyOff => 'If you grant consent, error reporting will be enabled after you restart the app.';

	/// en: 'If you revoke consent, please restart the app to disable error reporting.'
	String get currentlyOn => 'If you revoke consent, please restart the app to disable error reporting.';

	/// en: 'Learn more in the ${link(privacy policy)}.'
	TextSpan learnMoreInPrivacyPolicy({required InlineSpanBuilder link}) => TextSpan(children: [
		const TextSpan(text: 'Learn more in the '),
		link('privacy policy'),
		const TextSpan(text: '.'),
	]);
}

// Path: sentry.consent.answers
class Translations$sentry$consent$answers$en {
	Translations$sentry$consent$answers$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Yes'
	String get yes => 'Yes';

	/// en: 'No'
	String get no => 'No';

	/// en: 'Ask me later'
	String get later => 'Ask me later';
}

// Path: settings.prefDescriptions.hideFingerDrawing
class Translations$settings$prefDescriptions$hideFingerDrawing$en {
	Translations$settings$prefDescriptions$hideFingerDrawing$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Prevents accidental toggling'
	String get shown => 'Prevents accidental toggling';

	/// en: 'Finger drawing is fixed as enabled'
	String get fixedOn => 'Finger drawing is fixed as enabled';

	/// en: 'Finger drawing is fixed as disabled'
	String get fixedOff => 'Finger drawing is fixed as disabled';
}

// Path: settings.prefDescriptions.sentry
class Translations$settings$prefDescriptions$sentry$en {
	Translations$settings$prefDescriptions$sentry$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Active'
	String get active => 'Active';

	/// en: 'Inactive'
	String get inactive => 'Inactive';

	/// en: 'Active until you restart the app'
	String get activeUntilRestart => 'Active until you restart the app';

	/// en: 'Inactive until you restart the app'
	String get inactiveUntilRestart => 'Inactive until you restart the app';
}

// Path: login.ncLoginStep.loginFlow
class Translations$login$ncLoginStep$loginFlow$en {
	Translations$login$ncLoginStep$loginFlow$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Please authorize Saber to access your Nextcloud account'
	String get pleaseAuthorize => 'Please authorize Saber to access your Nextcloud account';

	/// en: 'Please follow the prompts in the Nextcloud interface'
	String get followPrompts => 'Please follow the prompts in the Nextcloud interface';

	/// en: 'Login page didn't open? Click here'
	String get browserDidntOpen => 'Login page didn\'t open? Click here';
}

// Path: login.encLoginStep.encFaq.0
class Translations$login$encLoginStep$encFaq$0$en {
	Translations$login$encLoginStep$encFaq$0$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'What is an encryption password? Why use two passwords?'
	String get q => 'What is an encryption password? Why use two passwords?';

	/// en: 'The Nextcloud password is used to access the cloud. The encryption password "scrambles" your data before it ever reaches the cloud. Even if someone gains access to your Nextcloud account, your notes will remain safe and encrypted with a separate password. This provides you a second layer of security to protect your data. No-one can access your notes on the server without your encryption password, but this also means that if you forget your encryption password, you will lose access to your data.'
	String get a => 'The Nextcloud password is used to access the cloud. The encryption password "scrambles" your data before it ever reaches the cloud.\nEven if someone gains access to your Nextcloud account, your notes will remain safe and encrypted with a separate password. This provides you a second layer of security to protect your data.\nNo-one can access your notes on the server without your encryption password, but this also means that if you forget your encryption password, you will lose access to your data.';
}

// Path: login.encLoginStep.encFaq.1
class Translations$login$encLoginStep$encFaq$1$en {
	Translations$login$encLoginStep$encFaq$1$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'I haven't set an encryption password yet. Where do I get it?'
	String get q => 'I haven\'t set an encryption password yet. Where do I get it?';

	/// en: 'Choose a new encryption password and enter it above. The app will generate your encryption keys from this password automatically.'
	String get a => 'Choose a new encryption password and enter it above.\nThe app will generate your encryption keys from this password automatically.';
}

// Path: login.encLoginStep.encFaq.2
class Translations$login$encLoginStep$encFaq$2$en {
	Translations$login$encLoginStep$encFaq$2$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Can I use the same password as my Nextcloud account?'
	String get q => 'Can I use the same password as my Nextcloud account?';

	/// en: 'Yes, but keep in mind that it would be easier for the server administrator or someone else to access your notes if they gain access to your Nextcloud account.'
	String get a => 'Yes, but keep in mind that it would be easier for the server administrator or someone else to access your notes if they gain access to your Nextcloud account.';
}

// Path: editor.menu.boxFits
class Translations$editor$menu$boxFits$en {
	Translations$editor$menu$boxFits$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Stretch'
	String get fill => 'Stretch';

	/// en: 'Cover'
	String get cover => 'Cover';

	/// en: 'Contain'
	String get contain => 'Contain';
}

// Path: editor.menu.bgPatterns
class Translations$editor$menu$bgPatterns$en {
	Translations$editor$menu$bgPatterns$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Blank'
	String get none => 'Blank';

	/// en: 'College-ruled'
	String get college => 'College-ruled';

	/// en: 'College-ruled (Reverse)'
	String get collegeRtl => 'College-ruled (Reverse)';

	/// en: 'Lined'
	String get lined => 'Lined';

	/// en: 'Grid'
	String get grid => 'Grid';

	/// en: 'Dots'
	String get dots => 'Dots';

	/// en: 'Staffs'
	String get staffs => 'Staffs';

	/// en: 'Tablature'
	String get tablature => 'Tablature';

	/// en: 'Cornell'
	String get cornell => 'Cornell';
}
