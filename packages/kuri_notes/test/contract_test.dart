// The contract: every sample of the service's own is read, and everything is
// asked as it is written there.

import 'dart:io';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_notes/src/api.dart';
import 'package:kuri_notes/src/strings.dart';
import 'package:kuri_shell/kuri_shell.dart';

const recipe = 'a5c3d6b9de69216e7c895bf2bc000f22';
const groceries = 'd3f091f475b92d7332902956abe631b3';

/// The samples that were looked at.
final read = <String>{};

Object? golden(String name) {
  read.add(name);
  final bytes = File('test/golden/$name.cbor').readAsBytesSync();
  return cbor.decode(bytes).toObject();
}

/// Answers with a sample, and keeps what it was asked.
class Golden implements Backend {
  Golden(this.reply);
  final String reply;
  late String method;
  late Map<Object?, Object?> args;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    expect(contract, 'note/1');
    this.method = method;
    this.args = args! as Map;
    return golden(reply);
  }

  @override
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) {
    expect((contract, method, args), ('note/1', 'note.follow', null));
    final said = {...golden(reply)! as Map<Object?, Object?>};
    final kind = said.remove('event')! as String;
    return Stream.value(
      Event(resume: '${said.remove('cursor')}', kind: kind, data: said),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What [ask] reads from the sample of its reply, once it is seen to have
/// asked as the sample of its arguments does. A [Change] names itself: only
/// that it has an id is looked at.
Future<T> asks<T>(
  String sample,
  Future<T> Function(NoteClient notes) ask, {
  bool named = false,
}) async {
  final [method, ...rest] = sample.split('/');
  final tail = rest.isEmpty ? '' : '.${rest.single}';
  final home = Golden('$method.reply$tail');
  final said = await ask(NoteClient(home));
  final args = golden('$method.args$tail')! as Map<Object?, Object?>;
  expect(home.method, 'note.$method');
  // Null is as good as left out.
  Map<Object?, Object?> given(Map<Object?, Object?> args) => {
    for (final MapEntry(:key, :value) in args.entries)
      key: ?(named && key == 'id' ? 'its own' : value),
  };
  expect(given(home.args), given(args));
  return said;
}

/// The same of a change to [note].
Future<NoteView?> changes(String sample, String note, Change change) {
  expect(change.id, matches(RegExp(r'^[0-9a-f]{32}$')));
  return asks(sample, (notes) => notes.change(note, change), named: true);
}

List<String> texts(NoteView? note) => [
  for (final item in (note!.body as ListBody).items) item.text,
];

void main() {
  test('who is here, and whom they may share with', () async {
    final (:me, :others) = await asks('people', (n) => n.people());
    expect((me.id, me.name), ('ana', '安娜'));
    expect([for (final dot in others) dot.name], ['bo', 'cy', '小幫手']);
    expect(others.last.kind, DotKind.agent);
    expect(others.last.agentOf, 'ana');
  });

  test('notes are listed in short, page by page', () async {
    final (:notes, :next) = await asks('list', (n) => n.list());
    final [list, text] = notes;
    expect(next, isNull);
    expect((list.id, list.title), (groceries, '週末買菜'));
    final start = list.start as ListStart;
    expect((start.items, start.done), (6, 1));
    expect(start.first, ['酸奶', '雞蛋', '米', '油', '鹽']);
    expect(list.about.shared, ['bo', 'helper']);
    expect((list.about.owner, list.about.by), ('ana', 'ana'));
    expect(list.about.at.millisecondsSinceEpoch, 1767225612000);
    expect((text.start as TextStart).text, '五花肉兩斤\n冰糖少許\n慢火一小時');
    final page = await asks(
      'list/after',
      (n) => n.list(after: '1767226000000/$groceries'),
    );
    expect(page.notes.single.about.shared, isEmpty);
  });

  test('all of a note', () async {
    final text = await asks('get', (n) => n.get(recipe));
    final body = text.body as TextBody;
    expect((body.text, body.version), ('五花肉兩斤\n冰糖少許\n慢火一小時', 'w1'));
    expect(text.about.left, isFalse);
    final list = await asks('get/list', (n) => n.get(groceries));
    final [milk, yoghurt, ...] = (list.body as ListBody).items;
    expect((milk.id, milk.text, milk.version), ('i1', '牛奶兩盒', 'r1'));
    expect(milk.done!.by, 'bo');
    expect(yoghurt.done, isNull);
  });

  test('one is made', () async {
    final text = await asks(
      'make',
      (n) => n.make('紅燒肉', id: 'n1', text: '五花肉一斤\n冰糖少許'),
    );
    expect(text!.id, recipe);
    final list = await asks(
      'make/list',
      (n) => n.make(
        '買菜',
        id: 'n2',
        items: [(id: 'i1', text: '牛奶'), (id: 'i2', text: '雞蛋')],
      ),
    );
    expect(texts(list), ['牛奶', '雞蛋']);
  });

  test('its words are changed', () async {
    final titled = await changes('title', groceries, Change.title('週末買菜'));
    expect(titled!.title, '週末買菜');
    final wrote = await changes(
      'write',
      recipe,
      Change.write('五花肉兩斤\n冰糖少許\n慢火一小時', seen: 'n1'),
    );
    expect((wrote!.body as TextBody).version, 'w1');
  });

  test('items are put on, changed, ticked, moved and taken off', () async {
    await changes(
      'add',
      groceries,
      Change.add([(id: 'i3', text: '米'), (id: 'i4', text: '油')], To.last),
    );
    final first = await changes(
      'add/first',
      groceries,
      Change.add([(id: 'i5', text: '鹽')], To.first),
    );
    expect(texts(first).first, '鹽');
    await changes(
      'add/after',
      groceries,
      Change.add([(id: 'i6', text: '酸奶')], const To.after('i1')),
    );
    await changes('reword', groceries, Change.reword('i1', '牛奶兩盒', seen: 'n2'));
    await changes('tick', groceries, Change.tick({'i1', 'i2'}, true));
    await changes('tick/off', groceries, Change.tick({'i2'}, false));
    final moved = await changes('move', groceries, Change.move('i5', To.last));
    expect(texts(moved).last, '鹽');
    await changes('remove', groceries, Change.remove({'i1'}));
  });

  test('it is shared, left and deleted', () async {
    final shared = await changes('share', groceries, Change.share('bo'));
    expect(shared!.about.shared, ['bo']);
    await changes('share/agent', groceries, Change.share('helper'));
    await changes('unshare', groceries, Change.unshare('helper'));
    expect(
      await changes('unshare/leave', groceries, Change.unshare('bo')),
      isNull,
    );
    expect(await changes('delete', recipe, Change.delete()), isNull);
  });

  test('what changes is told, and what is not known passed over', () async {
    final news = await NoteClient(
      Golden('follow.event.changed'),
    ).follow().single;
    expect((news as Changed).notes, {groceries});
    expect(news.list, isTrue);
    expect(
      await NoteClient(Golden('later.follow.event')).follow().toList(),
      isEmpty,
    );
  });

  test('what a person can be refused has its words', () {
    // `not_found: what is said to people`.
    String code(Object? fault) => (fault! as String).split(':').first;
    for (final words in [NoteStrings.en, NoteStrings.zh]) {
      String why(Object? fault) => words.why(BackendError(code(fault)));
      final none = why(golden('later.fault'));
      // These are the page's own doing, or the home's, and not the person's.
      expect(
        {
          for (final fault in golden('faults')! as List<Object?>)
            if (why(fault) == none) code(fault),
        },
        {'bad_id', 'conflict', 'bad_request', 'resume_expired', 'storage'},
      );
    }
  });

  // The last: it looks back at the others.
  test('no sample is left out', () {
    final all = {
      for (final file in Directory('test/golden').listSync())
        if (file.uri.pathSegments.last case final name
            when name.endsWith('.cbor'))
          name.substring(0, name.length - '.cbor'.length),
    };
    expect(all.difference(read), isEmpty);
  });
}
