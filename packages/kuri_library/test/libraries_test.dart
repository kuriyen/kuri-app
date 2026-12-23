// The owners' part of the contract: read from the service's own samples, and
// asked as they are written; and what is made of an answer that was lost.

import 'dart:async';
import 'dart:io';

import 'package:cbor/cbor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_library/src/libraries.dart';
import 'package:kuri_library/src/libraries_strings.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'fake_owners.dart';

Object? golden(String name) =>
    cbor.decode(File('test/golden/$name.cbor').readAsBytesSync()).toObject();

/// Answers each method with a sample, and keeps what it was asked.
class Golden extends FakeOwners {
  Golden(this.replies);
  final Map<String, String> replies;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    expect(contract, method == 'add_library' ? 'pub-setup/1' : 'pub-library/1');
    asked.add(method);
    this.args.add((args! as Map).cast());
    return switch (replies[method]) {
      final sample? => golden(sample),
      null => null,
    };
  }
}

void main() {
  for (final sample in ['rules.reply', 'later.rules.reply']) {
    test('$sample: who reads what, and what is kept from a minor', () async {
      final libraries = Libraries(Golden({'rules': sample}));
      await libraries.read();
      final now = libraries.now!;
      expect(
        [for (final l in now.libraries) (l.id, l.name, l.readers)],
        [
          (4294967297, 'Comics', Readers.adults),
          (3, 'New', Readers.nobody),
          (1, '書房', Readers.everyone),
        ],
      );
      expect((now.minorRating, now.minorUnrated), (3, false));
      expect(now.ratings.first, (rating: 2, title: 'Early Childhood'));
      expect(now.ratings, hasLength(4));
    });
  }

  test('one that is gone, and readers of a newer library', () async {
    var libraries = Libraries(Golden({'rules': 'rules.reply.gone'}));
    await libraries.read();
    expect(libraries.now!.named('Attic')!.gone, isTrue);
    libraries = Libraries(Golden({'rules': 'later.rules.reply.readers'}));
    await libraries.read();
    expect(libraries.now!.named('Comics')!.readers, Readers.other);
  });

  test('what is said is asked as the service reads it, and no more', () async {
    final home = Golden({
      'set_rules': 'set_rules.reply',
      'add_library': 'later.add_library.reply',
      'rules': 'rules.reply',
      'unrated': 'later.unrated.reply',
    });
    final libraries = Libraries(home);
    await libraries.open('書房', Readers.adults);
    expect(home.args.last, golden('set_rules.args.one'));
    final all = golden('set_rules.args')! as Map;
    await libraries.limit(8);
    expect(home.args.last, {'minor_age_rating': all['minor_age_rating']});
    await libraries.showUnrated(true);
    expect(home.args.last, {'minor_unrated': all['minor_unrated']});
    expect(await libraries.make('Novels', '/volume1/books/novels'), isTrue);
    expect(home.sent('add_library'), golden('add_library.args'));
    await libraries.rate(4294967297, 8);
    expect(home.args.last, golden('rate.args'));
    final (books, more) = await libraries.unrated(const []);
    expect(home.args.last.keys, (golden('unrated.args.page')! as Map).keys);
    expect(more, isFalse);
    expect(
      [for (final b in books) (b.id, b.name, b.library)],
      [(7, '史記', 1), (4294967297, 'Sandman', 1)],
    );
  });

  test('every refusal has words of its own', () {
    for (final words in [LibrariesStrings.en, LibrariesStrings.zh]) {
      for (final fault in (golden('faults')! as List).cast<Map>()) {
        final message = fault['message'] as String;
        final code = fault['code'] == 'app'
            ? message.split(':').first
            : fault['code'] as String;
        // Ours to mend, and nothing a person could do about it.
        if (code == 'bad_request') continue;
        expect(words.why(BackendError(code)), isNot(words.trouble));
      }
    }
  });

  group('an answer that is lost', () {
    late FakeOwners home;
    late Libraries libraries;
    setUp(() async {
      home = FakeOwners()..library('Comics');
      libraries = Libraries(home);
      await libraries.read();
    });

    test('is found again where what was said is so', () async {
      home.loses.add('set_rules');
      await libraries.open('Comics', Readers.everyone);
      expect(libraries.now!.named('Comics')!.readers, Readers.everyone);
    });

    test('of one that is gone: it is not spoken of any more', () async {
      home.library('Attic', gone: true);
      await libraries.read();
      home.loses.add('set_rules');
      await libraries.open('Attic', Readers.nobody);
      expect(libraries.now!.named('Attic'), isNull);
    });

    test('is none where it is not', () async {
      home.refuses['set_rules'] = lost;
      await expectLater(
        libraries.open('Comics', Readers.everyone),
        throwsA(isA<BackendError>()),
      );
      expect(libraries.now!.named('Comics')!.readers, Readers.adults);
    });

    test('of a library: it is there, or asked for once more', () async {
      home.loses.add('add_library');
      expect(await libraries.make('Novels', '/srv/novels'), isTrue);
      expect(libraries.making, isNull);

      home.refuses['add_library'] = const BackendError('unanswered');
      expect(await libraries.make('Maps', '/srv/maps'), isFalse);
      expect(libraries.making!.trouble!.code, 'unanswered');
      home.refuses.clear();
      expect(await libraries.make('Maps', '/srv/maps'), isTrue);
      expect(libraries.making, isNull);
    });

    test('of a library whose name was there before says nothing', () async {
      home.refuses['add_library'] = lost;
      expect(await libraries.make('Comics', '/srv/other'), isFalse);
      expect(libraries.making!.trouble, lost);
    });
  });

  test('what is changed is newer than an answer on its way', () async {
    final home = FakeOwners()..library('Comics');
    final libraries = Libraries(home);
    await libraries.read();
    final hold = Completer<void>();
    // It was answered before the change, and comes after it.
    final slow = _Slow(home, hold.future);
    final late = Libraries(slow);
    await late.read();
    slow.slow = true;
    final reading = late.read();
    await pumpEventQueue();
    await late.open('Comics', Readers.nobody);
    hold.complete();
    await reading;
    expect(late.now!.named('Comics')!.readers, Readers.nobody);
  });

  test(
    'nor does a reading that failed say more than a change after it',
    () async {
      final home = FakeOwners()..library('Comics');
      final libraries = Libraries(home);
      await libraries.read();
      final hold = Completer<void>();
      home
        ..holds['rules'] = hold.future
        ..refuses['rules'] = lost;
      final reading = libraries.read();
      await libraries.open('Comics', Readers.nobody);
      hold.complete();
      await reading;
      expect(libraries.trouble, isNull);
    },
  );

  test('one library at a time', () async {
    final home = FakeOwners();
    final hold = Completer<void>();
    home.holds['add_library'] = hold.future;
    final libraries = Libraries(home);
    final first = libraries.make('One', '/srv/one');
    expect(await libraries.make('Two', '/srv/two'), isFalse);
    libraries.forgetMaking();
    expect(libraries.making!.name, 'One');
    hold.complete();
    expect(await first, isTrue);
    expect(home.libraries.keys, ['One']);
  });

  group('the books nobody has rated', () {
    late FakeOwners home;
    late Libraries libraries;
    setUp(() {
      home = FakeOwners()..unrated(120);
      libraries = Libraries(home);
    });

    Future<List<Unrated>> all(List<Unrated> books, {int doubtful = 0}) async {
      var more = true;
      while (more) {
        (books, more) = await libraries.unrated(books, doubtful: doubtful);
      }
      return books;
    }

    test('are all seen though some leave the list meanwhile', () async {
      var (books, _) = await libraries.unrated(const []);
      expect(books, hasLength(50));
      for (final id in [3, 4, 5]) {
        await libraries.rate(id, 8);
      }
      books = [
        for (final b in books)
          if (!home.rated.containsKey(b.id)) b,
      ];
      books = await all(books);
      expect(books, hasLength(117));
      expect({for (final b in books) b.id}, hasLength(117));
    });

    test('nor is one missed where nobody knows if another left', () async {
      var (books, _) = await libraries.unrated(const []);
      home.loses.add('rate');
      await expectLater(libraries.rate(3, 8), throwsA(lost));
      books = await all(books, doubtful: 1);
      expect({for (final b in books) b.id}, contains(51));

      // It had not left: the page is one that was seen, and the next is asked.
      home = FakeOwners()..unrated(120);
      libraries = Libraries(home);
      (books, _) = await libraries.unrated(const []);
      (books, _) = await libraries.unrated(books, doubtful: 1);
      expect(books, hasLength(100));
    });
  });
}

/// Reads at once, and brings the answer to `rules` later.
class _Slow extends FakeOwners {
  _Slow(this.home, this.until);
  final FakeOwners home;
  final Future<void> until;
  bool slow = false;

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async {
    final answer = await home.call(contract, method, args);
    if (slow && method == 'rules') await until;
    return answer;
  }
}
