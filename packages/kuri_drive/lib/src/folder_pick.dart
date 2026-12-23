// Going through the folders of the home's machine, to pick one: to share, or
// for something that no shared folder may be.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart' show Bar, Empty, NotRead, small;
import 'package:wabisabi/theme/wab_colors.dart';

import 'rules.dart';
import 'rules_strings.dart';

/// The folders of the home's machine, to choose one for something else than
/// sharing it. The drive shows them to owners alone.
class FolderPicker extends StatefulWidget {
  const FolderPicker({
    super.key,
    required this.backend,
    required this.onPicked,
    required this.onBack,
  });

  /// The way to the home's drive.
  final Backend backend;

  /// Is told the folder's whole path on that machine.
  final void Function(String path) onPicked;
  final VoidCallback onBack;

  @override
  State<FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<FolderPicker> {
  late final _rules = Rules(widget.backend);

  @override
  void initState() {
    super.initState();
    // For what the shared ones are called.
    unawaited(_rules.read());
  }

  @override
  void dispose() {
    _rules.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _rules,
    builder: (context, _) => FolderPick(
      rules: _rules,
      shares: false,
      onPicked: (root, dir) => widget.onPicked(folderIn(root, dir)),
      onBack: widget.onBack,
    ),
  );
}

class FolderPick extends StatefulWidget {
  const FolderPick({
    super.key,
    required this.rules,
    this.at,
    this.shares = true,
    required this.onPicked,
    required this.onBack,
  });

  final Rules rules;

  /// Where the person was before, a root and a folder of it.
  final (String, String)? at;

  /// Whether it is picked to be shared.
  final bool shares;
  final void Function(String root, String dir) onPicked;
  final VoidCallback onBack;

  @override
  State<FolderPick> createState() => _FolderPickState();
}

class _FolderPickState extends State<FolderPick> {
  List<String>? _roots;

  /// Where the person is; no root is chosen yet while it is null.
  String? _root;
  String _dir = '';

  List<Folder> _folders = const [];
  String? _next;
  bool _free = false;

  /// The place it is: a whole disk may be one, and nothing in it is listed.
  String? _place;
  bool _loaded = false;
  bool _loading = false;
  BackendError? _trouble;

  /// Counts the ways taken, so that only the answer to the last is heard.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_readRoots());
  }

  Future<void> _readRoots() async {
    setState(() => _trouble = null);
    try {
      final roots = await widget.rules.roots();
      if (!mounted) return;
      setState(() => _roots = roots);
      if (widget.at case (final root, final dir)?) {
        unawaited(_go(root, dir));
      } else if (roots.length == 1) {
        // One is no choice.
        unawaited(_go(roots.single, ''));
      }
    } on BackendError catch (e) {
      if (mounted) setState(() => _trouble = e);
    }
  }

  Future<void> _go(String root, String dir) {
    _root = root;
    _dir = dir;
    _folders = const [];
    _next = null;
    _loaded = false;
    return _read();
  }

  Future<void> _read() async {
    final turn = ++_turn;
    setState(() {
      _loading = true;
      _trouble = null;
    });
    try {
      final page = await widget.rules.browse(_root!, _dir, after: _next);
      if (!mounted || turn != _turn) return;
      setState(() {
        _folders = [..._folders, ...page.items];
        _next = page.next;
        _free = page.free;
        _place = page.place;
        _loaded = true;
        _loading = false;
      });
    } on BackendError catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        _trouble = e;
        _loading = false;
      });
    }
  }

  void _up() {
    final root = _root;
    if (root == null) return widget.onBack();
    if (_dir.isNotEmpty) {
      final cut = _dir.lastIndexOf('/');
      return unawaited(_go(root, cut < 0 ? '' : _dir.substring(0, cut)));
    }
    if (_roots!.length == 1) return widget.onBack();
    _turn++;
    setState(() {
      _root = null;
      _trouble = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final words = RulesStrings.of(context);
    final root = _root;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: _up,
          backTo: root == null || (_dir.isEmpty && _roots!.length == 1)
              ? words.back
              : _dir.isEmpty
              ? words.pick
              : words.up(switch (_dir.lastIndexOf('/')) {
                  < 0 => root,
                  final cut => folderIn(root, _dir.substring(0, cut)),
                }),
          title: Semantics(
            header: true,
            child: Text(
              root == null ? words.pick : folderIn(root, _dir),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        Expanded(
          child: root == null
              ? _choice(context, words)
              : _inside(context, words),
        ),
        if (root != null && _loaded && _place == null)
          _foot(context, words, root),
      ],
    );
  }

  Widget _choice(BuildContext context, RulesStrings words) {
    final roots = _roots;
    if (_trouble case final why?) {
      return NotRead(
        _why(words, why),
        tryAgain: words.tryAgain,
        again: () => unawaited(_readRoots()),
      );
    }
    if (roots == null) return const Center(child: CircularProgressIndicator());
    if (roots.isEmpty) {
      return Empty(
        icon: Icons.folder_off_outlined,
        title: words.noRoots,
        body: words.noRootsWhy,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        children: [
          for (final root in roots)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.storage_outlined),
              title: Text(root),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(_go(root, '')),
            ),
        ],
      ),
    );
  }

  /// The drive shows them to owners alone, and says `read_only` to others.
  String _why(RulesStrings words, BackendError e) =>
      e.code == 'read_only' ? words.notOwner : words.why(e);

  String _already(RulesStrings words, String place) =>
      words.already(widget.rules.rule(place)?.name);

  Widget _inside(BuildContext context, RulesStrings words) {
    if (!_loaded) {
      return switch (_trouble) {
        final why? => NotRead(
          _why(words, why),
          tryAgain: words.tryAgain,
          again: () => unawaited(_read()),
        ),
        null => const Center(child: CircularProgressIndicator()),
      };
    }
    if (_place case final place?) {
      return Empty(
        icon: Icons.folder_shared_outlined,
        title: _already(words, place),
        body: widget.shares ? words.alreadyWhy : words.takenWhy,
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Text(
              _folders.isEmpty
                  ? words.noFolders
                  : widget.shares
                  ? words.pickWhy
                  : words.chooseWhy,
              style: small(context),
            ),
          ),
          for (final folder in _folders) _folder(context, words, folder),
          if (_trouble case final why?)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_why(words, why), textAlign: TextAlign.center),
            ),
          if (_next != null)
            Center(
              child: TextButton(
                onPressed: _loading ? null : () => unawaited(_read()),
                child: Text(words.more),
              ),
            ),
        ],
      ),
    );
  }

  Widget _folder(BuildContext context, RulesStrings words, Folder folder) {
    final note = switch (folder) {
      Folder(bad: true) => words.badName,
      Folder(place: final id?) => _already(words, id),
      Folder(free: false) => words.holds,
      _ => null,
    };
    return ListTile(
      key: ValueKey(folder.name),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      enabled: folder.opens,
      leading: Icon(
        folder.place == null
            ? Icons.folder_outlined
            : Icons.folder_shared_outlined,
      ),
      title: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: note == null ? null : Text(note, style: small(context)),
      trailing: folder.opens ? const Icon(Icons.chevron_right) : null,
      onTap: folder.opens
          ? () => unawaited(
              _go(_root!, _dir.isEmpty ? folder.name : '$_dir/${folder.name}'),
            )
          : null,
    );
  }

  Widget _foot(BuildContext context, RulesStrings words, String root) =>
      Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: WabColors.of(context).lineColor),
          ),
        ),
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            if (!_free)
              Text(
                widget.shares ? words.notFree : words.notWhole,
                style: small(context),
              ),
            FilledButton(
              onPressed: _free ? () => widget.onPicked(root, _dir) : null,
              child: Text(widget.shares ? words.shareThis : words.chooseThis),
            ),
          ],
        ),
      );
}
