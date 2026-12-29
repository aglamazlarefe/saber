import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/search/note_text_search.dart';
import 'package:saber/i18n/strings.g.dart';

/// A sliver with the pages whose text contains [query].
///
/// It only searches while it can be seen: opening a note or leaving the app
/// stops the search until the user is back.
class NoteSearchResults extends StatefulWidget {
  const new({super.key, required this.query, required this.hasNameMatches});

  final String query;

  /// Whether the names of any notes match, which are listed above this.
  final bool hasNameMatches;

  static const debounceDuration = Duration(milliseconds: 300);

  /// How many pages of a note are listed at first.
  static const pagesPerNote = 3;

  @override
  State<NoteSearchResults> createState() => _NoteSearchResultsState();
}

class _NoteSearchResultsState extends State<NoteSearchResults> {
  static final log = Logger('NoteSearchResults');

  Timer? _debounce;

  /// Identifies the running search. Any other search is cancelled.
  Object? _run;

  NoteSearchProgress? _progress;
  var _failed = false;

  /// The notes given to the last search.
  Map<String, DateTime>? _searchedNotes;

  /// Whether to search once this is visible again.
  var _needsSearch = false;

  /// Notes whose pages are all listed.
  final _expanded = <String>{};

  var _isRouteVisible = true;
  var _isAppVisible = true;
  late final AppLifecycleListener _lifecycleListener;

  bool get _isVisible => _isRouteVisible && _isAppVisible;
  bool get _isSearching => _run != null || (_debounce?.isActive ?? false);

  @override
  void initState() {
    super.initState();
    NoteIndex.notes.addListener(_onNotesChanged);
    _lifecycleListener = AppLifecycleListener(
      onHide: () {
        _isAppVisible = false;
        _onVisibilityChanged();
      },
      onShow: () {
        _isAppVisible = true;
        _onVisibilityChanged();
      },
    );
    _searchAfterDelay();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isRouteVisible = ModalRoute.isCurrentOf(context) ?? true;
    _onVisibilityChanged();
  }

  @override
  void didUpdateWidget(NoteSearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query == widget.query) return;
    _expanded.clear();
    _searchAfterDelay();
  }

  @override
  void dispose() {
    NoteIndex.notes.removeListener(_onNotesChanged);
    _lifecycleListener.dispose();
    _cancel();
    super.dispose();
  }

  void _cancel() {
    _run = null;
    _debounce?.cancel();
  }

  void _onVisibilityChanged() {
    if (_isVisible) {
      if (_needsSearch) _searchAfterDelay();
    } else if (_isSearching) {
      _cancel();
      _needsSearch = true;
    }
  }

  void _onNotesChanged() {
    // The first scan of the notes is awaited by the search itself
    if (_searchedNotes == null) return;
    if (mapEquals(_searchedNotes, NoteIndex.notes.value)) return;
    setState(() {}); // hide deleted notes at once
    _searchAfterDelay();
  }

  void _searchAfterDelay() {
    _cancel();
    _needsSearch = !_isVisible;
    if (_needsSearch) return;
    _debounce = Timer(
      NoteSearchResults.debounceDuration,
      () => unawaited(_search()),
    );
  }

  String? _shownQuery;

  Future<void> _search() async {
    final run = _run = Object();
    final query = widget.query;
    // Searching for the same text again shouldn't make the list jump
    final old = _shownQuery == query ? _progress : null;
    try {
      final notes = NoteIndex.notes.value ?? await NoteIndex.scan();
      if (_run != run) return;
      _searchedNotes = notes;
      await NoteTextSearch.instance.search(
        query,
        notes: notes,
        isCancelled: () => _run != run,
        onProgress: (progress) {
          if (!progress.isDone &&
              progress.results.length < (old?.results.length ?? 0)) {
            return;
          }
          setState(() {
            _failed = false;
            _progress = progress;
            _shownQuery = query;
            if (progress.isDone) _run = null;
          });
        },
      );
    } catch (e, st) {
      log.warning('Failed to search in notes: ${e.runtimeType}', null, st);
      if (_run == run) {
        setState(() {
          _failed = true;
          _run = null;
        });
      }
    }
  }

  void _open(String notePath, int pageIndex) {
    FocusScope.of(context).unfocus();
    context.push(RoutePaths.editFilePath(notePath, pageIndex: pageIndex));
  }

  Widget _buildHeader(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final progress = _progress;
    final reading = _isSearching && progress != null && progress.isReading;
    return Padding(
      padding: const .fromLTRB(24, 24, 24, 8),
      child: Column(
        crossAxisAlignment: .start,
        spacing: 4,
        children: [
          Text(t.noteSearch.inNotes, style: textTheme.titleMedium),
          if (reading) ...[
            Text(
              t.noteSearch.reading(
                done: progress.checked,
                total: progress.total,
              ),
              style: textTheme.bodySmall,
            ),
            LinearProgressIndicator(value: progress.checked / progress.total),
          ],
        ],
      ),
    );
  }

  Widget _buildResult(BuildContext context, NoteTextResult result) {
    final notePath = result.notePath;
    final folder = notePath.substring(0, notePath.lastIndexOf('/'));
    final matches = result.matches;
    final showAll =
        _expanded.contains(notePath) ||
        matches.length <= NoteSearchResults.pagesPerNote;
    final hidden = matches.length - NoteSearchResults.pagesPerNote;
    return Column(
      crossAxisAlignment: .stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(
            NoteIndex.nameOf(notePath),
            maxLines: 2,
            overflow: .ellipsis,
          ),
          subtitle: Text(
            folder.isEmpty ? t.home.library.myNotes : folder.substring(1),
            maxLines: 1,
            overflow: .ellipsis,
          ),
          onTap: () => _open(notePath, matches.first.pageIndex),
        ),
        for (final match
            in showAll ? matches : matches.take(NoteSearchResults.pagesPerNote))
          _MatchTile(
            match: match,
            onTap: () => _open(notePath, match.pageIndex),
          ),
        if (!showAll)
          Align(
            alignment: .centerStart,
            child: Padding(
              padding: const .directional(start: 44),
              child: TextButton(
                onPressed: () => setState(() => _expanded.add(notePath)),
                child: Text(t.noteSearch.more(n: hidden)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context, bool isEmpty) {
    final progress = _progress;
    final messages = [
      if (_failed)
        t.noteSearch.failed
      else if (progress != null && progress.isDone && !_isSearching)
        if (isEmpty) ...[
          if (!widget.hasNameMatches) t.home.library.noResults,
          t.noteSearch.nothingInside,
        ] else if (progress.isLimited)
          t.noteSearch.limited(n: NoteTextSearch.maxNotes),
    ];
    return Padding(
      padding: const .symmetric(horizontal: 24, vertical: 8),
      child: Column(
        crossAxisAlignment: .start,
        spacing: 8,
        children: [for (final message in messages) Text(message)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = NoteIndex.notes.value;
    final results = [
      for (final result in _progress?.results ?? const <NoteTextResult>[])
        if (notes == null || notes.containsKey(result.notePath)) result,
    ];
    return SliverList.builder(
      itemCount: results.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) return _buildHeader(context);
        if (i > results.length) return _buildFooter(context, results.isEmpty);
        return _buildResult(context, results[i - 1]);
      },
    );
  }
}

class const _MatchTile({
  required final NoteTextMatch match,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final textTheme = TextTheme.of(context);
    final NoteTextMatch(:snippet, :start, :end) = match;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const .directional(start: 56, end: 24, top: 10, bottom: 10),
        child: Row(
          spacing: 12,
          children: [
            Text(
              t.noteSearch.page(n: match.pageIndex + 1),
              style: textTheme.labelLarge?.copyWith(color: colorScheme.primary),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: snippet.substring(0, start)),
                    TextSpan(
                      text: snippet.substring(start, end),
                      style: TextStyle(
                        fontWeight: .bold,
                        color: colorScheme.onPrimaryContainer,
                        backgroundColor: colorScheme.primaryContainer,
                      ),
                    ),
                    TextSpan(text: snippet.substring(end)),
                  ],
                ),
                maxLines: 1,
                overflow: .ellipsis,
                style: textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
