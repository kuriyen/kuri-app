// A home's setup service made up for the tests, with the rules of the real one
// that the pages lean on.

import 'dart:async';

import 'package:kuri_shell/kuri_shell.dart';

class FakeHome implements Backend {
  FakeHome({this.persons = const [], this.services = const []}) {
    persons = [...persons];
    services = [...services];
  }

  List<Map<String, Object?>> persons;
  List<Map<String, Object?>> services;
  List<Map<String, Object?>> waiting = [];
  Map<String, Object?> pages = {
    'setup': ['https://setup.example'],
    'page': ['https://pub.example', 'https://pub.home'],
    'preview': <String>[],
  };
  String? trouble;
  int number = 9;
  int? done;

  /// What was asked, in order: the method, and its arguments.
  final asked = <(String, Map<String, Object?>)>[];
  List<(String, Map<String, Object?>)> get changes => [
    for (final a in asked)
      if (a.$1 != 'household') a,
  ];

  /// What a method is refused with, before it does anything.
  final refuses = <String, BackendError>{};

  /// What becomes of an answer on its way back: the change is made.
  final loses = <String, BackendError>{};

  /// What a method waits for before it is answered.
  final holds = <String, Future<void>>{};

  int _tickets = 0;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    if (contract != 'pub-setup/1') throw const BackendError('unavailable');
    final said = {...(args as Map? ?? const {}).cast<String, Object?>()};
    asked.add((method, said));
    checkValue(said);
    if (holds[method] case final wait?) await wait;
    if (refuses[method] case final why?) throw why;
    final answer = method == 'household' ? _household() : _change(method, said);
    checkValue(answer);
    if (loses[method] case final why?) throw why;
    return answer;
  }

  Map<String, Object?> _household() => {
    'number': number,
    'done': done ?? number,
    'persons': [
      for (final p in persons) {...p},
    ],
    'services': [
      for (final s in services) {...s},
    ],
    'pages': pages,
    'waiting': [...waiting],
    'trouble': ?trouble,
  };

  Map<String, Object?> person(String name) => persons.firstWhere(
    (p) => p['person'] == name,
    orElse: () => throw BackendError('not_found', message: 'no $name'),
  );

  Map<String, Object?> _service(String name) => services.firstWhere(
    (s) => s['service'] == name,
    orElse: () => throw BackendError('not_found', message: 'no $name'),
  );

  void _set(Map<String, Object?> of, String what, Object? to) {
    if (of[what] == to) throw const BackendError('no_change');
    of[what] = to;
  }

  Object? _change(String method, Map<String, Object?> args) {
    String arg(String name) => args[name]! as String;
    List<Object?> list(String person, String what) =>
        this.person(person)[what]! as List<Object?>;
    Map<String, Object?>? issued;
    switch (method) {
      case 'add_person':
        if (persons.any((p) => p['person'] == args['person'])) {
          throw const BackendError('name_used');
        }
        persons.add(
          someone(
            arg('person'),
            minor: args['minor']! as bool,
            owner: args['owner']! as bool,
          ),
        );
      case 'remove_person':
        final gone = person(arg('person'));
        if (gone['owner'] == true &&
            persons.where((p) => p['owner'] == true).length == 1) {
          throw const BackendError('last_owner');
        }
        persons.remove(gone);
      case 'set_minor':
        final one = person(arg('person'));
        if (args['minor'] == true && (one['agents']! as List).isNotEmpty) {
          throw const BackendError('minor_agent');
        }
        _set(one, 'minor', args['minor']);
      case 'set_owner':
        _set(person(arg('person')), 'owner', args['owner']);
      case 'set_display':
        final named = [
          for (final p in persons) ...[
            if (p['person'] == args['name']) p,
            for (final a in p['agents']! as List)
              if ((a as Map)['agent'] == args['name']) a,
          ],
        ].single;
        args['display'] == null
            ? named.remove('display')
            : named['display'] = args['display'];
      case 'add_agent':
        list(arg('person'), 'agents').add({'agent': args['agent']});
      case 'remove_agent':
        for (final p in persons) {
          (p['agents']! as List).removeWhere(
            (a) => (a as Map)['agent'] == args['agent'],
          );
        }
      case 'add_service':
        final service = _service(arg('service'));
        if (service['added'] == true) throw const BackendError('conflict');
        service.addAll({'added': true, 'runs': true});
      case 'remove_service':
        _service(arg('service')).addAll({'added': false, 'runs': false});
      case 'give':
        list(arg('person'), 'services').add(args['service']);
      case 'take_back':
        list(arg('person'), 'services').remove(args['service']);
      case 'unpair':
        for (final p in persons) {
          (p['devices']! as List).removeWhere(
            (d) => (d as Map)['device'] == args['device'],
          );
        }
      case 'withdraw':
        for (final p in persons) {
          (p['tickets']! as List).removeWhere(
            (t) => (t as Map)['ticket'] == args['ticket'],
          );
        }
      case 'pair':
        final name = 't${++_tickets}';
        final role = arg('role');
        final expires = DateTime(2030, 1, 1, 9, 30).millisecondsSinceEpoch;
        list(arg('person'), 'tickets').add({
          'ticket': name,
          'role': role,
          'agent': ?args['agent'],
          'expires': expires,
        });
        final at = args['origin'] ?? (pages[role] as List?)?.firstOrNull;
        issued = {
          'ticket': 'KURI-LINK:SECRET$_tickets',
          'link': ?(at == null ? null : '$at/#KURI-LINK:SECRET$_tickets'),
          'name': name,
          'expires': expires,
        };
      default:
        throw const BackendError('no_such_method');
    }
    number++;
    return {'number': number, 'done': (done ?? number) >= number, ...?issued};
  }

  /// The device a ticket was made for comes with it.
  void redeem(String person, String key) {
    final tickets = this.person(person)['tickets']! as List;
    final ticket = tickets.removeLast() as Map;
    (this.person(person)['devices']! as List).add({
      'device': key,
      'role': ticket['role'],
      'agent': ?ticket['agent'],
      'paired': true,
    });
    number++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, Object?> someone(
  String name, {
  String? display,
  bool minor = false,
  bool owner = false,
  List<Object?> agents = const [],
  List<Object?> services = const [],
  List<Object?> devices = const [],
}) => {
  'person': name,
  'display': ?display,
  'minor': minor,
  'owner': owner,
  'agents': [...agents],
  'services': [...services],
  'devices': [...devices],
  'tickets': <Object?>[],
};

Map<String, Object?> service(
  String name, {
  bool added = true,
  bool runs = true,
  bool given = true,
  String? why,
  (String, String)? needs,
}) => {
  'service': name,
  'added': added,
  'runs': added && runs,
  'given': given,
  'why': ?why,
  if (needs case (final what, final detail)?)
    'needs': {'what': what, 'detail': detail},
};

/// Ana, who is an owner and has an agent; Bo, an adult; and Cy, under age.
FakeHome family() => FakeHome(
  persons: [
    someone(
      'ana',
      display: 'Ana Sørensen',
      owner: true,
      agents: [
        {'agent': 'notes'},
      ],
      devices: [
        {'device': 'aa' * 32, 'role': 'setup', 'paired': true},
      ],
    ),
    someone(
      'bo',
      services: ['drive'],
      devices: [
        {'device': 'bb' * 32, 'role': 'page', 'paired': false},
      ],
    ),
    someone('cy', minor: true),
  ],
  services: [
    service('chat', added: false),
    service('drive'),
    service('library'),
    service('tinker', given: false),
  ],
);
