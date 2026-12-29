import 'package:flutter/widgets.dart';

/// Puts off refreshes while another page (e.g. the editor) covers this one.
///
/// Pages below the current one stay alive, so without this, every autosave
/// would list the notes and rebuild their cards behind the editor.
mixin RefreshWhenVisible<T extends StatefulWidget> on State<T> {
  final _waiting = <VoidCallback>{};
  var _isVisible = true;

  /// Calls [refresh] now, or once when this widget is visible again.
  /// Pass the same function each time so that it isn't called repeatedly.
  void refreshWhenVisible(VoidCallback refresh) {
    if (_isVisible) {
      refresh();
    } else {
      _waiting.add(refresh);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The navigator turns tickers off in pages that are fully covered
    _isVisible = TickerMode.valuesOf(context).enabled;
    if (!_isVisible) return;

    final waiting = _waiting.toList();
    _waiting.clear();
    for (final refresh in waiting) refresh();
  }
}
