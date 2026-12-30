// The notes and one at work, without a page: what is kept up, what is sent and
// how often, and what becomes of words that two people write at once.

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_notes/src/api.dart';
import 'package:kuri_notes/src/notes.dart';
import 'package:kuri_notes/src/paper.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import 'fake_notes.dart';

const offline = BackendError('unreachable', offline: true);

Future<void> quiet([int ms = 0]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late FakeNotes all;
  late FakeHost host;
  late FakeNoteBackend ana, bo;
  late Notes notes;

  setUp(() {
    all = FakeNotes();
    host = FakeHost();
    ana = all.at('ana');
    bo = all.at('bo');
  });

  Notes begin({bool knows = true, Who? who, Host? on}) {
    final begun = Notes(
      Shell(
        who: who ?? FakeHousehold('ana', knows: knows),
        backend: ana,
        host: on ?? host,
      ),
      patience: const Duration(milliseconds: 30),
      pause: const Duration(milliseconds: 20),
      rest: const Duration(milliseconds: 5),
      now: () => DateTime(2026, 12, 24, 12),
    )..start();
    addTearDown(begun.stop);
    return begun;
  }

  Future<Paper> open(FakeNote note) async {
    notes = begin();
    await quiet();
    final paper = notes.open(note.id)!;
    await quiet();
    return paper;
  }

  /// Bo writes [text], as he sees the note now.
  Future<void> boWrites(FakeNote note, String text) => bo.call(
    'note/1',
    'note.write',
    {'note': note.id, 'id': newId(), 'seen': note.version, 'text': text},
  );

  List<String> titles() => [for (final note in notes.all) note.title];
  List<String> items(Paper paper) => [
    for (final item in paper.items)
      '${item.done == null ? '' : '✓'}${item.text}',
  ];

  test('what is kept goes on once the shell names who is here', () async {
    final soup = all.text('ana', 'Soup', 'Leeks'),
        list = all.list('ana', 'Shop', ['Milk']);
    final who = Later();
    notes = begin(who: who);
    await quiet();
    final paper = notes.open(soup.id)!, shop = notes.open(list.id)!;
    await quiet();
    shop.adding = 'Eggs';
    await quiet(10);
    // From here on it is kept under their name, and there is some already.
    host.store
      ..clear()
      ..['draft/${soup.id}'] =
          '{"words":{"text":{"text":"Leeks, potatoes","of":["${soup.version}"]}},'
          '"doing":[],"adding":""}'
      ..['draft/${list.id}'] = '{"words":{},"doing":[],"adding":"Bread"}';
    // It goes on from what was read before.
    ana.fails['note.get'] = offline;
    who.come();
    await quiet();
    expect(shop.adding, 'Eggs', reason: 'one beside the other');
    expect(paper.wordsAt(Paper.text), 'Leeks, potatoes');
    await quiet(50);
    expect(soup.text, 'Leeks, potatoes');
    expect(host.store.keys, ['draft/${list.id}', 'draft/${list.id}/beside']);
    ana.fails.clear();
    // Each is there as the note is opened again.
    for (final (words, left) in [('Bread', 1), ('Eggs', 0)]) {
      notes.stop();
      notes = begin();
      await quiet();
      final again = notes.open(list.id)!;
      await quiet();
      expect(again.adding, words);
      again.adding = '';
      await quiet(20);
      expect(host.store, hasLength(left));
    }
  });

  test('what they kept is not lost where something was cleared', () async {
    final soup = all.text('ana', 'Soup', 'Leeks');
    final who = Later();
    notes = begin(who: who);
    await quiet();
    final paper = notes.open(soup.id)!;
    await quiet();
    paper.adding = 'Eggs';
    await quiet(10);
    paper.adding = '';
    host.store
      ..clear()
      ..['draft/${soup.id}'] = '{"words":{},"doing":[],"adding":"Bread"}';
    who.come();
    await quiet(20);
    expect(paper.adding, 'Bread');
    expect(host.store.keys, ['draft/${soup.id}']);
  });

  test('nothing is read before it is known what is kept', () async {
    final soup = all.text('ana', 'Soup', 'Leeks');
    final slow = _Slow();
    notes = begin(on: slow);
    await quiet();
    final paper = notes.open(soup.id)!;
    all.moved(soup);
    unawaited(paper.read());
    await quiet(10);
    expect((ana.count('note.get'), paper.view), (0, null));
    slow.known.complete();
    await quiet();
    expect(paper.view!.title, 'Soup');
  });

  test('what is written while that is looked up is kept beside it', () async {
    final soup = all.text('ana', 'Soup', 'Leeks');
    for (final closed in [false, true]) {
      final slow = _Slow()..known.complete();
      final who = Later();
      notes = begin(who: who, on: slow);
      await quiet();
      final paper = notes.open(soup.id)!;
      await quiet();
      slow
        ..store['draft/${soup.id}'] = '{"words":{},"doing":[],"adding":"Bread"}'
        ..known = Completer();
      who.come();
      await quiet();
      paper.adding = 'Eggs';
      await quiet(10);
      expect(slow.store, hasLength(1));
      if (closed) notes.stop();
      slow.known.complete();
      await quiet(10);
      if (!closed) expect(paper.adding, 'Eggs');
      expect(slow.store['draft/${soup.id}'], contains('Bread'));
      expect(slow.store['draft/${soup.id}/beside'], contains('Eggs'));
    }
  });

  test('what was written twice before they were known is all kept', () async {
    final shop = all.list('ana', 'Shop', ['Milk']);
    for (final words in ['Eggs', 'Bread']) {
      final who = Later();
      notes = begin(who: who);
      await quiet();
      final paper = notes.open(shop.id)!;
      await quiet();
      final before = {...host.store};
      host.store.clear();
      paper.adding = words;
      who.come();
      host.store.addAll(before);
      await quiet(10);
      notes.stop();
    }
    expect(host.store['draft/${shop.id}'], contains('Eggs'));
    expect(host.store['draft/${shop.id}/beside'], contains('Bread'));
  });

  test('what they kept is given back where the note is no more', () async {
    final shop = all.list('ana', 'Shop', ['Milk']);
    final who = Later();
    notes = begin(who: who);
    await quiet();
    final paper = notes.open(shop.id)!;
    await quiet();
    ana.fails['note.get'] = const BackendError('not_found');
    await paper.read();
    expect(paper.gone, isTrue);
    host.store['draft/${shop.id}'] =
        '{"words":{},"adding":"Bread","doing":[{"method":"add","id":"c1",'
        '"time":0,"of":[],"args":{"items":[{"id":"e1","text":"Eggs"}]}}]}';
    who.come();
    await quiet(10);
    expect(paper.gone, isTrue);
    expect(paper.orphaned, allOf(contains('Eggs'), contains('Bread')));
  });

  test('what they kept is done where the note is there again', () async {
    final shop = all.list('bo', 'Shop', ['Milk'], shared: ['ana']);
    final who = Later();
    notes = begin(who: who);
    await quiet();
    final paper = notes.open(shop.id)!;
    await quiet();
    ana.fails['note.get'] = const BackendError('not_found');
    await paper.read();
    ana.fails['note.get'] = offline;
    host.store['draft/${shop.id}'] =
        '{"words":{},"adding":"","doing":[{"method":"tick","id":"c1",'
        '"time":0,"of":[],"args":{"items":["${shop.items.single.id}"],'
        '"done":true}}]}';
    who.come();
    await quiet(10);
    expect((paper.gone, paper.trouble), (false, offline));
    ana.fails.clear();
    await paper.read();
    await quiet(20);
    expect(items(paper), ['✓Milk']);
    expect(host.store, isEmpty);
  });

  for (final failed in [false, true]) {
    test('nor against what is old, being read or not to be had', () async {
      final soup = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      final who = Later();
      notes = begin(who: who);
      await quiet();
      final paper = notes.open(soup.id)!;
      await quiet();
      final answer = ana.holds['note.get'] = Completer();
      if (failed) ana.fails['note.get'] = offline;
      await boWrites(soup, 'Leeks, cream');
      await quiet();
      host.store['draft/${soup.id}'] =
          '{"words":{"text":{"text":"Leeks","of":["old"]}},'
          '"doing":[],"adding":""}';
      who.come();
      await quiet(10);
      answer.complete();
      await quiet(10);
      expect(paper.draft(Paper.text)?.text, 'Leeks');
    });
  }

  test('what is kept is sent only if it is whole, and as it was', () async {
    final shop = all.list('ana', 'Shop', ['Milk']);
    final other = all.list('ana', 'Other', []);
    final milk = shop.items.single.id;
    host.store['draft/${shop.id}'] = jsonEncode({
      'words': <String, Object?>{},
      'adding': '',
      'doing': [
        for (final (id, method, args) in [
          ('c1', 'delete', <String, Object?>{}),
          ('c2', 'share', {'with': 'bo'}),
          ('c3', 'tick', {'done': true}),
          ('c4', 'title', {'title': 7}),
          ('c5', 'more', <String, Object?>{}),
          (
            'c9',
            'move',
            {
              'item': milk,
              'to': {'type': 'after'},
            },
          ),
          (
            'c10',
            'remove',
            {
              'items': [7],
            },
          ),
          (
            'c6',
            'tick',
            {
              'items': [milk, 7],
              'done': true,
              'note': other.id,
              'id': 'c7',
            },
          ),
          (
            'c8',
            'add',
            {
              'items': [
                {'id': 'e1', 'text': 'Eggs', 'more': 1},
                {'id': 'e2'},
              ],
              'to': {'type': 'first'},
            },
          ),
        ])
          {
            'method': method,
            'id': id,
            'args': args,
            'time': 0,
            'of': <Object>[],
          },
      ],
    });
    final paper = await open(shop);
    await quiet(20);
    expect(items(paper), ['Eggs', '✓Milk']);
    expect(host.store, isEmpty);
    expect(ana.last('note.add')['items'], [
      {'id': 'e1', 'text': 'Eggs'},
    ]);
    expect(
      [
        for (final (method, args) in ana.asked)
          if (args['id'] case final id?) (method, id, args['note']),
      ],
      [('note.tick', 'c6', shop.id), ('note.add', 'c8', shop.id)],
    );
  });

  test('what they kept is not held against what is old', () async {
    final soup = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
    final other = all.text('ana', 'Keys', '');
    final who = Later();
    notes = begin(who: who);
    await quiet();
    final paper = notes.open(soup.id)!;
    await quiet();
    notes.open(other.id);
    await boWrites(soup, 'Leeks, cream');
    await quiet();
    host.store['draft/${soup.id}'] =
        '{"words":{"text":{"text":"Leeks","of":["old"]}},'
        '"doing":[],"adding":""}';
    who.come();
    await quiet(10);
    expect(paper.draft(Paper.text)!.parted, isTrue);
  });

  test('what is written here is kept under the name they get', () async {
    final soup = all.text('ana', 'Soup', 'Leeks');
    final who = Later();
    notes = begin(who: who);
    await quiet();
    final paper = notes.open(soup.id)!;
    await quiet();
    ana.fails['note.write'] = offline;
    paper.write(Paper.text, 'Leeks, potatoes');
    await quiet(10);
    host.store.clear();
    who.come();
    await quiet(10);
    notes.stop();
    ana.fails.clear();
    expect(host.store.keys, ['draft/${soup.id}']);
    notes = begin();
    await quiet();
    notes.open(soup.id);
    await quiet(40);
    expect((soup.text, host.store.isEmpty), ('Leeks, potatoes', true));
  });

  group('the list', () {
    test('the last changed first, and read again as they change', () async {
      final soup = all.text('ana', 'Soup', '');
      all.text('ana', 'Keys', '');
      all.text('bo', 'His own', '');
      notes = begin();
      await quiet();
      expect(titles(), ['Keys', 'Soup']);
      all.moved(soup, by: 'ana');
      await quiet();
      expect(titles(), ['Soup', 'Keys']);
      all.text('bo', 'Party', '', shared: ['ana']);
      await quiet();
      expect(titles(), ['Party', 'Soup', 'Keys']);
    });

    test('a page at a time, and as far as it was read again', () async {
      all.perPage = 2;
      for (var n = 1; n <= 5; n++) {
        all.text('ana', '$n', '');
      }
      notes = begin();
      await quiet();
      expect(titles(), ['5', '4']);
      expect(notes.hasMore, isTrue);
      await notes.more();
      expect(titles(), ['5', '4', '3', '2']);
      all.text('ana', '6', '');
      await quiet();
      expect(titles(), ['6', '5', '4', '3']);
      await notes.more();
      await notes.more();
      expect(titles(), ['6', '5', '4', '3', '2', '1']);
      expect(notes.hasMore, isFalse);
    });

    test('a service that is not there is asked, and says so', () async {
      ana
        ..ready = false
        ..fails['note.list'] = offline;
      notes = begin();
      await quiet(50);
      expect(notes.loaded, isFalse);
      expect(notes.trouble!.offline, isTrue);
      ana.fails.clear();
      await notes.again();
      expect(notes.loaded, isTrue);
      expect(notes.trouble, isNull);
    });

    test('put back from a copy, all is read anew', () async {
      final note = all.text('ana', 'Soup', 'Leeks');
      final paper = await open(note);
      note
        ..title = 'Older'
        ..text = 'Older'
        ..version = 'v-1';
      ana.end('resume_expired');
      await quiet();
      expect(ana.following, 1);
      expect(titles(), ['Older']);
      expect(paper.wordsAt(Paper.text), 'Older');
    });

    test('ended for good, it says why until the person looks again', () async {
      notes = begin();
      await quiet();
      ana.end('too_many_streams');
      await quiet();
      expect(notes.trouble!.code, 'too_many_streams');
      expect(ana.following, 0);
      notes.look();
      await quiet();
      expect(notes.trouble, isNull);
      expect(ana.following, 1);
    });

    test('made again after no answer, there is one', () async {
      notes = begin();
      await quiet();
      ana.loses['note.make'] = offline;
      await expectLater(notes.make(text: ''), throwsA(offline));
      ana.loses.clear();
      final id = await notes.make(text: '');
      expect(all.notes.keys, [id]);
      expect(await notes.make(text: ''), isNot(id));
      expect(all.notes, hasLength(2));
    });

    test('who is here is asked again if there was no answer', () async {
      ana.fails['note.people'] = offline;
      notes = begin(who: Later());
      await quiet();
      expect(notes.names.me, isNull, reason: 'not the one who stands in');
      ana.fails.clear();
      await quiet(1100);
      expect(notes.names.isMe('ana'), isTrue);
    });

    test('and when the person asks again', () async {
      ana.fails['note.people'] = const BackendError('denied');
      notes = begin(who: Later());
      await quiet();
      ana.fails.clear();
      await notes.again();
      await quiet();
      expect(notes.names.isMe('ana'), isTrue);
    });

    test('who is here the notes know, where the shell does not', () async {
      notes = begin(knows: false);
      await quiet();
      expect(notes.names.isMe('ana'), isTrue);
      expect(notes.names.of('bo'), 'Bo');
      notes.names.of('gone');
      await quiet();
      expect(notes.names.of('gone'), 'Someone who left');
    });
  });

  group('words', () {
    test('are sent when the person pauses, and all at once', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      final paper = await open(note);
      paper
        ..write(Paper.text, 'Leeks,')
        ..write(Paper.text, 'Leeks, potatoes');
      expect(paper.unsaved, isTrue);
      expect(ana.count('note.write'), 0);
      await quiet(40);
      expect(ana.count('note.write'), 1);
      expect(note.text, 'Leeks, potatoes');
      expect(paper.unsaved, isFalse);
      paper.write(Paper.title, 'Leek soup');
      await quiet(40);
      expect(note.title, 'Leek soup');
      expect(host.store, isEmpty);
    });

    test('written back to what they were are not sent', () async {
      final paper = await open(all.text('ana', 'Soup', 'Leeks'));
      paper
        ..write(Paper.text, 'Leek')
        ..write(Paper.text, 'Leeks');
      expect(paper.unsaved, isFalse);
      await quiet(40);
      expect(ana.count('note.write'), 0);
    });

    test('go on while the ones before are on their way', () async {
      final note = all.text('ana', 'Soup', '');
      final paper = await open(note);
      final hold = ana.holds['note.write'] = Completer<void>();
      paper.write(Paper.text, 'Leeks');
      await quiet(40);
      paper.write(Paper.text, 'Leeks, potatoes');
      await quiet(40);
      expect(ana.count('note.write'), 1);
      expect(paper.wordsAt(Paper.text), 'Leeks, potatoes');
      ana.holds.clear();
      hold.complete();
      await quiet(40);
      expect(note.text, 'Leeks, potatoes');
      expect(ana.count('note.write'), 2);
      expect(paper.draft(Paper.text), isNull);
    });

    test('sent again after no answer, they are written once', () async {
      final note = all.text('ana', 'Soup', '');
      final paper = await open(note);
      ana.loses['note.write'] = offline;
      paper.write(Paper.text, 'Leeks');
      await quiet(40);
      expect(note.text, 'Leeks');
      expect(paper.stuck, isNotNull);
      final first = ana.last('note.write');
      ana.loses.clear();
      paper.nudge();
      await quiet();
      expect(ana.count('note.write'), 2);
      expect(ana.last('note.write'), first);
      expect((paper.stuck, paper.unsaved), (null, false));
    });

    test('someone else’s come in where nobody writes', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      final paper = await open(note);
      await boWrites(note, 'Leeks and cream');
      await quiet();
      expect(paper.wordsAt(Paper.text), 'Leeks and cream');
    });

    test('of two who write at once, both are there to choose', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      final paper = await open(note);
      paper.write(Paper.text, 'Leeks, mine');
      await boWrites(note, 'Leeks, his');
      await quiet(60);
      expect(ana.count('note.write'), 0, reason: 'the person is asked first');
      expect(paper.draft(Paper.text)!.parted, isTrue);
      expect(paper.wordsAt(Paper.text), 'Leeks, mine');
      expect(paper.theirs(Paper.text), 'Leeks, his');
      paper.write(Paper.text, 'Leeks, mine and his');
      await quiet(40);
      expect(note.text, 'Leeks, his');
      paper.keepMine(Paper.text);
      await quiet();
      expect(note.text, 'Leeks, mine and his');
      expect(paper.unsaved, isFalse);
    });

    test('refused for someone who was before, none are lost', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      final paper = await open(note);
      // He writes while hers are on their way, and nobody is told yet.
      note
        ..text = 'his'
        ..version = 'v1';
      paper
        ..write(Paper.text, 'mine')
        ..flush(Paper.text)
        ..write(Paper.text, 'mine, longer');
      await quiet();
      expect(paper.draft(Paper.text)!.parted, isTrue);
      expect(paper.wordsAt(Paper.text), 'mine, longer');
      expect(paper.theirs(Paper.text), 'his');
      paper.takeTheirs(Paper.text);
      expect(paper.wordsAt(Paper.text), 'his');
      await quiet(40);
      expect(note.text, 'his');
      expect(host.store, isEmpty);
    });

    for (final (why, then) in [
      ('changed', 'his'),
      ('not_found', null),
      ('too_much', 'mine, longer'),
    ]) {
      test('written one after another, the last stay: $why', () async {
        final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
        final paper = await open(note);
        ana.fails['note.write'] = offline;
        paper
          ..write(Paper.text, 'mine')
          ..flush(Paper.text)
          ..write(Paper.text, 'mine, longer')
          ..flush(Paper.text);
        await quiet();
        ana.fails.clear();
        switch (why) {
          case 'changed':
            note
              ..text = 'his'
              ..version = 'v1';
          case 'not_found':
            all.notes.remove(note.id);
          default:
            ana.fails['note.write'] = BackendError(why);
        }
        paper.nudge();
        await quiet(5);
        ana.fails.clear();
        expect(ana.count('note.write'), 2, reason: 'the first one, again');
        expect(paper.wordsAt(Paper.text), 'mine, longer');
        await quiet(60);
        if (then != null) expect(note.text, then);
        expect(paper.gone, why == 'not_found');
        if (paper.gone) expect(paper.orphaned, 'mine, longer');
      });
    }

    test('that both wrote alike are no matter', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      final paper = await open(note);
      paper.write(Paper.text, 'Leeks!');
      await boWrites(note, 'Leeks!');
      await quiet(40);
      expect(paper.unsaved, isFalse);
      expect(ana.count('note.write'), 0);
    });

    test('the service does not take are kept until they are other', () async {
      final note = all.text('ana', 'Soup', '');
      final paper = await open(note);
      ana.fails['note.write'] = const BackendError('too_much');
      paper.write(Paper.text, 'long');
      await quiet(60);
      expect(ana.count('note.write'), 1, reason: 'not again and again');
      expect(paper.draft(Paper.text)!.refused!.code, 'too_much');
      expect((paper.wordsAt(Paper.text), paper.sending), ('long', false));
      ana.fails.clear();
      paper.write(Paper.text, 'short');
      await quiet(40);
      expect(note.text, 'short');
    });

    test('outlive the page, and go on from what they were of', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      var paper = await open(note);
      ana.fails['note.write'] = offline;
      paper.write(Paper.text, 'Leeks, potatoes');
      await quiet(40);
      notes.stop();
      expect(host.store['draft/${note.id}'], contains('potatoes'));
      ana.fails.clear();
      paper = await open(note);
      expect(paper.wordsAt(Paper.text), 'Leeks, potatoes');
      await quiet(40);
      expect(note.text, 'Leeks, potatoes');
      expect(host.store, isEmpty);
    });

    test(
      'that were written before the page went are not asked about',
      () async {
        final note = all.text('ana', 'Soup', 'Leeks');
        var paper = await open(note);
        ana.loses['note.write'] = offline;
        paper.write(Paper.text, 'Leeks, potatoes');
        await quiet(40);
        paper.write(Paper.text, 'Leeks, potatoes, cream');
        await quiet(40);
        notes.stop();
        ana.loses.clear();
        expect(note.text, 'Leeks, potatoes');
        paper = await open(note);
        expect(paper.draft(Paper.text)?.parted ?? false, isFalse);
        await quiet(40);
        expect(note.text, 'Leeks, potatoes, cream');
      },
    );

    test('kept here while someone else wrote are both there', () async {
      final note = all.text('ana', 'Soup', 'Leeks', shared: ['bo']);
      var paper = await open(note);
      ana.fails['note.write'] = offline;
      paper.write(Paper.text, 'mine');
      await quiet(40);
      notes.stop();
      ana.fails.clear();
      await boWrites(note, 'his');
      paper = await open(note);
      await quiet(40);
      expect(note.text, 'his');
      expect(paper.draft(Paper.text)!.parted, isTrue);
      expect(paper.wordsAt(Paper.text), 'mine');
    });

    test('are sent on going to another note, and on settling', () async {
      final soup = all.text('ana', 'Soup', '');
      final keys = all.text('ana', 'Keys', '');
      final paper = await open(soup);
      paper.write(Paper.text, 'Leeks');
      final other = notes.open(keys.id)!;
      await quiet();
      expect(soup.text, 'Leeks');
      other.write(Paper.text, 'With Cy');
      expect(notes.unsaved, isTrue);
      expect(await notes.settle(), isTrue);
      expect(keys.text, 'With Cy');
      ana.fails['note.write'] = offline;
      other.write(Paper.text, 'With Bo');
      expect(
        await notes.settle(patience: const Duration(milliseconds: 100)),
        isFalse,
      );
    });

    test('in a note that goes are still there', () async {
      final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
      final paper = await open(note);
      paper.write(Paper.text, 'Leeks, potatoes');
      await bo.call('note/1', 'note.delete', {'note': note.id, 'id': 'x'});
      await quiet(40);
      expect(paper.gone, isTrue);
      expect(paper.orphaned, 'Leeks, potatoes');
      paper.letGo();
      await quiet();
      expect((paper.unsaved, host.store.isEmpty), (false, true));
    });

    test('on their way to a note that goes are there at once', () async {
      final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
      final shop = all.list('bo', 'Shop', ['Milk'], shared: ['ana']);
      final paper = await open(note), list = notes.open(shop.id)!;
      await quiet();
      for (final method in ['write', 'title', 'add', 'reword']) {
        ana.fails['note.$method'] = offline;
      }
      paper
        ..write(Paper.text, 'Leeks, potatoes')
        ..write(Paper.title, 'Leek soup')
        ..flushAll();
      final [eggs, _] = list.add(['Eggs', 'Mistake'], To.last);
      list
        ..write(Paper.item(eggs), 'Six eggs')
        ..flushAll();
      await quiet(10);
      expect((paper.stuck, list.stuck), (offline, offline));
      all.notes.clear();
      all.tell(notes: [note.id, shop.id]);
      notes.open(note.id);
      await quiet(10);
      expect((paper.gone, paper.sending, paper.stuck), (true, false, null));
      expect(paper.orphaned, 'Leeks, potatoes');
      notes.open(shop.id);
      await quiet(10);
      expect(list.orphaned.split('\n').toSet(), {'Six eggs', 'Mistake'});
      expect(await notes.settle(), isFalse);
      paper.letGo();
      list.letGo();
      ana.fails.clear();
      await quiet(20);
      expect((notes.unsaved, host.store.isEmpty), (false, true));
    });

    test('are let go of though they are on their way', () async {
      final note = all.text('ana', 'Soup', 'Leeks');
      final paper = await open(note);
      final hold = ana.holds['note.write'] = Completer<void>();
      paper
        ..write(Paper.text, 'Leeks, potatoes')
        ..flushAll();
      await quiet();
      await paper.ask(Change.delete());
      paper.letGo();
      hold.complete();
      await quiet(20);
      expect((paper.gone, paper.orphaned, notes.unsaved), (true, '', false));
      expect(host.store, isEmpty);
    });

    test('of a title alone do not outlive the note', () async {
      final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
      final paper = await open(note);
      all.notes.remove(note.id);
      paper.write(Paper.title, 'Leek soup');
      await quiet(60);
      expect((paper.gone, notes.unsaved), (true, false));
      expect(await notes.settle(), isTrue);
      expect(ana.count('note.title'), 1);
    });

    for (final way in ['on their way', 'written on since', 'not sent yet']) {
      test('in a note that comes back go on: $way', () async {
        final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
        final paper = await open(note);
        if (way != 'not sent yet') {
          ana.fails['note.write'] = offline;
          paper
            ..write(Paper.text, 'mine')
            ..flush(Paper.text);
          await quiet();
        }
        paper.write(Paper.text, 'mine, longer');
        if (way == 'on their way') paper.flush(Paper.text);
        note.shared.remove('ana');
        await paper.read();
        expect((paper.gone, paper.orphaned), (true, 'mine, longer'));
        await quiet(40);
        ana.fails.clear();
        note.shared.add('ana');
        await paper.read();
        expect(paper.draft(Paper.text)!.parted, isFalse);
        await quiet(60);
        expect((note.text, paper.unsaved), ('mine, longer', false));
      });
    }

    test('of an item that was taken off again are not kept', () async {
      final shop = all.list('ana', 'Shop', ['Milk']);
      final had = shop.items.single.id;
      var paper = await open(shop);
      for (final method in ['add', 'reword', 'remove']) {
        ana.fails['note.$method'] = offline;
      }
      final [mistake, eggs] = paper.add(['Mistake', 'Eggs'], To.last);
      paper
        ..write(Paper.item(mistake), 'Wrong')
        ..write(Paper.item(had), 'Oat milk')
        ..flushAll()
        ..remove({mistake, had})
        ..write(Paper.item(eggs), '')
        ..adding = ' ';
      await quiet(40);
      notes.stop();
      all.notes.clear();
      paper = await open(shop);
      expect((paper.gone, paper.orphaned), (true, ''));
      expect(notes.unsaved, isFalse);
      await quiet(20);
      expect(host.store, isEmpty);
    });

    test('of an item taken off and put back outlive the page', () async {
      final shop = all.list('ana', 'Shop', ['Milk', 'Rice']);
      final [milk, rice] = [for (final item in shop.items) item.id];
      var paper = await open(shop);
      for (final method in ['add', 'reword', 'remove', 'tick']) {
        ana.fails['note.$method'] = offline;
      }
      paper
        ..write(Paper.item(milk), 'Oat milk')
        ..flushAll();
      paper.remove({milk})();
      paper
        ..write(Paper.item(milk), 'Soy milk')
        ..tick({rice}, true);
      final [eggs] = paper.add(['Eggs'], To.last);
      paper.write(Paper.item(eggs), '');
      await quiet(10);
      notes.stop();
      ana.fails.clear();
      paper = await open(shop);
      await quiet(60);
      expect(items(paper), ['Soy milk', '✓Rice', '']);
      expect(
        [for (final item in shop.items) item.text],
        ['Soy milk', 'Rice', ''],
      );
      expect(paper.orphans, isEmpty);
      expect((paper.unsaved, host.store.isEmpty), (false, true));
    });

    for (final why in ['changed', 'not_found', 'too_much']) {
      test('refused do not come back once it is taken off: $why', () async {
        final shop = all.list('ana', 'Shop', ['Milk'], shared: ['bo']);
        final milk = shop.items.single;
        final paper = await open(shop);
        for (final method in ['add', 'reword', 'remove']) {
          ana.fails['note.$method'] = offline;
        }
        final [eggs] = paper.add(['Eggs'], To.last);
        paper
          ..write(Paper.item(milk.id), 'Oat milk')
          ..flushAll()
          ..remove({milk.id, eggs});
        await quiet();
        ana.fails
          ..clear()
          ..['note.add'] = const BackendError('too_much');
        if (why == 'changed') milk.version = 'v1';
        if (why == 'not_found') shop.items.clear();
        if (why == 'too_much') {
          ana.fails['note.reword'] = const BackendError('too_much');
        }
        paper.nudge();
        await quiet(20);
        expect(shop.items, isEmpty);
        expect(paper.orphans, isEmpty);
        expect(paper.adding, '');
        expect((paper.unsaved, host.store.isEmpty), (false, true));
      });
    }

    test('taken away from an item that is gone do not come back', () async {
      final shop = all.list('bo', 'Shop', ['Milk'], shared: ['ana']);
      final milk = Paper.item(shop.items.single.id);
      var paper = await open(shop);
      ana.fails['note.reword'] = offline;
      paper
        ..write(milk, 'Oat milk')
        ..flushAll()
        ..write(milk, ' ');
      await quiet(10);
      notes.stop();
      ana.fails.clear();
      shop.items.clear();
      paper = await open(shop);
      await quiet(40);
      expect(paper.orphans, isEmpty);
      expect((paper.unsaved, host.store.isEmpty), (false, true));
    });

    test('of an item put back, in a note that comes back, go on', () async {
      final shop = all.list('bo', 'Shop', ['Milk'], shared: ['ana']);
      final milk = shop.items.single;
      final paper = await open(shop);
      for (final method in ['add', 'reword', 'remove']) {
        ana.fails['note.$method'] = offline;
      }
      paper.remove({milk.id})();
      paper.write(Paper.item(milk.id), 'Oat milk');
      shop.shared.remove('ana');
      await paper.read();
      expect(paper.orphaned, 'Oat milk');
      ana.fails.clear();
      shop.shared.add('ana');
      await paper.read();
      expect(paper.draft(Paper.item(milk.id))!.parted, isFalse);
      await quiet(40);
      expect((milk.text, paper.unsaved), ('Oat milk', false));
    });

    test('of an item put back late, in a note that comes back', () async {
      final shop = all.list('bo', 'Shop', ['Milk'], shared: ['ana']);
      final milk = shop.items.single;
      final paper = await open(shop);
      ana.fails['note.reword'] = offline;
      paper
        ..write(Paper.item(milk.id), 'Oat milk')
        ..flushAll();
      await quiet();
      final back = paper.remove({milk.id});
      // The first is refused, and the next is not sent.
      ana.fails
        ..['note.reword'] = const BackendError('too_much')
        ..['note.remove'] = offline;
      paper.nudge();
      await quiet(20);
      back();
      paper.write(Paper.item(milk.id), 'Soy milk');
      shop.shared.remove('ana');
      await paper.read();
      shop.shared.add('ana');
      await paper.read();
      expect(paper.draft(Paper.item(milk.id))!.parted, isFalse);
    });

    test('nothing is said of an item that was taken off since', () async {
      final shop = all.list('ana', 'Shop', ['Milk']);
      final paper = await open(shop);
      final said = <String>[];
      paper.onRefused = (why) => said.add(why.code);
      for (final method in ['add', 'move', 'remove']) {
        ana.fails['note.$method'] = offline;
      }
      final [eggs] = paper.add(['Eggs'], To.last);
      paper
        ..move(eggs, To.first)
        ..remove({eggs})
        ..move(shop.items.single.id, To.last)
        ..remove({shop.items.single.id});
      await quiet();
      ana.fails
        ..clear()
        ..['note.add'] = const BackendError('too_much');
      shop.items.clear();
      paper.nudge();
      await quiet(20);
      expect(said, isEmpty);
      expect(ana.count('note.move'), 1, reason: 'of the one that was there');
      expect(paper.unsaved, isFalse);
    });

    test('sent before the note went are the person’s own', () async {
      final note = all.text('bo', 'Soup', 'Leeks', shared: ['ana']);
      final paper = await open(note);
      ana.fails['note.write'] = offline;
      paper
        ..write(Paper.text, 'mine')
        ..flushAll();
      await quiet();
      final first = ana.last('note.write');
      note.shared.remove('ana');
      await paper.read();
      note.shared.add('ana');
      await paper.read();
      paper
        ..write(Paper.text, 'mine, longer')
        ..flushAll();
      await quiet();
      // The first had only been slow.
      ana.fails.clear();
      await ana.call('note/1', 'note.write', first);
      paper.nudge();
      await quiet(60);
      expect(paper.draft(Paper.text)?.parted ?? false, isFalse);
      expect((note.text, paper.unsaved), ('mine, longer', false));
    });

    test('that arrived unheard are not added again', () async {
      final shop = all.list('ana', 'Shop', ['Milk']);
      var paper = await open(shop);
      ana.loses['note.add'] = offline;
      paper.add(['Bread'], To.last);
      await quiet(20);
      notes.stop();
      ana.loses.clear();
      shop.items.removeLast();
      paper = await open(shop);
      await quiet(20);
      expect(items(paper), ['Milk']);
      expect((paper.unsaved, host.store.isEmpty), (false, true));
    });

    test('on a new item are sent though the page is left at once', () async {
      final shop = all.list('ana', 'Shop', ['Milk']);
      var paper = await open(shop);
      ana.fails['note.add'] = offline;
      final [eggs] = paper.add([''], To.last);
      paper.write(Paper.item(eggs), 'Eggs');
      await quiet(40);
      notes.stop();
      ana.fails.clear();
      // It arrives, and nobody hears of it.
      ana.loses['note.add'] = offline;
      paper = await open(shop);
      await quiet(40);
      notes.stop();
      ana.loses.clear();
      expect(shop.items, hasLength(2));
      paper = await open(shop);
      paper.flushAll();
      expect(await notes.settle(), isTrue);
      expect(paper.draft(Paper.item(eggs)), isNull);
      expect(shop.items.last.text, 'Eggs');
    });

    test('on a new item go on after the page went', () async {
      final shop = all.list('ana', 'Shop', ['Milk']);
      var paper = await open(shop);
      ana.fails['note.add'] = offline;
      final [eggs, mistake] = paper.add(['', 'Mistake'], To.last);
      paper
        ..write(Paper.item(eggs), 'Eggs')
        ..remove({mistake});
      await quiet(40);
      notes.stop();
      ana.fails.clear();
      paper = await open(shop);
      await quiet(60);
      expect(items(paper), ['Milk', 'Eggs']);
      expect([for (final item in shop.items) item.text], ['Milk', 'Eggs']);
      expect((paper.unsaved, host.store.isEmpty), (false, true));
    });
  });

  group('a list', () {
    late FakeNote list;
    setUp(
      () => list = all.list(
        'ana',
        'Groceries',
        ['Milk', 'Eggs', 'Rice'],
        shared: ['bo'],
      ),
    );

    test('is as the person made it before the home has said so', () async {
      final paper = await open(list);
      ana.fails['note.tick'] = offline;
      paper
        ..tick({'i1'}, true)
        ..move('i3', To.first)
        ..add(['Bread', 'Salt'], const To.after('i3'))
        ..remove({'i2'});
      expect(items(paper), ['Rice', 'Bread', 'Salt', '✓Milk']);
      expect(paper.items.last.done!.by, 'ana');
      await quiet();
      expect(paper.stuck, isNotNull);
      expect(list.items, hasLength(3));
      ana.fails.clear();
      paper.nudge();
      await quiet(20);
      expect(
        [for (final i in list.items) i.text],
        ['Rice', 'Bread', 'Salt', 'Milk'],
      );
      expect(items(paper), ['Rice', 'Bread', 'Salt', '✓Milk']);
      expect(paper.unsaved, isFalse);
    });

    test('two who change it at once are both heard', () async {
      final paper = await open(list);
      ana.fails['note.tick'] = offline;
      paper.tick({'i1'}, true);
      await quiet();
      await bo.call('note/1', 'note.add', {
        'note': list.id,
        'id': 'a',
        'items': [
          {'id': 'x', 'text': 'Butter'},
        ],
        'to': {'type': 'last'},
      });
      await quiet();
      expect(items(paper), ['✓Milk', 'Eggs', 'Rice', 'Butter']);
      ana.fails.clear();
      paper.nudge();
      await quiet();
      expect(items(paper), ['✓Milk', 'Eggs', 'Rice', 'Butter']);
      expect(list.item('Milk').done, isNotNull);
    });

    test('an item is written in as soon as it is there', () async {
      final paper = await open(list);
      final hold = ana.holds['note.add'] = Completer<void>();
      final [id] = paper.add(['Bread'], To.last);
      paper
        ..write(Paper.item(id), 'Brown bread')
        ..flush(Paper.item(id));
      ana.holds.clear();
      hold.complete();
      await quiet();
      expect(list.items.last.text, 'Brown bread');
      expect(paper.unsaved, isFalse);
    });

    test('an item that goes while one writes in it can be put back', () async {
      final paper = await open(list);
      paper.write(Paper.item('i2'), 'Twelve eggs');
      list.items.removeAt(1);
      all.moved(list, by: 'bo');
      await quiet(40);
      expect(ana.count('note.reword'), 0);
      expect(paper.orphans.single.text, 'Twelve eggs');
      paper.putBack('i2');
      await quiet();
      expect(items(paper), ['Milk', 'Rice', 'Twelve eggs']);
      expect((list.items.last.id, paper.orphans.isEmpty), ('i2', true));
    });

    test('two who write in one item are asked of that item alone', () async {
      final paper = await open(list);
      paper
        ..write(Paper.item('i1'), 'Oat milk')
        ..write(Paper.item('i3'), 'Brown rice');
      list.item('Milk')
        ..text = 'Two milk'
        ..version = 'v1';
      all.moved(list, by: 'bo');
      await quiet(40);
      expect(paper.draft(Paper.item('i1'))!.parted, isTrue);
      expect(list.items.last.text, 'Brown rice');
      paper.keepMine(Paper.item('i1'));
      await quiet();
      expect(list.items.first.text, 'Oat milk');
    });

    test('what was taken off is put back where it was', () async {
      final paper = await open(list);
      paper.tick({'i2'}, true);
      final back = paper.remove({'i1', 'i2'});
      await quiet();
      expect(items(paper), ['Rice']);
      back();
      await quiet();
      expect(items(paper), ['Milk', '✓Eggs', 'Rice']);
      expect([for (final i in list.items) i.id], ['i1', 'i2', 'i3']);
    });

    test('what does not go on it goes back to where it was written', () async {
      final refused = <String>[];
      final paper = await open(list)
        ..onRefused = (why) => refused.add(why.code);
      ana.fails['note.add'] = const BackendError('too_much');
      paper.add(['Bread', 'Salt'], To.last);
      await quiet();
      expect(items(paper), ['Milk', 'Eggs', 'Rice']);
      expect(paper.adding, 'Bread\nSalt');
      expect(refused, ['too_much']);
    });

    test('what was being added outlives the page', () async {
      var paper = await open(list);
      ana.fails['note.add'] = offline;
      paper
        ..add(['Bread'], To.last)
        ..adding = 'Sal';
      await quiet(20);
      notes.stop();
      ana.fails.clear();
      paper = await open(list);
      await quiet(20);
      expect(
        [for (final i in list.items) i.text],
        ['Milk', 'Eggs', 'Rice', 'Bread'],
      );
      expect(paper.adding, 'Sal');
      expect(ana.count('note.add'), 2);
    });
  });

  test('an answer from before another does not undo it', () async {
    final list = all.list('ana', 'Groceries', ['Milk']);
    final paper = await open(list);
    final hold = ana.holds['note.get'] = Completer<void>();
    unawaited(paper.read());
    await quiet();
    ana.holds.clear();
    paper.tick({'i1'}, true);
    await quiet();
    hold.complete();
    await quiet();
    expect(items(paper), ['✓Milk']);
  });

  test('sharing is asked of the home, and is once', () async {
    final note = all.text('ana', 'Soup', '');
    final paper = await open(note);
    ana.loses['note.share'] = offline;
    await expectLater(paper.ask(Change.share('bo')), throwsA(offline));
    final first = ana.last('note.share')['id'];
    ana.loses.clear();
    await paper.ask(Change.share('bo'));
    expect(ana.last('note.share')['id'], first);
    expect(paper.view!.about.shared, ['bo']);
    await paper.ask(Change.unshare('bo'));
    await paper.ask(Change.share('bo'));
    expect(ana.last('note.share')['id'], isNot(first));
    expect(note.shared, {'bo'});
  });
}

/// A shell that says only later who is here, and has a dot stand in for them.
/// A device that takes its time to say what it keeps.
class _Slow implements Host {
  final store = <String, String>{};
  var known = Completer<void>();

  @override
  Future<String?> kept(String key) async {
    await known.future;
    return store[key];
  }

  @override
  Future<void> keep(String key, String? value) async =>
      value == null ? store.remove(key) : store[key] = value;

  @override
  dynamic noSuchMethod(Invocation asked) => super.noSuchMethod(asked);
}
