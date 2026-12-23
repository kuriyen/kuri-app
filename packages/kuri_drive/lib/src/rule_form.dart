// One shared folder: what it is called, and who may look at it and change it;
// before it is shared, and after.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Bar, askSure, small;
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'rules.dart';
import 'rules_strings.dart';

class RuleForm extends StatefulWidget {
  /// To share the folder [dir] of [root].
  const RuleForm.add({
    super.key,
    required this.rules,
    this.persons,
    required String this.root,
    required String this.dir,
    required this.onBack,
    required this.onDone,
  }) : was = null;

  /// To change [was].
  const RuleForm.change({
    super.key,
    required this.rules,
    this.persons,
    required Rule this.was,
    required this.onBack,
    required this.onDone,
  }) : root = null,
       dir = null;

  final Rules rules;

  /// Who lives in the home, by name, and what each is called; null where that
  /// is not known.
  final Map<String, String>? persons;
  final String? root;
  final String? dir;
  final Rule? was;
  final VoidCallback onBack;

  /// It is done, and this says what.
  final void Function(String said) onDone;

  @override
  State<RuleForm> createState() => _RuleFormState();
}

/// Who is chosen, and a name typed that was not added yet.
class _Choice {
  _Choice(this.allowed);

  Allowed allowed;
  final typed = TextEditingController();

  /// With what is typed too: whoever saves meant it.
  Allowed get whole => _with(typed.text);

  Allowed _with(String person) {
    final name = person.trim();
    return name.isEmpty || !takesPersons || allowed.persons.contains(name)
        ? allowed
        : Allowed(allowed.group, [...allowed.persons, name]);
  }

  /// Nobody is nobody, everyone has them already, and of a group that is not
  /// known here nothing is sent.
  bool get takesPersons => switch (allowed.group) {
    Group.owners || Group.adults => true,
    _ => false,
  };

  void add() {
    allowed = _with(typed.text);
    typed.clear();
  }

  void to(Allowed allowed) {
    this.allowed = allowed;
    typed.clear();
  }
}

class _RuleFormState extends State<RuleForm> {
  /// The place as it was last seen; null while it is none.
  late Rule? _was = widget.was;

  late final String _root = widget.root ?? _was!.root;
  late final String _dir = widget.dir ?? _was!.dir;

  static const _owners = Allowed(Group.owners);

  late final _name = TextEditingController(text: _was?.name ?? _called());
  late String _kind = _was?.kind ?? 'files';
  bool _each = false;
  late final _look = _Choice(_was?.look ?? _owners);
  late final _change = _Choice(_was?.change ?? _owners);

  bool _busy = false;
  String? _nameWrong;
  String? _trouble;

  /// What the folder is called on the disk.
  String _called() {
    final path = folderIn(_root, _dir);
    return path.substring(path.lastIndexOf('/') + 1);
  }

  bool get _isEach => _was?.each ?? _each;

  @override
  void didUpdateWidget(RuleForm old) {
    super.didUpdateWidget(old);
    // What was typed is not seen any more, and is not to be saved unseen.
    if (old.persons == null && widget.persons != null) {
      _look.typed.clear();
      _change.typed.clear();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _look.typed.dispose();
    _change.typed.dispose();
    super.dispose();
  }

  bool get _changed =>
      _name.text.trim() != (_was?.name ?? _called()) ||
      _kind != (_was?.kind ?? 'files') ||
      _each ||
      _look.whole != (_was?.look ?? _owners) ||
      _change.whole != (_was?.change ?? _owners);

  /// Whether [rule] is what was chosen here: a change whose answer was lost
  /// may have been made.
  bool _chosen(Rule? rule) =>
      rule != null &&
      rule.root == _root &&
      rule.dir == _dir &&
      rule.each == _isEach &&
      rule.name == _name.text.trim() &&
      rule.kind == _kind &&
      rule.look == _look.whole &&
      (rule.change == _change.whole ||
          (rule.onlyRead && _was == null && _change.whole == _owners));

  Future<void> _save() async {
    final words = RulesStrings.of(context);
    final name = _name.text.trim();
    final was = _was;
    setState(() {
      _nameWrong = name.isEmpty ? words.nameNeeded : null;
      _trouble = null;
    });
    if (_nameWrong != null) return;
    if (was != null && !_changed) return widget.onBack();
    final (look, change) = (_look.whole, _change.whole);
    await _doing(
      words,
      done: was == null ? words.shared(name) : words.saved(name),
      () => was == null
          ? widget.rules.add(
              root: _root,
              dir: _dir,
              name: name,
              kind: _kind,
              each: _each,
              look: look,
              // Not said, it is nobody where the disk takes no change.
              change: change == _owners ? null : change,
            )
          : widget.rules.alter(
              was,
              name: name == was.name ? null : name,
              kind: _kind == was.kind ? null : _kind,
              look: look == was.look ? null : look,
              change: change == was.change ? null : change,
            ),
      made: _chosen,
    );
  }

  Future<void> _stop() async {
    final words = RulesStrings.of(context);
    final was = _was!;
    final sure = await askSure(
      context,
      title: words.stopSure(was.name),
      text: words.stopWhy,
      no: words.cancel,
      yes: words.stop,
    );
    if (!sure || !mounted) return;
    await _doing(
      words,
      done: words.stopped(was.name),
      () => widget.rules.remove(was),
      made: (now) => now == null,
    );
  }

  /// Does [what]. Where it was refused, or not answered, [made] tells of how
  /// it is now whether it was done all the same.
  Future<void> _doing(
    RulesStrings words,
    Future<Object?> Function() what, {
    required String done,
    required bool Function(Rule? now) made,
  }) async {
    setState(() {
      _busy = true;
      _trouble = null;
    });
    try {
      await what();
      if (mounted) widget.onDone(done);
    } on BackendError catch (e) {
      if (!mounted) return;
      final rules = widget.rules;
      final was = _was;
      final now = was == null
          ? rules.all
                ?.where((r) => r.root == _root && r.dir == _dir)
                .firstOrNull
          : rules.rule(was.id);
      final known = rules.trouble == null;
      if (known && made(now)) return widget.onDone(done);
      if (known && was != null && now == null) {
        return widget.onDone(words.removedElsewhere);
      }
      setState(() {
        _busy = false;
        if (known && was != null && now!.tag != was.tag) {
          _showNow(now);
          _trouble = words.changedElsewhere;
        } else {
          _trouble = switch (e.offline) {
            true when known => words.notDone,
            true => words.unsure,
            false => words.why(e),
          };
        }
      });
    }
  }

  void _showNow(Rule now) {
    _was = now;
    _name.text = now.name;
    _kind = now.kind;
    _look.to(now.look);
    _change.to(now.change);
  }

  Future<void> _back() async {
    if (_busy) return;
    final words = RulesStrings.of(context);
    if (_changed &&
        !await askSure(
          context,
          title: words.leave,
          text: words.leaveWhy,
          no: words.stay,
          yes: words.discard,
        )) {
      return;
    }
    if (mounted) widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    final words = RulesStrings.of(context);
    final was = _was;
    const gap = SizedBox(height: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: () => unawaited(_back()),
          backTo: words.back,
          title: Semantics(
            header: true,
            child: Text(
              was?.name ?? words.add,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(words.folder, style: small(context)),
                Text(folderIn(_root, _dir)),
                if (was != null) ...[
                  if (was.each) Text(words.eachOwn),
                  const SizedBox(height: 4),
                  Text(words.fixed, style: small(context)),
                ],
                if (was?.closed case final why?) ...[
                  const SizedBox(height: 12),
                  Closed(why),
                ],
                gap,
                TextField(
                  controller: _name,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    labelText: words.name,
                    errorText: _nameWrong,
                  ),
                  onSubmitted: (_) => unawaited(_save()),
                ),
                gap,
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: words.kind),
                  items: [
                    for (final kind in {...words.kinds.keys, _kind})
                      if (kind != 'other' || _kind == 'other')
                        DropdownMenuItem(
                          value: kind,
                          child: Text(words.kindOf(kind)),
                        ),
                  ],
                  onChanged: _busy
                      ? null
                      : (kind) => setState(() => _kind = kind!),
                ),
                if (was == null) ...[
                  gap,
                  CheckboxListTile(
                    value: _each,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(words.each),
                    subtitle: Text(words.eachWhy, style: small(context)),
                    onChanged: _busy
                        ? null
                        : (each) => setState(() => _each = each!),
                  ),
                ],
                gap,
                _who(
                  words,
                  _look,
                  label: _isEach ? words.eachLook : words.mayLook,
                  note: words.ownersToo,
                  groups: const [Group.owners, Group.adults, Group.everyone],
                ),
                // So that the note above is not taken for the next one's.
                const SizedBox(height: 32),
                if (was?.onlyRead ?? false) ...[
                  Text(
                    _isEach ? words.eachChange : words.mayChange,
                    style: small(context),
                  ),
                  Text(words.onlyRead),
                ] else
                  _who(
                    words,
                    _change,
                    label: _isEach ? words.eachChange : words.mayChange,
                    note: _change.allowed.group == Group.nobody
                        ? words.nobodyWhy
                        : words.changersToo,
                    groups: const [
                      Group.nobody,
                      Group.owners,
                      Group.adults,
                      Group.everyone,
                    ],
                  ),
                const SizedBox(height: 28),
                if (_trouble case final trouble?) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      trouble,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: _busy ? null : () => unawaited(_save()),
                      child: Text(was == null ? words.share : words.save),
                    ),
                    if (was != null)
                      TextButton(
                        onPressed: _busy ? null : () => unawaited(_stop()),
                        child: Text(words.stop),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// What [person] is called. One who is not in the home may be so for having
  /// been typed, or for having left.
  String _whose(RulesStrings words, String person) => switch (widget.persons) {
    null => person,
    final persons => persons[person] ?? words.notHere(person),
  };

  /// One more of those who live in the home.
  Widget _pick(
    RulesStrings words,
    _Choice choice,
    Map<String, String> persons,
  ) {
    final named = choice.allowed.persons;
    final left = [
      for (final person in persons.keys)
        if (!named.contains(person)) person,
    ];
    return DropdownButtonFormField<String>(
      // One that was chosen is among the others, and it asks again.
      key: ValueKey((choice, named.length)),
      isExpanded: true,
      decoration: InputDecoration(
        labelText: words.persons,
        helperText: left.isEmpty ? words.nobodyLeft : null,
      ),
      hint: Text(words.choosePerson),
      items: [
        for (final person in left)
          DropdownMenuItem(
            value: person,
            child: Text(
              persons[person] == person
                  ? person
                  : '${persons[person]} ($person)',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _busy || left.isEmpty
          ? null
          : (person) => setState(() {
              choice.allowed = Allowed(choice.allowed.group, [
                ...named,
                person!,
              ]);
            }),
    );
  }

  Widget _who(
    RulesStrings words,
    _Choice choice, {
    required String label,
    required String note,
    required List<Group> groups,
  }) {
    final allowed = choice.allowed;
    void add() => setState(choice.add);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<Group>(
          initialValue: allowed.group,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            helperText: note,
            helperMaxLines: 3,
          ),
          items: [
            for (final group in {...groups, allowed.group})
              DropdownMenuItem(value: group, child: Text(words.groups[group]!)),
          ],
          onChanged: _busy
              ? null
              : (group) => setState(() {
                  choice.allowed = Allowed(group!, allowed.persons);
                  if (!choice.takesPersons) choice.to(Allowed(group));
                }),
        ),
        if (allowed.persons.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final person in allowed.persons)
                InputChip(
                  label: Text(_whose(words, person)),
                  backgroundColor: WabColors.of(context).surfaceColor,
                  side: BorderSide(color: WabColors.of(context).lineColor),
                  deleteButtonTooltipMessage: words.takeOut(
                    _whose(words, person),
                  ),
                  onDeleted: _busy || !choice.takesPersons
                      ? null
                      : () => setState(() {
                          choice.allowed = Allowed(allowed.group, [
                            for (final p in allowed.persons)
                              if (p != person) p,
                          ]);
                        }),
                ),
            ],
          ),
        ],
        if (choice.takesPersons) ...[
          const SizedBox(height: 10),
          if (widget.persons case final persons?)
            _pick(words, choice, persons)
          else
            TextField(
              controller: choice.typed,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: words.persons,
                helperText: words.personsWhy,
                helperMaxLines: 3,
                suffixIcon: TextButton(
                  onPressed: _busy ? null : add,
                  child: Text(words.addPerson),
                ),
              ),
              // The keyboard stays, for the next.
              onEditingComplete: add,
            ),
        ],
      ],
    );
  }
}

/// That nobody gets anything from a place now, and the drive's word for why.
class Closed extends StatelessWidget {
  const Closed(this.why, {super.key});
  final String why;

  @override
  Widget build(BuildContext context) => Text(
    '${RulesStrings.of(context).closed} $why',
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );
}
