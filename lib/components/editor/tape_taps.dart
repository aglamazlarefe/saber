import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/editor/tape_stroke.dart';

/// Recognizes taps on tapes, whichever tool is selected.
///
/// This follows the raw pointer events, which arrive before the gestures that
/// they cause. While a tap [isPossible], drawing must wait.
class TapeTaps {
  new({
    required this.tapeAt,
    required this.onTap,
    required this.onHeld,
    required this.holdDelay,
  });

  /// The tape at a global position.
  final TapeStroke? Function(Offset position) tapeAt;
  final ValueChanged<TapeStroke> onTap;

  /// Called when the pointer was held still on a tape for [holdDelay].
  final VoidCallback onHeld;
  final Duration holdDelay;

  static const _stylusSlop = 8.0;

  TapeStroke? _tape;
  Offset _start = .zero;
  Timer? _holdTimer;
  final _pointers = <int>{};

  bool get isPossible => _tape != null;

  void cancel() {
    _tape = null;
    _holdTimer?.cancel();
  }

  void _onDown(PointerDownEvent event) {
    cancel();
    _pointers.add(event.pointer);
    if (_pointers.length > 1) return;

    _tape = tapeAt(event.position);
    if (_tape == null) return;
    _start = event.position;
    _holdTimer = Timer(holdDelay, () {
      cancel();
      onHeld();
    });
  }

  void _onMove(PointerMoveEvent event) {
    if (!isPossible) return;
    final slop = event.kind == .touch ? kTouchSlop : _stylusSlop;
    if ((event.position - _start).distance > slop) cancel();
  }

  void _onUp(PointerUpEvent event) {
    _pointers.remove(event.pointer);
    final tape = _tape;
    cancel();
    if (tape != null) onTap(tape);
  }

  void _onCancel(PointerCancelEvent event) {
    _pointers.remove(event.pointer);
    cancel();
  }

  Widget wrap({required Widget child}) => Listener(
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    onPointerCancel: _onCancel,
    child: child,
  );
}
