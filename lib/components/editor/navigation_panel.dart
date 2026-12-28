import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoDialogAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/editor/page_bookmark.dart';
import 'package:saber/data/editor/pdf_outlines.dart';
import 'package:saber/i18n/strings.g.dart';

/// Lists the bookmarks of a note and the tables of contents of its PDFs.
/// Tapping an entry closes the panel and jumps to its page.
class NavigationPanel extends StatefulWidget {
  const new({
    super.key,
    required this.pages,
    required this.currentPageIndex,
    required this.outlines,
    required this.readOnly,
    required this.goToPage,
    required this.setBookmark,
  });

  final List<EditorPage> pages;
  final int currentPageIndex;
  final PdfOutlines outlines;
  final bool readOnly;
  final ValueChanged<int> goToPage;
  final void Function(EditorPage page, PageBookmark? bookmark) setBookmark;

  static const double width = 360;

  @override
  State<NavigationPanel> createState() => _NavigationPanelState();
}

class _NavigationPanelState extends State<NavigationPanel> {
  late final Future<List<PdfOutline>> _outlines = widget.outlines.load();
  final _pageController = TextEditingController();
  String? _pageError;

  @override
  void initState() {
    super.initState();
    _outlines; // start loading
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int pageIndex) {
    Navigator.pop(context);
    widget.goToPage(pageIndex);
  }

  void _submitPage(String text) {
    final number = int.tryParse(text);
    final total = widget.pages.length;
    if (number == null || number < 1 || number > total) {
      setState(() => _pageError = t.editor.navigation.pageRange(total: total));
    } else {
      _goTo(number - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      alignment: .centerRight,
      insetPadding: .zero,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: .circular(20)),
      ),
      clipBehavior: .antiAlias,
      child: SizedBox(
        width: NavigationPanel.width,
        height: double.infinity,
        child: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              Padding(
                padding: const .fromLTRB(16, 12, 16, 4),
                child: TextField(
                  controller: _pageController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.go,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: t.editor.navigation.goToPage,
                    hintText:
                        '${widget.currentPageIndex + 1} / '
                        '${widget.pages.length}',
                    errorText: _pageError,
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      tooltip: t.editor.navigation.goToPage,
                      onPressed: () => _submitPage(_pageController.text),
                    ),
                  ),
                  onSubmitted: _submitPage,
                ),
              ),
              TabBar(
                tabs: [
                  Tab(text: t.editor.navigation.bookmarks),
                  Tab(text: t.editor.navigation.contents),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _BookmarkList(
                      pages: widget.pages,
                      currentPageIndex: widget.currentPageIndex,
                      readOnly: widget.readOnly,
                      goTo: _goTo,
                      setBookmark: (page, bookmark) =>
                          setState(() => widget.setBookmark(page, bookmark)),
                    ),
                    FutureBuilder(
                      future: _outlines,
                      builder: (context, snapshot) {
                        final outlines = snapshot.data;
                        if (outlines == null) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return PdfOutlineList(
                          outlines: outlines,
                          pages: widget.pages,
                          goTo: _goTo,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookmarkList extends StatelessWidget {
  const new({
    required this.pages,
    required this.currentPageIndex,
    required this.readOnly,
    required this.goTo,
    required this.setBookmark,
  });

  final List<EditorPage> pages;
  final int currentPageIndex;
  final bool readOnly;
  final ValueChanged<int> goTo;
  final void Function(EditorPage page, PageBookmark? bookmark) setBookmark;

  Future<void> _rename(BuildContext context, EditorPage page) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) =>
          _BookmarkNameDialog(initialName: page.bookmark?.name ?? ''),
    );
    if (name == null || !context.mounted) return;
    setBookmark(page, PageBookmark(name.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final currentPage = pages.elementAtOrNull(currentPageIndex);
    final bookmarked = [
      for (final (index, page) in pages.indexed)
        if (page.bookmark case final bookmark?) (index, page, bookmark),
    ];
    return ListView(
      children: [
        if (!readOnly && currentPage != null && currentPage.bookmark == null)
          ListTile(
            leading: const Icon(Icons.bookmark_add_outlined),
            title: Text(t.editor.navigation.addBookmark),
            onTap: () => setBookmark(currentPage, const PageBookmark()),
          ),
        if (bookmarked.isEmpty)
          _Message(t.editor.navigation.noBookmarks)
        else
          for (final (index, page, bookmark) in bookmarked)
            ListTile(
              key: ObjectKey(page),
              leading: const Icon(Icons.bookmark),
              title: Text(
                bookmark.name.isEmpty
                    ? t.editor.navigation.page(page: index + 1)
                    : bookmark.name,
              ),
              subtitle: bookmark.name.isEmpty
                  ? null
                  : Text(t.editor.navigation.page(page: index + 1)),
              selected: index == currentPageIndex,
              onTap: () => goTo(index),
              trailing: readOnly
                  ? null
                  : Row(
                      mainAxisSize: .min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit),
                          tooltip: t.editor.navigation.renameBookmark,
                          onPressed: () => _rename(context, page),
                        ),
                        IconButton(
                          icon: const Icon(Icons.bookmark_remove),
                          tooltip: t.editor.navigation.removeBookmark,
                          onPressed: () => setBookmark(page, null),
                        ),
                      ],
                    ),
            ),
      ],
    );
  }
}

class _BookmarkNameDialog extends StatefulWidget {
  const new({required this.initialName});

  final String initialName;

  @override
  State<_BookmarkNameDialog> createState() => _BookmarkNameDialogState();
}

class _BookmarkNameDialogState extends State<_BookmarkNameDialog> {
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveAlertDialog(
      title: Text(t.editor.navigation.renameBookmark),
      content: Material(
        type: .transparency,
        child: TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: .sentences,
          decoration: InputDecoration(
            labelText: t.editor.navigation.bookmarkName,
          ),
          onSubmitted: (name) => Navigator.pop(context, name),
        ),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(context),
          child: Text(t.common.cancel),
        ),
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(t.common.done),
        ),
      ],
    );
  }
}

/// The tables of contents of the PDFs in a note.
/// Entries whose page is no longer in [pages] are disabled.
@visibleForTesting
class PdfOutlineList extends StatefulWidget {
  const new({
    super.key,
    required this.outlines,
    required this.pages,
    required this.goTo,
  });

  final List<PdfOutline> outlines;
  final List<EditorPage> pages;
  final ValueChanged<int> goTo;

  @override
  State<PdfOutlineList> createState() => _PdfOutlineListState();
}

class _PdfOutlineListState extends State<PdfOutlineList> {
  /// Compared by identity, since the same title may appear several times.
  late final Set<PdfOutlineNode> _expanded = .identity()
    ..addAll([
      for (final outline in widget.outlines)
        if (outline.nodes case [final onlyNode]) onlyNode,
    ]);

  void _toggle(PdfOutlineNode node) => setState(() {
    if (!_expanded.remove(node)) _expanded.add(node);
  });

  @override
  Widget build(BuildContext context) {
    final outlines = widget.outlines;
    if (outlines.isEmpty) return _Message(t.editor.navigation.noPdf);

    final pageIndices = PdfOutlines.pageIndices(widget.pages);
    final rows = <Widget Function()>[];

    void addNodes(Object pdf, List<PdfOutlineNode> nodes, int depth) {
      for (final node in nodes) {
        final dest = node.dest;
        final pageIndex = dest == null
            ? null
            : pageIndices[(pdf, dest.pageNumber - 1)];
        rows.add(() => _buildNode(node, pageIndex, depth));
        if (_expanded.contains(node)) addNodes(pdf, node.children, depth + 1);
      }
    }

    for (final (index, (:pdf, :nodes)) in outlines.indexed) {
      if (outlines.length > 1) {
        rows.add(() => _Heading(t.editor.navigation.pdf(n: index + 1)));
      }
      if (nodes == null) {
        rows.add(() => _Message(t.editor.navigation.loadFailed));
      } else if (nodes.isEmpty) {
        rows.add(() => _Message(t.editor.navigation.noContents));
      } else {
        addNodes(pdf, nodes, 0);
      }
    }

    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) => rows[index](),
    );
  }

  Widget _buildNode(PdfOutlineNode node, int? pageIndex, int depth) {
    final hasChildren = node.children.isNotEmpty;
    // headings without a page of their own only open and close
    final onlyToggles = node.dest == null && hasChildren;
    return ListTile(
      dense: true,
      contentPadding: .only(left: 4 + 16.0 * depth.clamp(0, 6), right: 16),
      horizontalTitleGap: 4,
      enabled: pageIndex != null || onlyToggles,
      leading: SizedBox.square(
        dimension: 40,
        child: hasChildren
            ? IconButton(
                icon: Icon(
                  _expanded.contains(node)
                      ? Icons.expand_more
                      : Icons.chevron_right,
                ),
                onPressed: () => _toggle(node),
              )
            : null,
      ),
      title: Text(node.title.trim()),
      trailing: pageIndex == null ? null : Text('${pageIndex + 1}'),
      onTap: () {
        if (pageIndex != null) {
          widget.goTo(pageIndex);
        } else {
          _toggle(node);
        }
      },
    );
  }
}

class _Heading extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .fromLTRB(16, 16, 16, 4),
    child: Text(text, style: TextTheme.of(context).titleSmall),
  );
}

class _Message extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const .all(24),
    child: Text(text, textAlign: .center),
  );
}
