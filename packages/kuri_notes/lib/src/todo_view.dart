// A list of things to do: those still to do, a line for new ones, and those
// that are done.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'notes.dart';
import 'paper.dart';
import 'parts.dart';
import 'strings.dart';

class TodoView extends StatefulWidget {
  const TodoView({
    super.key,
    required this.notes,
    required this.paper,
    required this.padding,
  });

  final Notes notes;
  final Paper paper;
  final EdgeInsets padding;

  @override
  State<TodoView> createState() => _TodoViewState();
}

class _TodoViewState extends State<TodoView> {
  Paper get _paper => widget.paper;

  final _focuses = <String, FocusNode>{};
  late final _adding = TextEditingController(text: _paper.adding);
  final _addFocus = FocusNode();
  bool _showDone = true;

  FocusNode _focusOf(String item) => _focuses[item] ??= FocusNode();

  @override
  void initState() {
    super.initState();
    _paper.addListener(_heard);
  }

  @override
  void dispose() {
    _paper.removeListener(_heard);
    for (final focus in _focuses.values) {
      focus.dispose();
    }
    _adding.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  void _heard() {
    if (_paper.adding != _adding.text) _adding.text = _paper.adding;
  }

  /// Once [item] is drawn, the keyboard goes there.
  void _goTo(String? item) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) (item == null ? _addFocus : _focusOf(item)).requestFocus();
  });

  /// Each line that was ended is an item; what is on the last is still being
  /// written.
  void _wrote(String text) {
    if (!text.contains('\n')) {
      _paper.adding = text;
      return;
    }
    final lines = text.split('\n');
    _adding.value = TextEditingValue(
      text: lines.last,
      selection: TextSelection.collapsed(offset: lines.last.length),
    );
    _paper.adding = lines.last;
    _add(lines.sublist(0, lines.length - 1));
  }

  void _add(List<String> lines) {
    final texts = [
      for (final line in lines)
        if (line.trim().isNotEmpty) line.trim(),
    ];
    if (texts.isNotEmpty) _paper.add(texts, To.last);
  }

  void _addAll() {
    final text = _adding.text;
    _adding.clear();
    _paper.adding = '';
    _add(text.split('\n'));
    _addFocus.requestFocus();
  }

  void _remove(Item item, {String? then}) {
    final words = NoteStrings.of(context);
    final back = _paper.remove({item.id});
    if (item.text.isNotEmpty) {
      tell(context, words.removed, action: words.undo, then: back);
    }
    if (then != null) _goTo(then);
  }

  Future<void> _removeDone(List<Item> done) async {
    final words = NoteStrings.of(context);
    final sure = await askSure(
      context,
      title: words.removeDoneAsk,
      text: words.removeDoneWhy(done.length),
      no: words.cancel,
      yes: words.remove,
    );
    if (sure) _paper.remove({for (final item in done) item.id});
  }

  void _shift(List<Item> todo, int at, int by) {
    final to = at + by;
    if (to < 0 || to >= todo.length) return;
    _put(todo, at, to);
  }

  /// Puts what is the [from]th of those to do where the [to]th is.
  void _put(List<Item> todo, int from, int to) {
    if (from == to) return;
    final rest = [...todo]..removeAt(from);
    _paper.move(todo[from].id, to == 0 ? To.first : To.after(rest[to - 1].id));
  }

  Widget _item(Item item, List<Item> todo, int at) {
    final words = NoteStrings.of(context);
    final wab = WabColors.of(context);
    final names = widget.notes.names;
    final done = item.done;
    final key = Paper.item(item.id);
    final links = linksIn(item.text);
    final focus = _focusOf(item.id);
    return CallbackShortcuts(
      bindings: {
        if (done == null) ...{
          const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
              _shift(todo, at, -1),
          const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
              _shift(todo, at, 1),
        },
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.backspace &&
              focus.hasFocus &&
              _paper.wordsAt(key).isEmpty) {
            _remove(item, then: at > 0 ? todo[at - 1].id : null);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: item.text.isEmpty ? words.item : item.text,
              child: Checkbox(
                value: done != null,
                onChanged: (on) {
                  _paper
                    ..flush(key)
                    ..tick({item.id}, on ?? false);
                },
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WordsField(
                    paper: _paper,
                    at: key,
                    label: words.item,
                    focus: focus,
                    lines: true,
                    most: Lines(maxItem),
                    style: done == null
                        ? null
                        : TextStyle(
                            color: wab.mutedColor,
                            decoration: TextDecoration.lineThrough,
                          ),
                    onLines: (more) {
                      final ids = _paper.add(more, To.after(item.id));
                      _goTo(ids.last);
                    },
                  ),
                  if (done != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        words.doneBy(
                          names.isMe(done.by) ? words.you : names.of(done.by),
                          words.when(done.at, widget.notes.now()),
                        ),
                        style: small(context),
                      ),
                    ),
                  Unsettled(paper: _paper, at: key),
                ],
              ),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: words.optionsOf(item.text),
              onSelected: (what) => what(),
              itemBuilder: (_) => [
                for (final link in links.take(3))
                  PopupMenuItem(
                    value: () => widget.notes.host.openLink(link),
                    child: Text(words.openAt(shortOf(link))),
                  ),
                if (done == null && at > 0)
                  PopupMenuItem(
                    value: () => _shift(todo, at, -1),
                    child: Text(words.moveUp),
                  ),
                if (done == null && at < todo.length - 1)
                  PopupMenuItem(
                    value: () => _shift(todo, at, 1),
                    child: Text(words.moveDown),
                  ),
                PopupMenuItem(
                  value: () => _remove(item),
                  child: Text(words.remove),
                ),
              ],
            ),
            if (done == null)
              // The menu moves it too, for whoever does not drag.
              ExcludeSemantics(
                child: ReorderableDragStartListener(
                  index: at,
                  child: Tooltip(
                    message: words.drag,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 20,
                          color: wab.mutedColor,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(width: 44),
          ],
        ),
      ),
    );
  }

  Widget _orphan(({String id, String text}) orphan) {
    final words = NoteStrings.of(context);
    final wab = WabColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(border: Border.all(color: wab.sealInkColor)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words.orphan, style: TextStyle(color: wab.sealInkColor)),
          const SizedBox(height: 6),
          SelectionArea(child: Text(orphan.text)),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: () => _paper.putBack(orphan.id),
                child: Text(words.putBack),
              ),
              TextButton(
                onPressed: () => _paper.takeTheirs(Paper.item(orphan.id)),
                child: Text(words.letGo),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final words = NoteStrings.of(context);
    final wab = WabColors.of(context);
    final items = _paper.items;
    final todo = [
      for (final item in items)
        if (item.done == null) item,
    ];
    final done = [
      for (final item in items)
        if (item.done != null) item,
    ];
    final there = {for (final item in items) item.id};
    _focuses.removeWhere((id, focus) {
      if (there.contains(id)) return false;
      // Its field goes with this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => focus.dispose());
      return true;
    });
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: widget.padding.copyWith(bottom: 0),
          sliver: SliverReorderableList(
            itemCount: todo.length,
            onReorderItem: (from, to) => _put(todo, from, to),
            proxyDecorator: (child, _, _) => Material(
              color: wab.backgroundColor,
              shape: Border.all(color: wab.lineColor),
              child: child,
            ),
            itemBuilder: (context, at) => KeyedSubtree(
              key: ValueKey(todo[at].id),
              child: _item(todo[at], todo, at),
            ),
          ),
        ),
        SliverPadding(
          padding: widget.padding.copyWith(top: 0),
          sliver: SliverList.list(
            children: [
              for (final orphan in _paper.orphans) _orphan(orphan),
              Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: Icon(Icons.add, size: 20, color: wab.mutedColor),
                  ),
                  Expanded(
                    child: Semantics(
                      label: words.addItem,
                      child: TextField(
                        controller: _adding,
                        focusNode: _addFocus,
                        maxLines: null,
                        inputFormatters: [Lines(maxItem)],
                        onChanged: _wrote,
                        decoration: InputDecoration(
                          hintText: words.addItem,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_paper.adding.trim().isNotEmpty)
                    IconButton(
                      tooltip: words.addItem,
                      icon: const Icon(Icons.check),
                      onPressed: _addAll,
                    ),
                ],
              ),
              if (done.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        expanded: _showDone,
                        button: true,
                        child: InkWell(
                          onTap: () => setState(() => _showDone = !_showDone),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _showDone
                                      ? Icons.expand_more
                                      : Icons.chevron_right,
                                  size: 20,
                                  color: wab.mutedColor,
                                ),
                                const SizedBox(width: 16),
                                Flexible(
                                  child: Text(
                                    '${words.done}  ${done.length}',
                                    style: small(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: words.removeDone,
                      icon: const Icon(Icons.delete_sweep_outlined),
                      onPressed: () => _removeDone(done),
                    ),
                  ],
                ),
                if (_showDone)
                  for (final item in done)
                    KeyedSubtree(
                      key: ValueKey(item.id),
                      child: _item(item, const [], 0),
                    ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
