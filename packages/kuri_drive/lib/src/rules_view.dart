// The owners' page of the drive: which folders the home shares, and with
// whom. The drive answers it on an owner's own app and on the setup page, and
// nowhere else.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart' show Empty, NotRead, small;

import 'folder_pick.dart';
import 'parts.dart' show iconOfPlace;
import 'rule_form.dart';
import 'rules.dart';
import 'rules_strings.dart';

/// Where the person is in it.
sealed class _At {
  const _At();
}

final class _List extends _At {
  const _List();
}

final class _Picking extends _At {
  const _Picking([this.from]);
  final (String, String)? from;
}

final class _Adding extends _At {
  const _Adding(this.root, this.dir);
  final String root;
  final String dir;
}

final class _Changing extends _At {
  const _Changing(this.rule);
  final Rule rule;
}

class RulesView extends StatefulWidget {
  const RulesView({super.key, required this.backend, this.persons});

  /// The way to the home's drive.
  final Backend backend;

  /// Who lives in the home, by name, and what each is called. Null where that
  /// is not known: a person is typed by name then.
  final Map<String, String>? persons;

  @override
  State<RulesView> createState() => _RulesViewState();
}

class _RulesViewState extends State<RulesView> {
  late final _rules = Rules(widget.backend);
  _At _at = const _List();

  @override
  void initState() {
    super.initState();
    unawaited(_rules.read());
  }

  @override
  void dispose() {
    _rules.dispose();
    super.dispose();
  }

  /// The word on what was done last, while it is shown.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _word;

  void _go(_At to) {
    // It would lie over the buttons at the foot.
    _word?.close();
    setState(() => _at = to);
  }

  /// Back at the list, with a word on what was done.
  void _done(String said) {
    _go(const _List());
    final word = _word = ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(said), duration: const Duration(seconds: 5)),
    );
    unawaited(
      word?.closed.then((_) {
        if (_word == word) _word = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: switch (_at) {
        _List() => ListenableBuilder(
          listenable: _rules,
          builder: (context, _) => _list(context),
        ),
        _Picking(:final from) => FolderPick(
          rules: _rules,
          at: from,
          onPicked: (root, dir) => _go(_Adding(root, dir)),
          onBack: () => _go(const _List()),
        ),
        _Adding(:final root, :final dir) => RuleForm.add(
          rules: _rules,
          persons: widget.persons,
          root: root,
          dir: dir,
          onBack: () => _go(_Picking((root, dir))),
          onDone: _done,
        ),
        _Changing(:final rule) => RuleForm.change(
          rules: _rules,
          persons: widget.persons,
          was: rule,
          onBack: () => _go(const _List()),
          onDone: _done,
        ),
      },
    ),
  );

  Widget _list(BuildContext context) {
    final words = RulesStrings.of(context);
    final all = _rules.all;
    if (all == null) {
      return switch (_rules.trouble) {
        null => const Center(child: CircularProgressIndicator()),
        BackendError(code: 'read_only') => Empty(
          icon: Icons.lock_outline,
          title: words.title,
          body: words.notOwner,
        ),
        final why => NotRead(
          words.why(why),
          tryAgain: words.tryAgain,
          again: () => unawaited(_rules.read()),
        ),
      };
    }
    final add = FilledButton.icon(
      icon: const Icon(Icons.add),
      label: Text(words.add),
      onPressed: () => _go(const _Picking()),
    );
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      words.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: words.again,
                  icon: const Icon(Icons.refresh),
                  onPressed: _rules.reading
                      ? null
                      : () => unawaited(_rules.read()),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(words.about, style: small(context)),
          ),
          // The list below is from before.
          if (_rules.trouble case final why?)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                words.why(why),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (all.isEmpty)
            Empty(
              icon: Icons.folder_shared_outlined,
              title: words.none,
              body: words.noneWhy,
            ),
          // Before the folders: after many it would not be found.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Align(
              alignment: all.isEmpty
                  ? Alignment.center
                  : AlignmentDirectional.centerStart,
              child: add,
            ),
          ),
          for (final rule in all) _tile(context, words, rule),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, RulesStrings words, Rule rule) {
    final look = words.whom(rule.look, widget.persons);
    return ListTile(
      key: ValueKey(rule.id),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
      leading: Icon(iconOfPlace(rule.kind)),
      title: Text(rule.name),
      subtitleTextStyle: Theme.of(context).textTheme.bodyMedium,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rule.folder, style: small(context)),
          if (rule.each) Text(words.eachOwn),
          Text(rule.each ? words.eachHas(look) : words.looks(look)),
          Text(words.changes(words.whom(rule.change, widget.persons))),
          if (rule.closed case final why?) Closed(why),
        ],
      ),
      trailing: Tooltip(
        message: words.edit(rule.name),
        child: const Icon(Icons.edit_outlined),
      ),
      onTap: () => _go(_Changing(rule)),
    );
  }
}
