/// Where the decks are stored. Free of Flutter, as backups need this in an
/// isolate.
library;

/// The hidden folder with one JSON file per deck. It only exists in the root
/// of the notes folder, so that the decks move and are backed up with the
/// notes.
const flashcardsFolder = '.saber_flashcards';

final _deckFileRegex = RegExp(r'^\.saber_flashcards/([a-z0-9]{1,40})\.json$');

/// The ID of the deck stored at [path] (relative to the notes folder),
/// or null if it isn't a deck, e.g. a temporary file.
String? deckIdOf(String path) => _deckFileRegex.firstMatch(path)?[1];

String deckFilePath(String id) => '$flashcardsFolder/$id.json';

/// Whether [path] (relative to the notes folder) is in [flashcardsFolder].
bool isInFlashcardsFolder(String path) =>
    path.toLowerCase().startsWith('$flashcardsFolder/');
