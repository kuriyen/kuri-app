// The notes' page: the list of them, and the one that is open, side by side or
// one over the other. Which is open is the app's place: `n/ID`.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'note_pane.dart';
import 'notes.dart';
import 'paper.dart';
import 'parts.dart';
import 'strings.dart';

/// From this width on the list stands beside the note.
const besideWidth = 760.0;
const _listWidth = 320.0;

String placeOf(String note) => 'n/${Uri.encodeComponent(note)}';

/// The note that [place] names; null for the list.
String? noteAt(String place) {
  if (!place.startsWith('n/') || place.length < 3) return null;
  final id = place.substring(2);
  try {
    return Uri.decodeComponent(id);
  } on ArgumentError {
    return id;
  } on FormatException {
    return id;
  }
}

class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.notes});

  final Notes notes;

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  Notes get _notes => widget.notes;
  Host get _host => _notes.host;

  Paper? _paper;

  /// The note was opened from the list, which is a step back.
  bool _fromList = false;

  /// The one that was made just now.
  String? _fresh;
  bool _making = false;

  @override
  void initState() {
    super.initState();
    _host.seen.addListener(_look);
    _host.place.addListener(_come);
    _paper = _notes.open(noteAt(_host.place.value));
    // Whoever listens is told at once, and nothing is drawn yet.
    scheduleMicrotask(() {
      if (mounted) _notes.look();
    });
  }

  @override
  void dispose() {
    _host.seen.removeListener(_look);
    _host.place.removeListener(_come);
    super.dispose();
  }

  void _look() {
    if (_host.seen.value) {
      _notes.look();
    } else {
      _paper?.flushAll();
    }
  }

  void _come() {
    final id = noteAt(_host.place.value);
    if (id == null) _fromList = false;
    if (id == _paper?.id) return;
    if (id != _fresh) _fresh = null;
    setState(() => _paper = _notes.open(id));
  }

  void _open(String note) {
    if (note == _paper?.id) return;
    // From one to the next, back leads to the list.
    final replace = _paper != null;
    if (!replace) _fromList = true;
    _host.go(placeOf(note), replace: replace);
  }

  void _close() {
    if (_fromList) {
      _fromList = false;
      _host.back();
    } else {
      _host.go('', replace: true);
    }
  }

  Future<bool> _make({String? text}) async {
    if (_making) return false;
    setState(() => _making = true);
    try {
      final id = await _notes.make(text: text);
      if (!mounted) return true;
      _fresh = id;
      _open(id);
      return true;
    } on BackendError catch (e) {
      if (mounted) tell(context, NoteStrings.of(context).why(e));
      return false;
    } finally {
      if (mounted) setState(() => _making = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final narrow = box.maxWidth < besideWidth;
      final paper = _paper;
      final pane = paper == null
          ? null
          : NotePane(
              key: ValueKey(paper.id),
              notes: _notes,
              paper: paper,
              back: narrow,
              fresh: paper.id == _fresh,
              onClose: _close,
              onMake: (text) => _make(text: text),
            );
      final list = ListenableBuilder(
        listenable: Listenable.merge([_notes, _notes.names]),
        builder: (context, _) => _list(context),
      );
      if (narrow) return pane ?? list;
      final words = NoteStrings.of(context);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _listWidth,
            child: Apart(child: list),
          ),
          VerticalDivider(width: 1, color: WabColors.of(context).lineColor),
          Expanded(
            child: Apart(
              child:
                  pane ??
                  Empty(
                    icon: Icons.sticky_note_2_outlined,
                    title: words.choose,
                    body: words.chooseWhy,
                  ),
            ),
          ),
        ],
      );
    },
  );

  Widget _list(BuildContext context) {
    final words = NoteStrings.of(context);
    final all = _notes.all;
    final trouble = _notes.trouble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          title: Semantics(
            header: true,
            child: Text(
              words.notes,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          actions: [
            IconButton(
              tooltip: words.newNote,
              icon: const Icon(Icons.note_add_outlined),
              onPressed: _making ? null : () => _make(text: ''),
            ),
            IconButton(
              tooltip: words.newList,
              icon: const Icon(Icons.playlist_add),
              onPressed: _making ? null : _make,
            ),
          ],
        ),
        if (trouble != null && _notes.loaded)
          Band(
            words.why(trouble),
            bad: true,
            actions: [
              TextButton(onPressed: _notes.again, child: Text(words.tryAgain)),
            ],
          ),
        Expanded(
          child: !_notes.loaded
              ? trouble == null
                    ? const Center(child: CircularProgressIndicator())
                    : NotRead(
                        words.why(trouble),
                        tryAgain: words.tryAgain,
                        again: _notes.again,
                      )
              : all.isEmpty
              ? SingleChildScrollView(
                  child: Empty(
                    icon: Icons.sticky_note_2_outlined,
                    title: words.nothing,
                    body: words.nothingWhy,
                  ),
                )
              : ListView.builder(
                  itemCount: all.length + (_notes.hasMore ? 1 : 0),
                  itemBuilder: (context, n) {
                    if (n < all.length) return _row(context, all[n]);
                    return TextButton(
                      onPressed: _notes.more,
                      child: Text(words.more),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, Brief note) {
    final words = NoteStrings.of(context);
    final wab = WabColors.of(context);
    final theme = Theme.of(context).textTheme;
    final names = _notes.names;
    final about = note.about;
    final chosen = note.id == _paper?.id;
    var title = note.title;
    final String start;
    switch (note.start) {
      case TextStart(:final text):
        final lines = [
          for (final line in text.split('\n'))
            if (line.trim().isNotEmpty) line.trim(),
        ];
        // One that is called nothing is known by how it begins.
        if (title.isEmpty && lines.isNotEmpty) title = lines.removeAt(0);
        start = lines.join(' ');
      case ListStart(:final items, :final done, :final first):
        start = items == 0
            ? words.empty
            : done == items
            ? words.allDone
            : [
                for (final item in first)
                  if (item.isNotEmpty) item,
              ].join(words.comma);
      case OtherStart():
        start = '';
    }
    final under = [
      if (_notes.isUnsaved(note.id)) words.notSaved,
      if (note.start case ListStart(:final items, :final done) when done > 0)
        words.doneOf(done, items),
      if (!names.isMe(about.by) && names.of(about.by).isNotEmpty)
        names.of(about.by),
      words.when(about.at, _notes.now()),
    ].join('  ·  ');
    return Semantics(
      container: true,
      button: true,
      selected: chosen,
      child: Material(
        color: chosen
            ? wab.accentColor.withValues(alpha: 0.12)
            : Colors.transparent,
        child: InkWell(
          onTap: () => _open(note.id),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: wab.lineColor)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (note.start is ListStart)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.checklist,
                          size: 18,
                          color: wab.mutedColor,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        title.isEmpty ? words.untitled : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.titleSmall,
                      ),
                    ),
                    if (about.shared.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.group_outlined,
                          size: 16,
                          color: wab.mutedColor,
                          semanticLabel: words.sharedWith([
                            for (final dot in about.shared) names.of(dot),
                          ]),
                        ),
                      ),
                  ],
                ),
                if (start.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      start,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(under, style: small(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
