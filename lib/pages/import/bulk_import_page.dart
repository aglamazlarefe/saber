import 'dart:async';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/import/bulk_importer.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/import/import_plan.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/import/import_error_text.dart';

final _log = Logger('BulkImportPage');

/// Lets the user pick several files or a folder, and choose how to add them
/// to [targetFolder] (null for the root folder).
Future<void> showBulkImport(
  BuildContext context, {
  required String? targetFolder,
  required bool pickFolder,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);

  final Future<PickedFiles> files;
  try {
    if (pickFolder) {
      final folder = await ImportPicker.pickFolder();
      if (folder == null) return;
      files = ImportPicker.listFolder(folder);
    } else {
      final picked = await ImportPicker.pickFiles();
      if (picked == null) return;
      files = Future.value(picked);
    }
  } catch (e, st) {
    _log.warning('Failed to pick files: $e', e, st);
    messenger?.showSnackBar(SnackBar(content: Text(t.bulkImport.pickFailed)));
    return;
  }

  if (!navigator.mounted) return files.ignore();
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => BulkImportPage(files: files, targetFolder: targetFolder),
    ),
  );
}

/// Shows the files that were picked before anything is created,
/// then the progress, and then a summary.
class BulkImportPage extends StatefulWidget {
  const new({super.key, required this.files, required this.targetFolder});

  final Future<PickedFiles> files;

  /// Null for the root folder.
  final String? targetFolder;

  @override
  State<BulkImportPage> createState() => _BulkImportPageState();
}

class _BulkImportPageState extends State<BulkImportPage> {
  ImportPlan? plan;
  var loadingFailed = false;

  BulkImporter? importer;
  Future<ImportSummary>? running;
  var cancelling = false;
  ImportSummary? summary;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void dispose() {
    unawaited(cleanUp());
    super.dispose();
  }

  Future<void> load() async {
    try {
      final files = await widget.files;
      if (!mounted) return await ImportPicker.deleteTemporary(files.files);
      setState(() => plan = ImportPlan(files));
    } catch (e, st) {
      _log.warning('Failed to list files: $e', e, st);
      if (mounted) setState(() => loadingFailed = true);
    }
  }

  Future<void> cleanUp() async {
    try {
      if (plan == null) return await ImportPicker.cancel();
      if (summary == null) await importer?.cancel();
      await running;
      await ImportPicker.deleteTemporary(plan!.picked.files);
    } catch (e, st) {
      _log.warning('Failed to clean up: $e', e, st);
    }
  }

  Future<void> start() async {
    final importer = BulkImporter(
      jobs: plan!.buildJobs(),
      targetFolder: widget.targetFolder,
    );
    running = importer.run();
    setState(() => this.importer = importer);
    final summary = await running;
    if (mounted) setState(() => this.summary = summary);
  }

  void cancel() {
    if (cancelling) return;
    setState(() => cancelling = true);
    unawaited(importer?.cancel());
  }

  @override
  Widget build(BuildContext context) {
    final isRunning = importer != null && summary == null;
    final Widget body;
    if (summary != null) {
      body = _SummaryView(plan: plan!, summary: summary!);
    } else if (isRunning) {
      body = _ProgressView(
        progress: importer!.progress,
        onCancel: cancelling ? null : cancel,
      );
    } else if (loadingFailed) {
      body = _Message(t.bulkImport.pickFailed);
    } else if (plan == null) {
      body = _Message(t.bulkImport.loading, isLoading: true);
    } else {
      body = _ReviewView(
        plan: plan!,
        targetFolder: widget.targetFolder,
        onChanged: () => setState(() {}),
      );
    }

    final numNotes = plan?.buildJobs().length ?? 0;
    return PopScope(
      canPop: !isRunning,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(t.bulkImport.title)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: body,
          ),
        ),
        bottomNavigationBar: isRunning
            ? null
            : SafeArea(
                child: Padding(
                  padding: const .symmetric(horizontal: 16, vertical: 8),
                  child: OverflowBar(
                    alignment: .end,
                    spacing: 8,
                    children: [
                      if (summary != null)
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(t.common.done),
                        )
                      else ...[
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(t.common.cancel),
                        ),
                        FilledButton(
                          onPressed: numNotes == 0 ? null : start,
                          child: Text(t.bulkImport.add(n: numNotes)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class const _Message(final String text, {final bool isLoading = false})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const .all(24),
      child: Column(
        mainAxisSize: .min,
        spacing: 16,
        children: [
          if (isLoading) const CircularProgressIndicator(),
          Text(text, textAlign: .center),
        ],
      ),
    ),
  );
}

class const _SectionTitle(final String text) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const .fromLTRB(16, 24, 16, 4),
    child: Text(text, style: TextTheme.of(context).titleMedium),
  );
}

class const _ReviewView({
  required final ImportPlan plan,
  required final String? targetFolder,
  required final VoidCallback onChanged,
}) extends StatelessWidget {
  void change(VoidCallback callback) {
    callback();
    onChanged();
  }

  Widget buildMenu(ImportItem item) {
    final group = plan.groupOf(item);
    return PopupMenuButton<VoidCallback>(
      tooltip: t.bulkImport.fileOptions,
      onSelected: change,
      itemBuilder: (context) => [
        for (final other in plan.groups)
          if (other != group)
            PopupMenuItem(
              value: () => plan.moveTo(item, other),
              child: Text(
                t.bulkImport.moveTo(name: other.name),
                maxLines: 2,
                overflow: .ellipsis,
              ),
            ),
        if (group == null || group.items.length > 1)
          PopupMenuItem(
            value: () => plan.moveToNewGroup(item),
            child: Text(t.bulkImport.newGroup),
          ),
        if (group != null)
          PopupMenuItem(
            value: () => plan.moveTo(item, null),
            child: Text(t.bulkImport.takeOut),
          ),
      ],
    );
  }

  Widget buildItem(ImportItem item, {int? dragIndex}) {
    final folder = item.file.folder;
    final canMove = plan.mode == .groups && item.file.type != .note;
    return Material(
      key: ObjectKey(item),
      type: .transparency,
      child: ListTile(
        contentPadding: const .symmetric(horizontal: 8),
        onTap: () => change(() => item.selected = !item.selected),
        leading: Checkbox(
          value: item.selected,
          onChanged: (selected) => change(() => item.selected = selected!),
        ),
        title: Text(item.file.name, maxLines: 2, overflow: .ellipsis),
        subtitle: folder.isEmpty
            ? null
            : Text(folder.join('/'), maxLines: 1, overflow: .ellipsis),
        trailing: Row(
          mainAxisSize: .min,
          children: [
            if (canMove) buildMenu(item),
            if (dragIndex != null)
              ReorderableDragStartListener(
                index: dragIndex,
                child: Tooltip(
                  message: t.bulkImport.reorder,
                  child: const Padding(
                    padding: .all(8),
                    child: Icon(Icons.drag_handle),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> buildGroup(ImportGroup group) => [
    SliverToBoxAdapter(
      key: ObjectKey(group),
      child: Padding(
        padding: const .fromLTRB(16, 24, 16, 4),
        child: TextFormField(
          initialValue: group.name,
          decoration: InputDecoration(
            labelText: t.bulkImport.noteName,
            border: const OutlineInputBorder(),
          ),
          onChanged: (name) => group.name = name,
        ),
      ),
    ),
    SliverReorderableList(
      itemCount: group.items.length,
      itemBuilder: (context, i) => buildItem(group.items[i], dragIndex: i),
      onReorderItem: (from, to) =>
          change(() => group.items.insert(to, group.items.removeAt(from))),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final documents = plan.separateDocuments;
    final separate = [...documents, ...plan.notes];
    final groups = switch (plan.mode) {
      .separate => const <ImportGroup>[],
      .groups => plan.groups,
      .single => [plan.single],
    };

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Padding(
                padding: const .fromLTRB(16, 16, 16, 0),
                child: Text(
                  t.bulkImport.targetFolder(
                    folder: targetFolder ?? t.home.library.allNotes,
                  ),
                ),
              ),
              if (plan.picked.isTruncated)
                Padding(
                  padding: const .fromLTRB(16, 8, 16, 0),
                  child: Text(
                    t.bulkImport.truncated(n: ImportPicker.maxFiles),
                    style: TextStyle(color: ColorScheme.of(context).error),
                  ),
                ),
              if (plan.hasSubfolders)
                SwitchListTile(
                  title: Text(t.bulkImport.keepSubfolders),
                  value: plan.keepSubfolders,
                  onChanged: (keep) => change(() => plan.keepSubfolders = keep),
                ),
              if (plan.documents.length > 1) ...[
                _SectionTitle(t.bulkImport.mode),
                RadioGroup<ImportMode>(
                  groupValue: plan.mode,
                  onChanged: (mode) => change(() => plan.mode = mode!),
                  child: Column(
                    children: [
                      for (final (mode, label) in [
                        (ImportMode.separate, t.bulkImport.separate),
                        (ImportMode.groups, t.bulkImport.groups),
                        (ImportMode.single, t.bulkImport.single),
                      ])
                        RadioListTile(value: mode, title: Text(label)),
                    ],
                  ),
                ),
              ],
              if (plan.documents.isEmpty && plan.notes.isEmpty)
                _Message(t.bulkImport.nothingFound),
            ],
          ),
        ),
        for (final group in groups) ...buildGroup(group),
        if (separate.isNotEmpty) ...[
          if (groups.isNotEmpty)
            SliverToBoxAdapter(child: _SectionTitle(t.bulkImport.otherFiles)),
          SliverList.builder(
            itemCount: separate.length,
            itemBuilder: (context, i) => buildItem(separate[i]),
          ),
        ],
        if (plan.skipped.isNotEmpty) ...[
          SliverToBoxAdapter(child: _SectionTitle(t.bulkImport.notSupported)),
          SliverList.builder(
            itemCount: plan.skipped.length,
            itemBuilder: (context, i) => _FileWithReason(
              plan.skipped[i],
              _skippedReason(plan.skipped[i]),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

String _skippedReason(ImportFile file) =>
    file.isSafe ? t.bulkImport.unsupportedType : t.bulkImport.unsafeName;

class const _FileWithReason(final ImportFile file, final String reason)
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(
      [...file.folder, file.name].join('/'),
      maxLines: 2,
      overflow: .ellipsis,
    ),
    subtitle: Text(reason),
  );
}

class const _ProgressView({
  required final ValueNotifier<ImportProgress> progress,

  /// Null if it is already being cancelled.
  required final VoidCallback? onCancel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const .all(24),
    child: ValueListenableBuilder(
      valueListenable: progress,
      builder: (context, progress, _) => Column(
        mainAxisSize: .min,
        spacing: 16,
        children: [
          Text(
            t.bulkImport.adding(
              current: (progress.done + 1).clamp(1, progress.total),
              total: progress.total,
            ),
            style: TextTheme.of(context).titleMedium,
          ),
          LinearProgressIndicator(value: progress.done / progress.total),
          Text(
            progress.fileName,
            maxLines: 2,
            overflow: .ellipsis,
            textAlign: .center,
          ),
          OutlinedButton(
            onPressed: onCancel,
            child: Text(
              onCancel == null ? t.bulkImport.cancelling : t.common.cancel,
            ),
          ),
        ],
      ),
    ),
  );
}

class const _SummaryView({
  required final ImportPlan plan,
  required final ImportSummary summary,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final skipped = [
      for (final file in plan.skipped) (file, _skippedReason(file)),
      for (final file in plan.unselected) (file, t.bulkImport.notSelected),
    ];
    return ListView(
      children: [
        _SectionTitle(
          summary.wasCancelled ? t.bulkImport.cancelled : t.bulkImport.finished,
        ),
        ListTile(
          leading: const Icon(Icons.check_circle_outline),
          title: Text(t.bulkImport.added(n: summary.added.length)),
        ),
        if (summary.failed.isNotEmpty)
          ListTile(
            leading: Icon(
              Icons.error_outline,
              color: ColorScheme.of(context).error,
            ),
            title: Text(t.bulkImport.failed(n: summary.failed.length)),
          ),
        for (final failure in summary.failed)
          _FileWithReason(failure.file, importExceptionText(failure.reason)),
        if (skipped.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.remove_circle_outline),
            title: Text(t.bulkImport.skipped(n: skipped.length)),
          ),
        for (final (file, reason) in skipped) _FileWithReason(file, reason),
      ],
    );
  }
}
