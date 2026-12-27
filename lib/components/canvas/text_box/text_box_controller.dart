import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:saber/data/editor/editor_history.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/text_box.dart';

/// The style given to new boxes. A null [fontSize] follows the line height.
typedef TextBoxStyle = ({double? fontSize, Color color, bool bold});

/// Keeps track of the text box being edited,
/// and records changes to text boxes in the editor history.
///
/// The box in [EditorPage.textBoxes] is updated on every change,
/// so saving the note at any moment includes the latest text.
class TextBoxController extends ChangeNotifier {
  new({
    required this.history,
    required this.lineHeight,
    required this.isReadOnly,
    required this.createPage,
    required this.removeExcessPages,
    required this.onChanged,
    required this.onEditingStarted,
  });

  final EditorHistory Function() history;
  final int Function() lineHeight;
  final bool Function() isReadOnly;
  final void Function(int pageIndex) createPage;
  final VoidCallback removeExcessPages;

  /// Called after the note has changed.
  final VoidCallback onChanged;
  final VoidCallback onEditingStarted;

  static const TextBoxStyle defaultStyle = (
    fontSize: null,
    color: TextBox.defaultColor,
    bold: false,
  );

  /// The style last used, shared by all notes while the app is running.
  static TextBoxStyle lastStyle = defaultStyle;

  static const fontSizeStep = 4.0;

  _Session? _session;

  EditorPage? get activePage => _session?.page;
  TextBox? get activeBox => _session?.box;
  TextEditingController? get textController => _session?.text;
  FocusNode? get focusNode => _session?.focus;

  /// A tap on an empty part of a page: finishes the current box if there is
  /// one, otherwise creates a box there.
  void tapEmpty(EditorPage page, int pageIndex, Offset position) {
    if (_session != null) return finish();
    if (isReadOnly()) return;

    final style = lastStyle;
    final fontSize = style.fontSize ?? TextBox.defaultFontSize(lineHeight());
    final maxWidth = page.size.width * 0.6;
    final minWidth = min(300.0, maxWidth);
    final double width = (page.size.width - position.dx).clamp(
      minWidth,
      maxWidth,
    );
    final box = TextBox(
      id: page.nextTextBoxId,
      position: _clampPosition(
        page,
        // center the first line on the tap
        position - Offset(0, fontSize * TextBox.lineFactor / 2),
        width,
        fontSize,
      ),
      width: width,
      fontSize: fontSize,
      color: style.color,
      bold: style.bold,
    );
    page.textBoxes.add(box);
    _begin(page, pageIndex, box, start: null);
  }

  /// Starts editing an existing box.
  void edit(EditorPage page, int pageIndex, TextBox box) {
    if (isReadOnly()) return;
    final session = _session;
    if (session != null && session.page == page && session.box.id == box.id) {
      session.focus.requestFocus();
      return;
    }
    finish();
    _begin(page, pageIndex, box, start: box);
  }

  void _begin(
    EditorPage page,
    int pageIndex,
    TextBox box, {
    required TextBox? start,
  }) {
    final session = _Session(page, pageIndex, box, start);
    _session = session;
    page.hasActiveTextBox = true;
    session.text.addListener(_onTextChanged);
    session.focus.addListener(() {
      if (!identical(_session, session)) return;
      if (session.focus.hasFocus) {
        session.hadFocus = true;
      } else if (session.hadFocus) {
        finish();
      }
    });
    session.focus.requestFocus();
    onEditingStarted();
    notifyListeners();
  }

  void _onTextChanged() {
    final session = _session;
    if (session == null || session.text.text == session.box.text) return;

    _replace(session.box.copyWith(text: session.text.text));
    _recordSession(session);
    if (!session.box.isBlank) createPage(session.pageIndex);
    notifyListeners();
    onChanged();
  }

  void _replace(TextBox box) {
    final session = _session!;
    session.box = box;
    session.page.setTextBox(box.id, box);
  }

  /// Records the text typed since [_Session.start] as a single history item,
  /// replacing the item recorded for the previous keystroke.
  void _recordSession(_Session session) {
    final previous = session.item;
    final next = session.change(
      before: session.start,
      after: session.box.isBlank ? null : session.box,
    );
    session.item = next;
    history().recordOrReplace(previous, next);
  }

  /// Records a move, resize or restyle as its own step.
  void _recordStep(_Session session, TextBox before) {
    if (session.box.isBlank) {
      if (session.item != null) _recordSession(session);
      return;
    }
    history().recordChange(session.change(before: before, after: session.box));
    session.start = session.box;
    session.item = null;
  }

  void changeFontSize(int steps) {
    final box = activeBox;
    if (box == null) return;
    restyle(
      fontSize: (box.fontSize + steps * fontSizeStep).clamp(
        TextBox.minFontSize,
        TextBox.maxFontSize,
      ),
    );
  }

  void restyle({double? fontSize, Color? color, bool? bold}) {
    final session = _session;
    if (session == null) return;

    final before = session.box;
    final next = before.copyWith(fontSize: fontSize, color: color, bold: bold);
    lastStyle = (
      fontSize: fontSize ?? lastStyle.fontSize,
      color: next.color,
      bold: next.bold,
    );
    session.focus.requestFocus();
    if (next.fontSize == before.fontSize &&
        next.color == before.color &&
        next.bold == before.bold) {
      return;
    }

    _replace(next);
    _recordStep(session, before);
    notifyListeners();
    onChanged();
  }

  /// Call before [moveBy] or [resizeBy].
  void startDrag() => _session?.dragStart = _session?.box;

  /// Moves the box by [delta] (in page coordinates) since [startDrag].
  void moveBy(Offset delta) {
    final session = _session;
    final start = session?.dragStart;
    if (session == null || start == null) return;

    _replace(
      session.box.copyWith(
        position: _clampPosition(
          session.page,
          start.position + delta,
          start.width,
          start.fontSize,
        ),
      ),
    );
    notifyListeners();
  }

  /// Widens the box by [delta] (in page coordinates) since [startDrag].
  void resizeBy(double delta) {
    final session = _session;
    final start = session?.dragStart;
    if (session == null || start == null) return;

    final maxWidth = max(
      TextBox.minWidth,
      session.page.size.width - start.position.dx,
    );
    _replace(
      session.box.copyWith(
        width: (start.width + delta).clamp(TextBox.minWidth, maxWidth),
      ),
    );
    notifyListeners();
  }

  void endDrag() {
    final session = _session;
    final start = session?.dragStart;
    if (session == null || start == null) return;
    session.dragStart = null;

    if (session.box.position == start.position &&
        session.box.width == start.width) {
      return;
    }
    _recordStep(session, start);
    notifyListeners();
    onChanged();
  }

  /// Keeps the box within the page so that it can always be grabbed.
  static Offset _clampPosition(
    EditorPage page,
    Offset position,
    double width,
    double fontSize,
  ) => Offset(
    position.dx.clamp(0, max(0, page.size.width - width)),
    position.dy.clamp(
      0,
      max(0, page.size.height - fontSize * TextBox.lineFactor),
    ),
  );

  void delete() {
    final session = _session;
    if (session == null) return;

    if (!session.box.isBlank) {
      history().recordChange(session.change(before: session.box, after: null));
      session.item = null;
      _close(session);
      session.page.setTextBox(session.box.id, null);
      removeExcessPages();
    } else {
      _close(session);
      session.page.setTextBox(session.box.id, null);
      if (session.item != null) removeExcessPages();
    }
    notifyListeners();
    onChanged();
  }

  /// Stops editing. A box left empty is removed.
  void finish() {
    if (_session == null) return;
    endDrag();

    final session = _session!;
    _close(session);
    if (session.box.isBlank) {
      session.page.setTextBox(session.box.id, null);
      if (session.item != null) removeExcessPages();
    }
    notifyListeners();
    onChanged();
  }

  void _close(_Session session) {
    _session = null;
    session.page.hasActiveTextBox = false;
    session.text.removeListener(_onTextChanged);
    session.focus.unfocus();
    // The text field still uses these until the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) => session.dispose());
  }

  @override
  void dispose() {
    final session = _session;
    if (session != null) {
      _session = null;
      session.page.hasActiveTextBox = false;
      session.dispose();
    }
    super.dispose();
  }
}

class _Session {
  new(this.page, this.pageIndex, this.box, this.start)
    : text = TextEditingController.fromValue(
        TextEditingValue(
          text: box.text,
          selection: TextSelection.collapsed(offset: box.text.length),
        ),
      ),
      focus = FocusNode(debugLabel: 'Text Box Focus Node');

  final EditorPage page;
  final int pageIndex;
  TextBox box;

  /// The box as it was before the current typing step,
  /// or null if the box is new.
  TextBox? start;

  /// The history item of the current typing step.
  Historic? item;

  TextBox? dragStart;
  var hadFocus = false;
  final TextEditingController text;
  final FocusNode focus;

  HistoricTextBoxChange change({
    required TextBox? before,
    required TextBox? after,
  }) => HistoricTextBoxChange(
    page: page,
    pageIndex: pageIndex,
    id: box.id,
    before: before,
    after: after,
  );

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}
