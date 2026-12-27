import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:saber/data/stylus_keys.dart';
import 'package:saber/i18n/strings.g.dart';

/// Lists the key events received from the stylus (or any other key).
class const PenTestPage({super.key}) extends StatefulWidget {
  static const maxEvents = 100;

  @override
  State<PenTestPage> createState() => _PenTestPageState();
}

class _PenTestPageState extends State<PenTestPage> {
  /// Newest first.
  final events = <StylusKeyEvent>[];
  StreamSubscription<StylusKeyEvent>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = StylusKeys.keyEvents.listen(
      (event) => setState(() {
        events.insert(0, event);
        if (events.length > PenTestPage.maxEvents) events.removeLast();
      }),
    );
    StylusKeys.setTestMode(true);
  }

  @override
  void dispose() {
    StylusKeys.setTestMode(false);
    _subscription?.cancel();
    super.dispose();
  }

  static String _formatTime(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}:'
      '${time.second.toString().padLeft(2, '0')}.'
      '${time.millisecond.toString().padLeft(3, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t.settings.penTest.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep),
            tooltip: t.settings.penTest.clear,
            onPressed: () => setState(events.clear),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const .all(16),
              child: Text(t.settings.penTest.instructions),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: events.length,
                itemBuilder: (context, index) {
                  final event = events[index];
                  return ListTile(
                    dense: true,
                    title: Text(
                      'keyCode ${event.keyCode}  '
                      'action ${event.action}  '
                      'source 0x${event.source.toRadixString(16)}',
                    ),
                    trailing: Text(_formatTime(event.time)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
