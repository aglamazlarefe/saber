import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_service.dart';
import 'package:saber/i18n/strings.g.dart';

/// Proposals from Claude, grouped by target folder. Nothing moves until the
/// user applies a proposal. All text from Claude is shown as plain text.
class ProposalsPage extends StatefulWidget {
  const new({super.key});

  @override
  State<ProposalsPage> createState() => _ProposalsPageState();
}

class _ProposalsPageState extends State<ProposalsPage> {
  McpProposalStore? _store;
  List<McpProposal> _proposals = const [];
  final _selected = <String>{};
  var _busy = false;

  @override
  void initState() {
    super.initState();
    McpService.pendingProposals.addListener(_load);
    unawaited(_load());
  }

  @override
  void dispose() {
    McpService.pendingProposals.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final store = _store ??= await McpService.proposals();
    final proposals = await store.all();
    if (!mounted) return;
    setState(() {
      _proposals = proposals;
      _selected.removeWhere(
        (id) => !proposals.any(
          (p) => p.id == id && p.status == McpProposalStatus.pending,
        ),
      );
    });
  }

  Future<void> _apply() async {
    final store = _store;
    if (store == null || _selected.isEmpty) return;
    setState(() => _busy = true);
    final byId = {for (final p in _proposals) p.id: p};
    final outcomes = await McpProposalActions.apply(
      store,
      _selected.toList(),
      McpService.access,
    );
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);

    var moved = 0, missing = 0, rejected = 0;
    final renamed = <String>[];
    for (final outcome in outcomes) {
      switch (outcome.status) {
        case McpProposalStatus.applied:
          moved++;
          final path = outcome.path;
          final original = byId[outcome.id]?.notePath;
          if (path != null &&
              original != null &&
              _nameOf(path) != _nameOf(original)) {
            renamed.add(_nameOf(path));
          }
        case McpProposalStatus.missing:
          missing++;
        case McpProposalStatus.rejected:
          rejected++;
        default:
          break;
      }
    }
    final messages = [
      if (moved > 0) t.mcp.applyDone(n: moved),
      if (missing > 0) t.mcp.applyMissing(n: missing),
      if (rejected > 0) t.mcp.applyRejected(n: rejected),
      for (final name in renamed) t.mcp.applyRenamed(name: name),
    ];
    if (messages.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(messages.join(' '))));
    }
  }

  Future<void> _undo(McpProposal proposal) async {
    final store = _store;
    if (store == null) return;
    setState(() => _busy = true);
    final outcomes = await McpProposalActions.undo(store, [proposal.id]);
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    final moved = outcomes.where((o) => o.status == McpProposalStatus.undone);
    if (moved.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.mcp.undoDone(n: moved.length))));
    }
  }

  /// A checkbox that selects or deselects all of [ids].
  Widget _selectAllTile(Set<String> ids, {required Widget title}) {
    final selected = ids.where(_selected.contains).length;
    return CheckboxListTile(
      title: title,
      value: switch (selected) {
        0 => false,
        _ when selected == ids.length => true,
        _ => null,
      },
      tristate: true,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: _busy
          ? null
          : (_) => setState(() {
              if (selected == ids.length) {
                _selected.removeAll(ids);
              } else {
                _selected.addAll(ids);
              }
            }),
    );
  }

  Widget _folderTitle(String folder) => Text(
    t.mcp.moveTo(folder: folder),
    style: Theme.of(context).textTheme.titleSmall,
  );

  static Set<String> _pendingIds(List<McpProposal> proposals) => {
    for (final proposal in proposals)
      if (proposal.status == McpProposalStatus.pending) proposal.id,
  };

  static String _nameOf(String path) =>
      path.substring(path.lastIndexOf('/') + 1);

  @override
  Widget build(BuildContext context) {
    final byFolder = <String, List<McpProposal>>{};
    for (final proposal in _proposals) {
      (byFolder[proposal.folder] ??= []).add(proposal);
    }
    final folders = byFolder.keys.toList()..sort();
    final pending = _pendingIds(_proposals);

    return Scaffold(
      appBar: AppBar(title: Text(t.mcp.proposalsTitle)),
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _apply,
              icon: const Icon(Icons.drive_file_move),
              label: Text(t.mcp.apply),
            ),
      body: _proposals.isEmpty
          ? Center(child: Text(t.mcp.noProposals))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                if (pending.length > 1)
                  _selectAllTile(
                    pending,
                    title: Text(
                      '${t.backup.restore.selectAll} (${pending.length})',
                    ),
                  ),
                for (final folder in folders) ...[
                  if (_pendingIds(byFolder[folder]!) case final ids
                      when folders.length > 1 && ids.length > 1)
                    _selectAllTile(ids, title: _folderTitle(folder))
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 4),
                      child: _folderTitle(folder),
                    ),
                  for (final proposal in byFolder[folder]!)
                    _ProposalTile(
                      proposal: proposal,
                      checked: _selected.contains(proposal.id),
                      busy: _busy,
                      onChecked: (value) => setState(() {
                        if (value == true) {
                          _selected.add(proposal.id);
                        } else {
                          _selected.remove(proposal.id);
                        }
                      }),
                      onUndo: () => _undo(proposal),
                    ),
                ],
              ],
            ),
    );
  }
}

class _ProposalTile extends StatelessWidget {
  const new({
    required this.proposal,
    required this.checked,
    required this.busy,
    required this.onChecked,
    required this.onUndo,
  });

  final McpProposal proposal;
  final bool checked;
  final bool busy;
  final ValueChanged<bool?> onChecked;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final pending = proposal.status == McpProposalStatus.pending;
    final applied = proposal.status == McpProposalStatus.applied;
    final statusText = switch (proposal.status) {
      McpProposalStatus.pending => t.mcp.statusPending,
      McpProposalStatus.applied => t.mcp.statusApplied,
      McpProposalStatus.undone => t.mcp.statusUndone,
      McpProposalStatus.missing => t.mcp.statusMissing,
      McpProposalStatus.rejected => t.mcp.statusRejected,
    };
    final name = proposal.notePath.substring(
      proposal.notePath.lastIndexOf('/') + 1,
    );
    return Card(
      child: ListTile(
        leading: pending
            ? Checkbox(value: checked, onChanged: busy ? null : onChecked)
            : null,
        title: Text(name),
        subtitle: Text('${proposal.reason}\n$statusText'),
        isThreeLine: true,
        trailing: applied
            ? TextButton(
                onPressed: busy ? null : onUndo,
                child: Text(t.mcp.undo),
              )
            : null,
      ),
    );
  }
}
