import 'dart:async';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/refresh_when_visible.dart';
import 'package:saber/data/flashcards/flashcard_store.dart';
import 'package:saber/i18n/strings.g.dart';

/// The flashcards in the side menu, with the number of cards due today.
///
/// The decks are only read once, and counted again when a card or the day has
/// changed.
class FlashcardsMenuTile extends StatefulWidget {
  const new({super.key, required this.onTap, this.now = DateTime.now});

  final VoidCallback onTap;
  final DateTime Function() now;

  @override
  State<FlashcardsMenuTile> createState() => _FlashcardsMenuTileState();
}

class _FlashcardsMenuTileState extends State<FlashcardsMenuTile>
    with RefreshWhenVisible {
  static final log = Logger('FlashcardsMenuTile');

  final store = FlashcardStore.instance;

  /// A new day may have started while the app was in the background.
  late final AppLifecycleListener lifecycleListener;

  @override
  void initState() {
    super.initState();
    store.addListener(_onChange);
    lifecycleListener = AppLifecycleListener(onShow: _onChange);
    unawaited(_load());
  }

  @override
  void dispose() {
    lifecycleListener.dispose();
    store.removeListener(_onChange);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await store.load();
    } catch (e) {
      // The page says so when it's opened
      log.warning('Failed to load the decks: ${e.runtimeType}');
    }
  }

  void _onChange() => refreshWhenVisible(_setState);

  void _setState() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final count = store.dueCount(widget.now());
    return ListTile(
      leading: const Icon(Icons.style_outlined),
      title: Text(t.flashcards.title, maxLines: 1, overflow: .ellipsis),
      trailing: count == null || count == 0 ? null : Text('$count'),
      shape: const RoundedRectangleBorder(borderRadius: .all(.circular(16))),
      onTap: widget.onTap,
    );
  }
}
