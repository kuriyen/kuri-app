// One person of the home: who they are, what they may use, their devices, and
// their agents.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Bar, askSure, small;

import 'doing.dart';
import 'household.dart';
import 'strings.dart';

class PersonView extends StatefulWidget {
  const PersonView({
    super.key,
    required this.household,
    required this.now,
    required this.person,
    required this.device,
    required this.wrongBefore,
    required this.onBack,
    required this.onPair,
    required this.onRemoved,
  });

  final Household household;
  final Home now;
  final Person person;

  /// The key of the device this is shown on, if that is known.
  final String? device;

  /// What did not work before this was shown.
  final String? wrongBefore;
  final VoidCallback onBack;

  /// To pair a device, or the program of this agent of theirs.
  final void Function(String? agent) onPair;
  final VoidCallback onRemoved;

  @override
  State<PersonView> createState() => _PersonViewState();
}

/// What was pressed last, for what is said of it to stand beside it.
enum _Part { called, standing, services, devices, agents, removal }

class _PersonViewState extends State<PersonView> with Doing {
  @override
  Household get household => widget.household;

  Person get _person => widget.person;

  late _Part? _part = widget.wrongBefore == null ? null : _Part.called;

  @override
  void initState() {
    super.initState();
    wrong = widget.wrongBefore;
  }

  Person? _in(Home now) => now.person(_person.name);

  Future<bool> _do(
    _Part part,
    Future<void> Function() what,
    bool Function(Home now) made,
  ) {
    if (busy) return Future.value(false);
    _part = part;
    return doing(what, made: made);
  }

  Future<bool> _sure(String title, String text, String yes) => askSure(
    context,
    title: title,
    text: text,
    no: HouseholdStrings.of(context).cancel,
    yes: yes,
  );

  Future<void> _minor(HouseholdStrings words, bool minor) async {
    final name = _person.name;
    final (title, text) = minor
        ? (words.minorSure(_person.called), words.minorWhy)
        : (words.grownSure(_person.called), words.grownWhy);
    if (!await _sure(title, text, words.yes) || !mounted) return;
    await _do(
      _Part.standing,
      () => household.setMinor(name, minor),
      (now) => _in(now)?.minor == minor,
    );
  }

  Future<void> _owner(HouseholdStrings words, bool owner) async {
    final name = _person.name;
    final (title, text) = owner
        ? (words.ownerSure(_person.called), words.ownerWhy)
        : (words.notOwnerSure(_person.called), words.notOwnerWhy);
    if (!await _sure(title, text, words.yes) || !mounted) return;
    await _do(
      _Part.standing,
      () => household.setOwner(name, owner),
      (now) => _in(now)?.owner == owner,
    );
  }

  Future<void> _use(HouseholdStrings words, String service, bool uses) async {
    final name = _person.name;
    if (!uses &&
        !await _sure(
          words.takeSure(words.service(service), _person.called),
          words.takeWhy,
          words.takeBack,
        )) {
      return;
    }
    if (!mounted) return;
    await _do(
      _Part.services,
      () => uses
          ? household.give(name, service)
          : household.takeBack(name, service),
      (now) => _in(now)?.services.contains(service) == uses,
    );
  }

  Future<void> _unpair(HouseholdStrings words, Device device) async {
    final mine = device.key == widget.device;
    if (!await _sure(
          words.unpairSure(words.device(device.role, device.agent)),
          mine ? words.unpairMeWhy : words.unpairWhy,
          words.unpair,
        ) ||
        !mounted) {
      return;
    }
    await _do(
      _Part.devices,
      () => household.unpair(device.key),
      (now) => !(_in(now)?.devices.any((d) => d.key == device.key) ?? false),
    );
  }

  Future<void> _withdraw(Ticket ticket) => _do(
    _Part.devices,
    () => household.withdraw(ticket.name),
    (now) => !(_in(now)?.tickets.any((t) => t.name == ticket.name) ?? false),
  );

  Future<void> _call(
    HouseholdStrings words,
    _Part part,
    String name,
    String? was,
  ) async {
    final said = await showDialog<(String, String?)>(
      context: context,
      builder: (_) => _Names(words: words, name: name, called: was),
    );
    if (said == null || !mounted) return;
    final display = said.$2;
    if (display == was) return;
    await _do(
      part,
      () => household.setDisplay(name, display),
      (now) =>
          (part == _Part.called
              ? _in(now)?.display
              : _agent(now, name)?.display) ==
          display,
    );
  }

  Agent? _agent(Home now, String name) =>
      _in(now)?.agents.where((a) => a.name == name).firstOrNull;

  Future<void> _addAgent(HouseholdStrings words) async {
    final said = await showDialog<(String, String?)>(
      context: context,
      builder: (_) => _Names(words: words, name: null, called: null),
    );
    if (said == null || !mounted) return;
    final (name, display) = said;
    final person = _person.name;
    final added = await _do(
      _Part.agents,
      () => household.addAgent(person, name),
      (now) => _agent(now, name) != null,
    );
    if (!added || display == null || !mounted) return;
    await _do(
      _Part.agents,
      () => household.setDisplay(name, display),
      (now) => _agent(now, name)?.display == display,
    );
  }

  Future<void> _removeAgent(HouseholdStrings words, Agent agent) async {
    if (!await _sure(
          words.removeAgentSure(agent.called),
          words.removeAgentWhy,
          words.remove,
        ) ||
        !mounted) {
      return;
    }
    await _do(
      _Part.agents,
      () => household.removeAgent(agent.name),
      (now) => _agent(now, agent.name) == null,
    );
  }

  Future<void> _remove(HouseholdStrings words) async {
    final name = _person.name;
    // The page of someone who is gone is another.
    final removed = widget.onRemoved;
    if (!await _sure(
          words.removeSure(_person.called),
          words.removeWhy,
          words.remove,
        ) ||
        !mounted) {
      return;
    }
    if (await _do(
      _Part.removal,
      () => household.removePerson(name),
      (now) => now.person(name) == null,
    )) {
      removed();
    }
  }

  Widget _head(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: Text(text, style: small(context)),
  );

  Widget _button(IconData icon, String label, VoidCallback press) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        icon: Icon(icon),
        label: Text(label),
        onPressed: busy ? null : press,
      ),
    ),
  );

  List<Widget> _wrongAt(_Part part) => [
    if (_part == part)
      if (wrong case final wrong?)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Wrong(wrong),
        ),
  ];

  @override
  Widget build(BuildContext context) {
    final words = HouseholdStrings.of(context);
    final person = _person;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: widget.onBack,
          backTo: words.back,
          title: Semantics(
            header: true,
            child: Text(
              person.called,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          actions: [
            IconButton(
              tooltip: words.rename,
              icon: const Icon(Icons.edit_outlined),
              onPressed: busy
                  ? null
                  : () =>
                        _call(words, _Part.called, person.name, person.display),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 12, bottom: 32),
            children: [
              Outstanding(household),
              if (person.display != null) _note(person.name),
              ..._wrongAt(_Part.called),
              ..._standing(words),
              ..._wrongAt(_Part.standing),
              _head(words.mayUse),
              ..._services(words),
              ..._wrongAt(_Part.services),
              _head(words.devicesOf),
              ..._devices(words),
              ..._wrongAt(_Part.devices),
              _button(Icons.add_link, words.pair, () => widget.onPair(null)),
              if (!person.minor) ...[
                _head(words.agents),
                _note(words.agentsWhy),
                for (final agent in person.agents) _agentTile(words, agent),
                ..._wrongAt(_Part.agents),
                _button(Icons.add, words.addAgent, () => _addAgent(words)),
              ],
              const SizedBox(height: 24),
              ..._wrongAt(_Part.removal),
              _button(
                Icons.person_remove_outlined,
                words.removePerson,
                () => _remove(words),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _standing(HouseholdStrings words) {
    final person = _person;
    return [
      SwitchListTile(
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
        title: Text(words.isMinor),
        subtitle: Text(
          person.owner
              ? words.ownerIsAdult
              : !person.minor && person.agents.isNotEmpty
              ? words.agentsFirst
              : words.isMinorWhy,
        ),
        value: person.minor,
        onChanged:
            busy || person.owner || (!person.minor && person.agents.isNotEmpty)
            ? null
            : (minor) => _minor(words, minor),
      ),
      SwitchListTile(
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
        title: Text(words.isOwner),
        subtitle: Text(person.minor ? words.adultFirst : words.isOwnerWhy),
        value: person.owner,
        onChanged: busy || (person.minor && !person.owner)
            ? null
            : (owner) => _owner(words, owner),
      ),
    ];
  }

  List<Widget> _services(HouseholdStrings words) {
    final person = _person;
    if (person.owner) {
      return [
        _note(words.usesAll),
        if (person.services.isNotEmpty)
          _note(
            words.keeps(person.services.map(words.service).join(words.and)),
          ),
      ];
    }
    final names = {
      for (final service in widget.now.services)
        if (service.added && service.given) service.name,
      // What they were given and the home no longer runs can be taken back.
      ...person.services,
    };
    return [
      if (names.isEmpty) _note(words.nothingToGive),
      for (final name in names)
        SwitchListTile(
          key: ValueKey('uses $name'),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
          title: Text(words.service(name)),
          subtitle: switch (widget.now.service(name)) {
            Service(added: true) => switch (words.serviceWhy[name]) {
              final what? => Text(what),
              null => null,
            },
            _ => Text(words.notRunByHome),
          },
          value: person.services.contains(name),
          onChanged: busy ? null : (uses) => _use(words, name, uses),
        ),
    ];
  }

  List<Widget> _devices(HouseholdStrings words) {
    final person = _person;
    return [
      if (person.devices.isEmpty && person.tickets.isEmpty)
        _note(words.devicesWhy),
      for (final device in person.devices)
        ListTile(
          key: ValueKey(device.key),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
          leading: Icon(iconOfRole(device.role)),
          title: Text(words.device(device.role, device.agent)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (device.key == widget.device) Text(words.thisBrowser),
              Text(shortKey(device.key), style: small(context)),
              if (!device.paired) Wrong(words.notPaired),
            ],
          ),
          trailing: IconButton(
            tooltip: words.unpairThis(words.device(device.role, device.agent)),
            icon: const Icon(Icons.link_off),
            onPressed: busy ? null : () => _unpair(words, device),
          ),
        ),
      if (person.tickets.isNotEmpty) ...[
        const SizedBox(height: 8),
        _note(words.tickets),
      ],
      for (final ticket in person.tickets)
        ListTile(
          key: ValueKey(ticket.name),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
          leading: const Icon(Icons.schedule),
          title: Text(words.device(ticket.role, ticket.agent)),
          subtitle: Text(words.until(clock(context, ticket.expires))),
          trailing: IconButton(
            tooltip: words.withdrawThis(
              words.device(ticket.role, ticket.agent),
            ),
            icon: const Icon(Icons.undo),
            onPressed: busy ? null : () => _withdraw(ticket),
          ),
        ),
    ];
  }

  Widget _agentTile(HouseholdStrings words, Agent agent) => ListTile(
    key: ValueKey('agent ${agent.name}'),
    contentPadding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
    leading: const Icon(Icons.smart_toy_outlined),
    title: Text(agent.called),
    subtitle: agent.display == null ? null : Text(agent.name),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: words.pairThis(agent.called),
          icon: const Icon(Icons.add_link),
          onPressed: busy ? null : () => widget.onPair(agent.name),
        ),
        IconButton(
          tooltip: words.renameThis(agent.called),
          icon: const Icon(Icons.edit_outlined),
          onPressed: busy
              ? null
              : () => _call(words, _Part.agents, agent.name, agent.display),
        ),
        IconButton(
          tooltip: words.removeThis(agent.called),
          icon: const Icon(Icons.delete_outline),
          onPressed: busy ? null : () => _removeAgent(words, agent),
        ),
      ],
    ),
  );
}

IconData iconOfRole(Role role) => switch (role) {
  Role.app => Icons.smartphone,
  Role.setup => Icons.tune,
  Role.page => Icons.web,
  Role.preview => Icons.preview_outlined,
  Role.agent => Icons.smart_toy_outlined,
  Role.other => Icons.devices_other,
};

/// Enough of a device's key to tell it from the others.
String shortKey(String key) => key.length <= 10 ? key : key.substring(0, 10);

String clock(BuildContext context, DateTime at) =>
    TimeOfDay.fromDateTime(at).format(context);

/// Asks for a new agent's name, or what [name] is called.
class _Names extends StatefulWidget {
  const _Names({required this.words, required this.name, required this.called});

  final HouseholdStrings words;
  final String? name;
  final String? called;

  @override
  State<_Names> createState() => _NamesState();
}

class _NamesState extends State<_Names> {
  late final _name = TextEditingController(text: widget.name);
  late final _called = TextEditingController(text: widget.called);
  String? _nameWrong;
  String? _calledWrong;

  @override
  void dispose() {
    _name.dispose();
    _called.dispose();
    super.dispose();
  }

  void _save() {
    final words = widget.words;
    final name = _name.text.trim();
    final called = _called.text.trim();
    setState(() {
      _nameWrong = isName(name) ? null : words.nameWrong;
      _calledWrong = called.isEmpty || isCalled(called)
          ? null
          : words.calledWrong;
    });
    if (_nameWrong != null || _calledWrong != null) return;
    Navigator.pop(context, (
      name,
      called.isEmpty || called == name ? null : called,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.words;
    final adding = widget.name == null;
    return AlertDialog(
      title: Text(adding ? words.addAgent : words.called),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (adding) ...[
            TextField(
              controller: _name,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: words.agentName,
                helperText: words.agentNameWhy,
                helperMaxLines: 4,
                errorText: _nameWrong,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _called,
            autofocus: !adding,
            decoration: InputDecoration(
              labelText: adding ? words.agentCalled : words.called,
              helperText: words.calledWhy,
              helperMaxLines: 3,
              errorText: _calledWrong,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(words.cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(adding ? words.add : words.save),
        ),
      ],
    );
  }
}
