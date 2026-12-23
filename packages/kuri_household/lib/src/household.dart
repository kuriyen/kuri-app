// The owners' part of `pub-setup/1`: who lives in the home, their devices, what
// each may use, and which services the home runs.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

const setupContract = 'pub-setup/1';

/// What a device is paired as. It never changes.
enum Role {
  /// The native app on a person's phone or computer.
  app,

  /// The setup page.
  setup,

  /// The everyday page.
  page,

  /// The page a change is looked at on.
  preview,

  /// A program that acts for a person.
  agent,

  /// One that a newer setup has. It is shown and never asked for.
  other;

  static Role _read(Object? said) =>
      values.asNameMap()[said! as String] ?? other;
}

/// Someone who lives in the home.
final class Person {
  const Person({
    required this.name,
    required this.display,
    required this.minor,
    required this.owner,
    this.agents = const [],
    this.services = const [],
    this.devices = const [],
    this.tickets = const [],
  });

  /// What everything goes by. It never changes, and is never given again.
  final String name;

  /// What people call them, if it is not their name. Two may be called the
  /// same.
  final String? display;
  final bool minor;
  final bool owner;
  final List<Agent> agents;

  /// The services given to them by name. An owner has every one, and keeps
  /// these when they stop being one.
  final List<String> services;
  final List<Device> devices;

  /// Those not redeemed yet.
  final List<Ticket> tickets;

  String get called => display ?? name;
}

/// A program that talks in the home's chat as itself: one adult's.
final class Agent {
  const Agent(this.name, this.display);
  final String name;
  final String? display;

  String get called => display ?? name;
}

final class Device {
  const Device({
    required this.key,
    required this.role,
    required this.agent,
    required this.paired,
  });

  final String key;
  final Role role;

  /// The program's name, for one.
  final String? agent;

  /// Whether the home's gateway holds it as what it is here. One it does not
  /// may use nothing.
  final bool paired;
}

/// A ticket that is out, by its name, which pairs nothing.
final class Ticket {
  const Ticket({
    required this.name,
    required this.role,
    required this.agent,
    required this.expires,
  });

  final String name;
  final Role role;
  final String? agent;
  final DateTime expires;
}

/// What a service that was added needs before it is of use.
enum Lacks {
  /// A library, or one that somebody reads.
  library,

  /// The server it is in front of, which may be starting.
  server,

  /// That server's admin, who is someone else.
  admin,

  /// What a newer home knows of.
  other;

  static Lacks _read(Object? said) =>
      values.asNameMap()[said! as String] ?? other;
}

/// What the home runs, or could.
final class Service {
  const Service({
    required this.name,
    required this.added,
    required this.runs,
    required this.given,
    required this.why,
    this.needs,
  });

  final String name;
  final bool added;

  /// As far as setup knows.
  final bool runs;

  /// Whether it can be given to someone, and is not for owners alone.
  final bool given;

  /// Why one that was added does not run, in its own words.
  final String? why;

  /// What an owner has to see to, and more of it in its own words.
  final (Lacks what, String detail)? needs;
}

/// What a service has yet to do for a change to be done.
enum Owed {
  forget,
  start,
  stop,

  /// What a newer setup knows of.
  other;

  static Owed _read(Object? said) =>
      values.asNameMap()[said! as String] ?? other;
}

final class Waiting {
  const Waiting({
    required this.service,
    required this.to,
    required this.person,
    required this.why,
  });

  final String service;
  final Owed to;

  /// Whom it has yet to forget.
  final String? person;
  final String? why;
}

/// The household at one moment.
final class Home {
  const Home({
    required this.number,
    required this.done,
    required this.persons,
    required this.services,
    required this.pages,
    required this.waiting,
    required this.trouble,
  });

  /// The last change, and the last that is done with all before it.
  final int number;
  final int done;
  final List<Person> persons;
  final List<Service> services;

  /// The addresses of each page, by the role a device is paired as there.
  final Map<Role, List<String>> pages;
  final List<Waiting> waiting;

  /// What keeps setup from going on, in its own words.
  final String? trouble;

  Person? person(String name) =>
      persons.where((p) => p.name == name).firstOrNull;

  Service? service(String name) =>
      services.where((s) => s.name == name).firstOrNull;

  bool get settled => done >= number && waiting.isEmpty && trouble == null;
}

/// A ticket, once: whoever has it can use it, so it is shown and kept nowhere.
final class Issued {
  const Issued({
    required this.name,
    required this.ticket,
    required this.link,
    required this.expires,
  });

  final String name;
  final String ticket;

  /// What opens it in a browser, for a page.
  final String? link;
  final DateTime expires;
}

/// Whether nobody can say if what was asked for was done: no answer came, or
/// none that can be read, or setup itself does not know yet.
bool isLost(BackendError e) =>
    (e.offline && e.code != 'unavailable') ||
    const {'unanswered', 'unknown', 'bad_answer', 'broken'}.contains(e.code);

/// The household as it was last read, and the changes made in it. After each
/// it is read again: setup says there whether it is done, and what it waits
/// for. While something is outstanding it goes on being read.
class Household extends ChangeNotifier {
  Household(
    this._backend, {
    this.quick = const Duration(seconds: 2),
    this.slow = const Duration(seconds: 15),
  });

  final Backend _backend;

  /// How long between two readings while something is outstanding: for the
  /// first [_quickly] after a change, or after it is first looked at, or while a
  /// ticket is shown, and then.
  final Duration quick;
  final Duration slow;
  static const _quickly = 30;

  /// Null until it is known.
  Home? now;

  /// Why it could not be read the last time.
  BackendError? trouble;

  bool get reading => _reading != null;
  Future<void>? _reading;
  bool _gone = false;

  /// Reads it, once for all who ask while the answer is on its way.
  Future<void> read() => _reading ??= _read().whenComplete(() {
    _reading = null;
    _plan();
    _tell();
  });

  Future<void> _read() async {
    try {
      now = await _ask('household', (a) => _home(a! as Map));
      trouble = null;
    } on BackendError catch (e) {
      trouble = e;
    }
  }

  /// Reads it as it is from now on: an answer already on its way may be from
  /// before.
  Future<void> _readAfter() async {
    await _reading;
    await read();
  }

  // --- going on ---

  Timer? _next;
  int _quickLeft = 0;

  /// Whether a page of it is looked at. Only then it goes on being read.
  bool get shown => _shown;
  bool _shown = false;
  set shown(bool shown) {
    if (shown == _shown) return;
    _shown = shown;
    if (shown) {
      _quickLeft = _quickly;
      unawaited(read());
    } else {
      _next?.cancel();
    }
  }

  /// Whether a ticket is shown, and someone waits for its device.
  bool get closely => _closely;
  bool _closely = false;
  set closely(bool closely) {
    _closely = closely;
    _plan();
  }

  void _plan() {
    _next?.cancel();
    if (_gone || !_shown || !_outstanding) return;
    final soon = _closely || _quickLeft > 0;
    _next = Timer(soon ? quick : slow, () {
      if (_quickLeft > 0) _quickLeft--;
      unawaited(read());
    });
  }

  bool get _outstanding {
    final now = this.now;
    // Not let in yet, or setup is about to start: it is asked again by itself.
    if (now == null) return trouble != null && trouble!.code != 'not_owner';
    return _closely ||
        _quickLeft > 0 && trouble != null ||
        !now.settled ||
        now.persons.any((p) => p.tickets.isNotEmpty) ||
        // Seen to on another page, or by the service itself.
        now.services.any((s) => s.added && s.needs != null);
  }

  void _tell() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _next?.cancel();
    super.dispose();
  }

  // --- the changes ---

  /// Adds someone: under age and no owner, unless it is said.
  Future<void> addPerson(
    String name, {
    required bool minor,
    required bool owner,
  }) => _change('add_person', {'person': name, 'minor': minor, 'owner': owner});

  Future<void> removePerson(String name) =>
      _change('remove_person', {'person': name});

  Future<void> setMinor(String name, bool minor) =>
      _change('set_minor', {'person': name, 'minor': minor});

  Future<void> setOwner(String name, bool owner) =>
      _change('set_owner', {'person': name, 'owner': owner});

  /// What a person or an agent is called: with null, their name.
  Future<void> setDisplay(String name, String? display) =>
      _change('set_display', {'name': name, 'display': ?display});

  Future<void> addAgent(String person, String agent) =>
      _change('add_agent', {'person': person, 'agent': agent});

  Future<void> removeAgent(String agent) =>
      _change('remove_agent', {'agent': agent});

  /// It is started before this answers, which may take most of a minute.
  Future<void> addService(String service) =>
      _change('add_service', {'service': service});

  Future<void> removeService(String service) =>
      _change('remove_service', {'service': service});

  Future<void> give(String person, String service) =>
      _change('give', {'person': person, 'service': service});

  Future<void> takeBack(String person, String service) =>
      _change('take_back', {'person': person, 'service': service});

  Future<void> withdraw(String ticket) =>
      _change('withdraw', {'ticket': ticket});

  Future<void> unpair(String device) => _change('unpair', {'device': device});

  /// A ticket for one device of a person's: for a page, at [origin], one of its
  /// addresses, or the first of them.
  Future<Issued> pair(
    String person,
    Role role, {
    String? agent,
    String? origin,
  }) => _done(
    'pair',
    {'person': person, 'role': role.name, 'agent': ?agent, 'origin': ?origin},
    (a) {
      final made = a! as Map;
      return Issued(
        name: made['name'] as String,
        ticket: made['ticket'] as String,
        link: made['link'] as String?,
        expires: _at(made['expires']),
      );
    },
  );

  Future<void> _change(String method, Map<String, Object?> args) =>
      _done(method, args, (a) {
        // Read, so that an answer that is none is not taken for one.
        final made = a! as Map;
        made['number'] as int;
        made['done'] as bool;
      });

  /// Nothing is asked for a second time: a change that got no answer may have
  /// been made, and how it is now says so.
  Future<T> _done<T>(
    String method,
    Map<String, Object?> args,
    T Function(Object? answer) read,
  ) async {
    try {
      return await _ask(method, read, args);
    } finally {
      _quickLeft = _quickly;
      await _readAfter();
    }
  }

  /// Whatever goes wrong is a [BackendError]: a page that waits for the answer
  /// waits for nothing else.
  Future<T> _ask<T>(
    String method,
    T Function(Object? answer) read, [
    Map<String, Object?> args = const {},
  ]) async {
    final Object? answer;
    try {
      answer = await _backend.call(setupContract, method, args);
    } on BackendError {
      rethrow;
    } catch (e, at) {
      Error.throwWithStackTrace(
        BackendError('broken', message: '$method: $e'),
        at,
      );
    }
    try {
      return read(answer);
    } on TypeError {
      // Not what it was: an answer may hold a ticket.
      throw BackendError('bad_answer', message: 'to $method');
    }
  }
}

DateTime _at(Object? said) => DateTime.fromMillisecondsSinceEpoch(said! as int);

List<T> _each<T>(Object? said, T Function(Map m) read) => [
  for (final one in said! as List) read(one as Map),
];

Home _home(Map h) => Home(
  number: h['number'] as int,
  done: h['done'] as int,
  persons: _each(h['persons'], _person),
  services: _each(
    h['services'],
    (s) => Service(
      name: s['service'] as String,
      added: s['added'] as bool,
      runs: s['runs'] as bool,
      given: s['given'] as bool,
      why: s['why'] as String?,
      needs: switch (s['needs']) {
        final Map needs => (
          Lacks._read(needs['what']),
          needs['detail'] as String,
        ),
        null => null,
        _ => throw TypeError(),
      },
    ),
  ),
  pages: switch (h['pages']) {
    final Map pages => {
      for (final role in const [Role.setup, Role.page, Role.preview])
        role: [for (final at in pages[role.name] as List) at as String],
    },
    _ => throw TypeError(),
  },
  waiting: _each(
    h['waiting'],
    (w) => Waiting(
      service: w['service'] as String,
      to: Owed._read(w['to']),
      person: w['person'] as String?,
      why: w['why'] as String?,
    ),
  ),
  trouble: h['trouble'] as String?,
);

Person _person(Map p) => Person(
  name: p['person'] as String,
  display: p['display'] as String?,
  minor: p['minor'] as bool,
  owner: p['owner'] as bool,
  agents: _each(
    p['agents'],
    (a) => Agent(a['agent'] as String, a['display'] as String?),
  ),
  services: [for (final s in p['services'] as List) s as String],
  devices: _each(
    p['devices'],
    (d) => Device(
      key: d['device'] as String,
      role: Role._read(d['role']),
      agent: d['agent'] as String?,
      paired: d['paired'] as bool,
    ),
  ),
  tickets: _each(
    p['tickets'],
    (t) => Ticket(
      name: t['ticket'] as String,
      role: Role._read(t['role']),
      agent: t['agent'] as String?,
      expires: _at(t['expires']),
    ),
  ),
);
