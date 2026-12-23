// The owners' page of who lives in the home: everyone, then one of them.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Bar;

import 'doing.dart';
import 'household.dart';
import 'page_frame.dart';
import 'pair_view.dart';
import 'person_view.dart';
import 'strings.dart';

/// Where the owner is in it.
sealed class _At {
  const _At();
}

final class _All extends _At {
  const _All();
}

final class _Adding extends _At {
  const _Adding();
}

final class _One extends _At {
  const _One(this.person, {this.wrong});
  final String person;

  /// What did not work on the way here.
  final String? wrong;
}

final class _Pairing extends _At {
  const _Pairing(this.person, {this.agent});
  final String person;

  /// The person's agent whose program it is; null where it is chosen.
  final String? agent;
}

class PeopleView extends StatefulWidget {
  const PeopleView({super.key, required this.household, this.device});

  final Household household;

  /// The key this device is paired by, if that is known: it is told apart from
  /// the others, so that nobody unpairs it by mistake.
  final String? device;

  @override
  State<PeopleView> createState() => _PeopleViewState();
}

class _PeopleViewState extends State<PeopleView> {
  _At _at = const _All();

  Household get _household => widget.household;

  void _go(_At to) => setState(() => _at = to);

  void _say(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 5)),
  );

  @override
  Widget build(BuildContext context) {
    final words = HouseholdStrings.of(context);
    return Known(
      household: _household,
      title: words.people,
      child: (context, now) => switch (_at) {
        _All() => _all(context, words, now),
        _Adding() => AddPerson(
          household: _household,
          onBack: () => _go(const _All()),
          onDone: (person, wrong) => _go(_One(person, wrong: wrong)),
        ),
        _One(:final person, :final wrong) => switch (now.person(person)) {
          final one? => PersonView(
            key: ValueKey(person),
            household: _household,
            now: now,
            person: one,
            device: widget.device,
            wrongBefore: wrong,
            onBack: () => _go(const _All()),
            onPair: (agent) => _go(_Pairing(person, agent: agent)),
            onRemoved: () {
              _go(const _All());
              _say(words.removed(one.called));
            },
          ),
          null => _gone(words),
        },
        _Pairing(:final person, :final agent) => switch (now.person(person)) {
          final one? => PairView(
            household: _household,
            now: now,
            person: one,
            agent: agent,
            onBack: () => _go(_One(person)),
          ),
          null => _gone(words),
        },
      },
    );
  }

  Widget _gone(HouseholdStrings words) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Bar(
        back: () => _go(const _All()),
        backTo: words.back,
        title: Text(words.goneMeanwhile),
      ),
    ],
  );

  Widget _all(BuildContext context, HouseholdStrings words, Home now) =>
      ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Top(
            title: words.people,
            text: words.peopleWhy,
            household: _household,
          ),
          Outstanding(_household),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                icon: const Icon(Icons.person_add_alt),
                label: Text(words.addPerson),
                onPressed: () => _go(const _Adding()),
              ),
            ),
          ),
          for (final person in now.persons)
            ListTile(
              key: ValueKey(person.name),
              contentPadding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
              leading: Icon(iconOf(person)),
              title: Text(person.called),
              subtitleTextStyle: Theme.of(context).textTheme.bodyMedium,
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      // Two may be called the same.
                      if (person.display != null) person.name,
                      words.standing(person),
                    ].join(words.and),
                  ),
                  Text(
                    person.devices.isEmpty
                        ? words.noDevice
                        : words.devices('${person.devices.length}'),
                  ),
                ],
              ),
              trailing: Tooltip(
                message: words.open(person.called),
                child: const Icon(Icons.chevron_right),
              ),
              onTap: () => _go(_One(person.name)),
            ),
        ],
      );
}

IconData iconOf(Person person) => switch (Standing.of(person)) {
  Standing.minor => Icons.child_care,
  Standing.adult => Icons.person_outline,
  Standing.owner => Icons.key_outlined,
};

/// Someone new: under age unless the owner says otherwise.
class AddPerson extends StatefulWidget {
  const AddPerson({
    super.key,
    required this.household,
    required this.onBack,
    required this.onDone,
  });

  final Household household;
  final VoidCallback onBack;

  /// They are added, by this name; and what did not work after that.
  final void Function(String person, String? wrong) onDone;

  @override
  State<AddPerson> createState() => _AddPersonState();
}

class _AddPersonState extends State<AddPerson> with Doing {
  @override
  Household get household => widget.household;

  final _name = TextEditingController();
  final _called = TextEditingController();
  Standing _standing = Standing.minor;
  String? _nameWrong;
  String? _calledWrong;

  @override
  void dispose() {
    _name.dispose();
    _called.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (busy) return;
    final words = HouseholdStrings.of(context);
    final name = _name.text.trim();
    final called = _called.text.trim();
    setState(() {
      _nameWrong = !isName(name)
          ? words.nameWrong
          : household.now?.person(name) != null
          ? words.nameTaken
          : null;
      _calledWrong = called.isEmpty || isCalled(called)
          ? null
          : words.calledWrong;
    });
    if (_nameWrong != null || _calledWrong != null) return;
    final standing = _standing;
    final added = await doing(
      () => household.addPerson(
        name,
        minor: standing == Standing.minor,
        owner: standing == Standing.owner,
      ),
      made: (now) => switch (now.person(name)) {
        final person? => Standing.of(person) == standing,
        null => false,
      },
    );
    if (!added || !mounted) return;
    final shown =
        called.isEmpty ||
        called == name ||
        await doing(
          () => household.setDisplay(name, called),
          made: (now) => now.person(name)?.display == called,
        );
    if (mounted) widget.onDone(name, shown ? null : words.calledNot);
  }

  @override
  Widget build(BuildContext context) {
    final words = HouseholdStrings.of(context);
    const gap = SizedBox(height: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: busy ? () {} : widget.onBack,
          backTo: words.back,
          title: Semantics(
            header: true,
            child: Text(
              words.addPerson,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _name,
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: words.name,
                    helperText: words.nameWhy,
                    helperMaxLines: 4,
                    errorText: _nameWrong,
                    errorMaxLines: 3,
                  ),
                ),
                gap,
                TextField(
                  controller: _called,
                  enabled: !busy,
                  decoration: InputDecoration(
                    labelText: words.called,
                    helperText: words.calledWhy,
                    helperMaxLines: 3,
                    errorText: _calledWrong,
                    errorMaxLines: 3,
                  ),
                ),
                gap,
                DropdownButtonFormField<Standing>(
                  initialValue: _standing,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: words.which,
                    helperText: words.whichWhy[_standing],
                    helperMaxLines: 3,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: Standing.minor,
                      child: Text(words.minor),
                    ),
                    DropdownMenuItem(
                      value: Standing.adult,
                      child: Text(words.adult),
                    ),
                    DropdownMenuItem(
                      value: Standing.owner,
                      child: Text(words.owner),
                    ),
                  ],
                  onChanged: busy
                      ? null
                      : (standing) => setState(() => _standing = standing!),
                ),
                const SizedBox(height: 28),
                if (wrong case final wrong?) ...[
                  Wrong(wrong),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: busy ? null : _add,
                  child: Text(words.add),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
