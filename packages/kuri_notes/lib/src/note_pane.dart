// One note: what it is called, who has it, and what it says, all of which is
// written where it stands.

import 'package:flutter/material.dart' hide ListBody;
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'notes.dart';
import 'paper.dart';
import 'parts.dart';
import 'sharing.dart';
import 'strings.dart';
import 'todo_view.dart';

class NotePane extends StatefulWidget {
  const NotePane({
    super.key,
    required this.notes,
    required this.paper,
    required this.onClose,
    required this.onMake,
    this.back = false,
    this.fresh = false,
  });

  final Notes notes;
  final Paper paper;

  /// Goes to where there is no note, as this one is not there any more.
  final VoidCallback onClose;

  /// Makes a note of a text.
  final Future<bool> Function(String text) onMake;

  /// The list is not beside it.
  final bool back;

  /// It was made just now, and the person is about to call it something.
  final bool fresh;

  @override
  State<NotePane> createState() => _NotePaneState();
}

class _NotePaneState extends State<NotePane> {
  Paper get _paper => widget.paper;
  final _text = FocusNode();

  @override
  void initState() {
    super.initState();
    _paper.onRefused = (why) {
      if (mounted) tell(context, NoteStrings.of(context).why(why));
    };
  }

  @override
  void dispose() {
    _paper.onRefused = null;
    _text.dispose();
    super.dispose();
  }

  Future<void> _leave(NoteView note, {required bool deletes}) async {
    final words = NoteStrings.of(context);
    final me = widget.notes.names.me?.id;
    if (me == null) return;
    final sure = await askSure(
      context,
      title: deletes ? words.deleteAsk : words.leaveAsk,
      text: !deletes
          ? words.leaveWhy
          : note.about.shared.isEmpty
          ? words.deleteWhy
          : words.deleteSharedWhy,
      no: words.cancel,
      yes: deletes ? words.delete : words.leaveYes,
    );
    if (!sure || !mounted) return;
    try {
      await _paper.ask(deletes ? Change.delete() : Change.unshare(me));
      _paper.letGo();
      if (mounted) widget.onClose();
    } on BackendError catch (e) {
      if (mounted) tell(context, words.why(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_paper, widget.notes.names]),
    builder: (context, _) {
      final note = _paper.view;
      if (_paper.gone) return _framed(context, _gone(context));
      if (note == null) {
        final words = NoteStrings.of(context);
        final trouble = _paper.trouble ?? widget.notes.trouble;
        return _framed(
          context,
          trouble == null
              ? const Center(child: CircularProgressIndicator())
              : NotRead(
                  words.why(trouble),
                  tryAgain: words.tryAgain,
                  again: () {
                    _paper.look();
                    widget.notes.look();
                  },
                ),
        );
      }
      return _note(context, note);
    },
  );

  Widget _framed(BuildContext context, Widget child) => Column(
    children: [
      if (widget.back)
        Bar(
          title: const SizedBox.shrink(),
          back: widget.onClose,
          backTo: NoteStrings.of(context).notes,
        ),
      Expanded(child: child),
    ],
  );

  Widget _gone(BuildContext context) {
    final words = NoteStrings.of(context);
    final orphaned = _paper.orphaned;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Empty(
              icon: Icons.sticky_note_2_outlined,
              title: words.gone,
              body: words.goneWhy,
            ),
            if (orphaned.trim().isNotEmpty) ...[
              Text(words.goneWords),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: WabColors.of(context).lineColor),
                  ),
                  child: SelectionArea(child: Text(orphaned)),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: () async {
                      if (await widget.onMake(orphaned)) _paper.letGo();
                    },
                    child: Text(words.makeNote),
                  ),
                  TextButton(
                    onPressed: () {
                      _paper.letGo();
                      widget.onClose();
                    },
                    child: Text(words.letGo),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _note(BuildContext context, NoteView note) {
    final words = NoteStrings.of(context);
    final names = widget.notes.names;
    final about = note.about;
    final mine = names.isMe(about.owner) && !about.left;
    // Until it is known who is here, nothing is said of whose it is.
    final known = names.me != null;
    final title = Semantics(
      header: true,
      child: WordsField(
        paper: _paper,
        at: Paper.title,
        label: words.title,
        hint: words.title,
        style: Theme.of(context).textTheme.titleMedium,
        most: Lines(maxTitle),
        starts: widget.fresh,
        onDone: note.body is TextBody ? _text.requestFocus : null,
      ),
    );
    final when = words.when(about.at, widget.notes.now());
    final line = [
      names.isMe(about.by)
          ? words.changedByMe(when)
          : words.changedBy(names.of(about.by), when),
      if (known && !mine && !about.left) words.sharedBy(names.of(about.owner)),
      if (mine && about.shared.isEmpty)
        words.onlyMine
      else if (mine)
        words.sharedWith([for (final dot in about.shared) names.of(dot)]),
    ].join('  ·  ');
    final state = _paper.stuck != null
        ? words.notSaved
        : _paper.sending
        ? words.saving
        : _paper.unsaved
        ? words.notSaved
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          title: title,
          back: widget.back ? widget.onClose : null,
          backTo: widget.back ? words.notes : null,
          actions: [
            IconButton(
              tooltip: mine ? words.share : words.whoHasIt,
              icon: Icon(
                about.shared.isEmpty
                    ? Icons.person_add_alt
                    : Icons.group_outlined,
              ),
              onPressed: () =>
                  showSharing(context, notes: widget.notes, paper: _paper),
            ),
            if (known)
              PopupMenuButton<bool>(
                tooltip: words.options,
                onSelected: (deletes) => _leave(note, deletes: deletes),
                itemBuilder: (_) => [
                  if (mine)
                    PopupMenuItem(value: true, child: Text(words.delete))
                  else
                    PopupMenuItem(value: false, child: Text(words.leave)),
                ],
              ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, room) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // All of this may be much, and what is written needs room.
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: room.maxHeight / 2),
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_paper.stuck != null)
                          Band(
                            words.kept,
                            bad: true,
                            actions: [
                              TextButton(
                                onPressed: _paper.nudge,
                                child: Text(words.tryAgain),
                              ),
                            ],
                          ),
                        if (about.left) Band(words.ownerLeft),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: Wrap(
                            spacing: 16,
                            children: [
                              Text(line, style: small(context)),
                              if (state != null)
                                Semantics(
                                  liveRegion: true,
                                  child: Text(state, style: small(context)),
                                ),
                            ],
                          ),
                        ),
                        for (final at in [
                          Paper.title,
                          if (note.body is TextBody) Paper.text,
                        ])
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Unsettled(paper: _paper, at: at),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: switch (note.body) {
                    TextBody() => _words(context),
                    ListBody() => TodoView(
                      notes: widget.notes,
                      paper: _paper,
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                    ),
                    OtherBody() => Center(child: Text(words.other)),
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _words(BuildContext context) {
    final words = NoteStrings.of(context);
    final links = linksIn(_paper.wordsAt(Paper.text));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: WordsField(
            paper: _paper,
            at: Paper.text,
            label: words.text,
            hint: words.text,
            focus: _text,
            expands: true,
            most: MostBytes(maxWords),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          ),
        ),
        if (links.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                for (final link in links.take(12))
                  TextButton.icon(
                    onPressed: () => widget.notes.host.openLink(link),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text(shortOf(link)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
