// A device paired for someone: what it is, then its ticket, then whether it
// came. The ticket is shown here and nowhere else, and is gone with the page.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:kuri_look/parts.dart' show Bar, small;

import 'code.dart';
import 'doing.dart';
import 'household.dart';
import 'person_view.dart' show clock, iconOfRole;
import 'strings.dart';

class PairView extends StatefulWidget {
  const PairView({
    super.key,
    required this.household,
    required this.now,
    required this.person,
    required this.agent,
    required this.onBack,
  });

  final Household household;
  final Home now;
  final Person person;

  /// The person's agent whose program it is; null where it is chosen here.
  final String? agent;
  final VoidCallback onBack;

  @override
  State<PairView> createState() => _PairViewState();
}

class _PairViewState extends State<PairView> with Doing {
  @override
  Household get household => widget.household;

  late Role _role = widget.agent == null ? Role.app : Role.agent;
  late final _program = TextEditingController(text: widget.agent);
  String? _origin;
  String? _programWrong;

  Issued? _issued;

  /// Whether the ticket was seen among those that are out: only after that its
  /// going says something.
  bool _out = false;

  /// The person's devices that were paired when it was made. One more is the
  /// one that came, be it new or paired again.
  Set<String> _before = const {};

  @override
  void dispose() {
    household.closely = false;
    _program.dispose();
    super.dispose();
  }

  /// What can be paired for this person. The page a change is looked at on is
  /// not: it is paired by looking.
  List<Role> get _roles => [
    Role.app,
    Role.page,
    if (widget.person.owner) Role.setup,
    if (!widget.person.minor) Role.agent,
  ];

  List<String>? get _addresses => widget.now.pages[_role];

  Future<void> _make() async {
    if (busy) return;
    final words = HouseholdStrings.of(context);
    final program = _program.text.trim();
    setState(
      () => _programWrong = _role == Role.agent && !isName(program)
          ? words.nameWrong
          : null,
    );
    if (_programWrong != null) return;
    final before = {
      for (final d in widget.person.devices)
        if (d.paired) d.key,
    };
    Issued? issued;
    final made = await doing(
      () async => issued = await household.pair(
        widget.person.name,
        _role,
        agent: _role == Role.agent ? program : null,
        origin: _addresses?.contains(_origin) ?? false ? _origin : null,
      ),
      // Whatever was made, its ticket is not here.
      made: (_) => false,
      unsure: words.unsureTicket,
    );
    if (!made || !mounted) return;
    setState(() {
      _issued = issued;
      _before = before;
      _out = false;
    });
    household.closely = true;
  }

  Future<void> _withdraw(Issued issued) async {
    final done = await doing(
      () => household.withdraw(issued.name),
      made: (now) => !_isOut(now, issued),
    );
    if (done && mounted) widget.onBack();
  }

  bool _isOut(Home now, Issued issued) =>
      now
          .person(widget.person.name)
          ?.tickets
          .any((t) => t.name == issued.name) ??
      false;

  Future<void> _copy(String text) async {
    final words = HouseholdStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    String said;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      said = words.copied;
    } catch (_) {
      said = words.notCopied;
    }
    messenger?.showSnackBar(SnackBar(content: Text(said)));
  }

  @override
  Widget build(BuildContext context) {
    final words = HouseholdStrings.of(context);
    final issued = _issued;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: widget.onBack,
          backTo: words.back,
          title: Semantics(
            header: true,
            child: Text(
              words.pairFor(widget.person.called),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: issued == null ? _choice(words) : _shown(words, issued),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _choice(HouseholdStrings words) {
    final addresses = _addresses;
    final none = addresses != null && addresses.isEmpty;
    return [
      if (widget.agent == null) ...[
        Text(words.pairAs, style: small(context)),
        RadioGroup<Role>(
          groupValue: _role,
          onChanged: (role) {
            if (!busy) setState(() => _role = role!);
          },
          child: Column(
            children: [
              for (final role in _roles)
                RadioListTile(
                  value: role,
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(iconOfRole(role)),
                  title: Text(words.roles[role]!),
                  subtitle: Text(words.pairWhy[role]!),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_role == Role.agent) ...[
          TextField(
            controller: _program,
            enabled: !busy,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: words.program,
              helperText: words.programWhy,
              helperMaxLines: 3,
              errorText: _programWrong,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 20),
        ],
      ] else ...[
        Text(words.device(Role.agent, widget.agent)),
        const SizedBox(height: 16),
      ],
      if (none) ...[Wrong(words.noAddress), const SizedBox(height: 12)],
      if (addresses != null && addresses.length > 1) ...[
        DropdownButtonFormField<String>(
          key: ValueKey(_role),
          initialValue: addresses.contains(_origin) ? _origin : addresses.first,
          isExpanded: true,
          decoration: InputDecoration(labelText: words.address),
          items: [
            for (final at in addresses)
              DropdownMenuItem(value: at, child: Text(at)),
          ],
          onChanged: busy ? null : (at) => setState(() => _origin = at),
        ),
        const SizedBox(height: 20),
      ],
      if (wrong case final wrong?) ...[
        Wrong(wrong),
        const SizedBox(height: 12),
      ],
      FilledButton(
        onPressed: busy || none ? null : _make,
        child: Text(words.makeTicket),
      ),
    ];
  }

  List<Widget> _shown(HouseholdStrings words, Issued issued) {
    final out = _isOut(widget.now, issued);
    _out |= out;
    final came = widget.person.devices.any(
      (d) =>
          d.paired &&
          !_before.contains(d.key) &&
          d.role == _role &&
          (_role != Role.agent || d.agent == _program.text.trim()),
    );
    if (came || (_out && !out)) {
      // Nothing is waited for any more.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _issued == issued) household.closely = false;
      });
      return [
        Semantics(
          liveRegion: true,
          child: Text(came ? words.paired : words.ticketGone),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: widget.onBack, child: Text(words.done)),
            TextButton(
              onPressed: () => setState(() {
                _issued = null;
                wrong = null;
              }),
              child: Text(words.another),
            ),
          ],
        ),
      ];
    }
    final link = issued.link;
    return [
      Text(
        link != null
            ? words.openLink
            : _role == Role.agent
            ? words.giveTicket
            : words.scan,
      ),
      const SizedBox(height: 16),
      if (_role != Role.agent) ...[
        Code(link ?? issued.ticket, label: words.codeFor),
        const SizedBox(height: 16),
      ],
      FilledButton.icon(
        icon: const Icon(Icons.copy),
        label: Text(link != null ? words.copyLink : words.copyTicket),
        onPressed: () => _copy(link ?? issued.ticket),
      ),
      const SizedBox(height: 16),
      Text(words.until(clock(context, issued.expires))),
      Text(words.forOne, style: small(context)),
      const SizedBox(height: 16),
      Text(words.waitsForDevice),
      const SizedBox(height: 16),
      if (wrong case final wrong?) ...[
        Wrong(wrong),
        const SizedBox(height: 12),
      ],
      TextButton(
        onPressed: busy ? null : () => _withdraw(issued),
        child: Text(words.withdraw),
      ),
    ];
  }
}
