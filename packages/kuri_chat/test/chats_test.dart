// The list and the conversations at work, against a made-up chat: nothing is
// missed between an answer and what is told, what is sent is said once and
// in order, and a person is told of what they do not see.

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_chat/src/blocks.dart';
import 'package:kuri_chat/src/chats.dart';
import 'package:kuri_chat/src/talk.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

import 'fake_chat.dart';

const offline = BackendError('unreachable', offline: true);

/// Ana's chat in a home where she speaks with Bo, and with all in a group.
class Home {
  Home({FakeChat? chat}) : chat = chat ?? FakeChat() {
    direct = this.chat.direct('ana', 'bo');
    group = this.chat.group('Trip', ['bo', 'ana', 'cy']);
  }

  final FakeChat chat;
  late final String direct;
  late final String group;
  late final FakeChatBackend ana = chat.at('ana');
  final host = FakeHost();

  late final Chats chats = Chats(
    Shell(who: FakeHousehold('ana'), backend: ana, host: host),
  );

  List<String> get titles => [
    for (final c in chats.conversations) chats.titleOf(c),
  ];

  Talk talk(String id) => chats.talk(chats[id]!);
}

/// Runs [body] with time in hand, on a home whose chat has begun.
void run(
  void Function(Home home, FakeAsync time) body, {
  void Function(Home home)? before,
}) => fakeAsync((time) {
  final home = Home();
  before?.call(home);
  home.chats.start();
  time.elapse(const Duration(milliseconds: 10));
  body(home, time);
  home.chats.stop();
  time.elapse(const Duration(minutes: 5));
  expect(time.pendingTimers, isEmpty, reason: 'stopped');
});

String text(Block b) => (b as Words).text;
List<String> said(Talk talk) => [
  for (final m in talk.messages)
    m.recalled ? '(recalled)' : m.blocks.map(text).join(),
];

void main() {
  group('the list', () {
    test('is the last active first, by who or what they are', () {
      run((home, time) {
        expect(home.chats.loaded, isTrue);
        home.titles;
        time.flushMicrotasks();
        expect(home.titles, ['Trip', 'Bo']);
        home.chat.say(home.direct, 'bo', 'hello');
        time.flushMicrotasks();
        expect(home.titles, ['Bo', 'Trip']);
        expect(home.chats.unread, 1);
        expect(home.host.count, 1);
        expect(home.ana.count('chat.list'), 1);
      });
    });

    test('comes a page at a time, each conversation once', () {
      run(
        before: (home) {
          home.chat.perPage = 2;
          for (var i = 0; i < 3; i++) {
            home.chat.group('G$i', ['ana', 'bo']);
          }
        },
        (home, time) {
          expect(home.titles, ['G2', 'G1']);
          expect(home.chats.hasMore, isTrue);
          // One from the next page is active before it is read.
          home.chat.say(home.direct, 'bo', 'hi');
          unawaited(home.chats.more());
          unawaited(home.chats.more());
          time.flushMicrotasks();
          unawaited(home.chats.more());
          time.flushMicrotasks();
          home.titles;
          time.flushMicrotasks();
          expect(home.chats.hasMore, isFalse);
          expect(home.titles, ['Bo', 'G2', 'G1', 'G0', 'Trip']);
          expect(home.ana.count('chat.list'), 3);
        },
      );
    });

    test('an answer older than what was told since does not undo it', () {
      run((home, time) {
        final held = home.ana.holds['chat.list'] = Completer();
        unawaited(home.chats.refresh());
        time.flushMicrotasks();
        home.chat.say(home.direct, 'bo', 'later');
        home.chat.leave(home.group, 'ana');
        time.flushMicrotasks();
        held.complete();
        time.flushMicrotasks();
        expect(home.chats[home.direct]!.unread, 1);
        expect(home.chats[home.group], isNull, reason: 'left meanwhile');
      });
    });

    test('says what is wrong when nothing answers, and goes on when it '
        'does', () {
      run(
        before: (home) {
          home.ana
            ..ready = false
            ..fails['chat.list'] = offline;
        },
        (home, time) {
          expect(home.chats.trouble, isNull, reason: 'not yet');
          time.elapse(const Duration(seconds: 5));
          expect(home.chats.trouble, offline);
          home.ana.fails.clear();
          time.elapse(const Duration(seconds: 5));
          expect(home.chats.trouble, isNull);
          expect(home.chats.loaded, isTrue);
        },
      );
    });

    test('stops where asking again is no use, until the person looks', () {
      run((home, time) {
        home.ana.end('too_many_streams');
        time.elapse(const Duration(minutes: 5));
        expect(home.chats.trouble!.code, 'too_many_streams');
        expect(home.ana.count('chat.follow'), 1);
        home.chats.look();
        time.flushMicrotasks();
        expect(home.chats.trouble, isNull);
        expect(home.ana.following, 1);
        home.chats.look();
        time.flushMicrotasks();
        expect(home.ana.count('chat.follow'), 2, reason: 'it follows already');
      });
    });

    test('reads everything again when what it had may never have been', () {
      run((home, time) {
        home.chat.say(home.direct, 'bo', 'never was');
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        expect(said(talk), ['never was']);
        home.chat.conversations[home.direct]!
          ..messages.clear()
          ..log.clear();
        home.chat.say(home.direct, 'bo', 'is');
        home.chat.conversations.remove(home.group);
        home.ana.end('resume_expired');
        time.elapse(const Duration(seconds: 1));
        expect(home.chats.trouble, isNull);
        expect(home.chats.conversations.map((c) => c.id), [home.direct]);
        expect(said(talk), ['is']);
        expect(home.ana.following, 1);

        // Once more with nothing told since, it is not asked at once.
        home.ana.end('resume_expired');
        time.elapse(const Duration(milliseconds: 900));
        expect(home.ana.following, 0);
        time.elapse(const Duration(milliseconds: 200));
        expect(home.ana.following, 1);
      });
    });
  });

  group('what the person does not see', () {
    test('is told of once, by who said it, and taken back when read', () {
      run((home, time) {
        home.host.seen.value = false;
        home.chats.preview = (c, m) => inOneLine(m.blocks, (_) => '');
        home.chat.say(home.direct, 'bo', 'dinner?');
        time.flushMicrotasks();
        final notice = home.host.notices[home.direct]!;
        expect((notice.title, notice.body), ('Bo', 'dinner?'));
        expect(notice.place, 'c/${home.direct}');

        home.host.notices.clear();
        home.chat.tell(home.direct);
        home.chat.react(
          home.direct,
          'bo',
          home.chats[home.direct]!.last!.id,
          '👍',
        );
        time.flushMicrotasks();
        expect(home.host.notices, isEmpty, reason: 'nothing more was said');

        home.chat.say(home.group, 'cy', 'when?');
        time.flushMicrotasks();
        expect(home.host.notices.keys, [home.group]);
        // Read on another device.
        home.chat.conversations[home.group]!.read['ana'] = 1;
        home.chat.tell(home.group);
        time.flushMicrotasks();
        expect(home.host.notices, isEmpty);
        expect(home.host.count, 1, reason: 'Bo\'s still waits');
      });
    });

    test('is not told of one\'s own words, nor of what was there before', () {
      run(before: (home) => home.chat.say(home.direct, 'bo', 'yesterday'), (
        home,
        time,
      ) {
        home.host.seen.value = false;
        home.chat
          ..say(home.group, 'ana', 'from another device')
          // Bo's words and their own answer to them, told of as one.
          ..tells = false
          ..say(home.direct, 'bo', 'and?')
          ..tells = true
          ..say(home.direct, 'ana', 'answered there');
        time.flushMicrotasks();
        expect(home.host.notices, isEmpty);
        expect(home.chats.unread, 2);
      });
    });
  });

  group('a conversation', () {
    test('reads its newest, and those before as they are asked for', () {
      run(
        before: (home) {
          home.chat.perPage = 2;
          for (var i = 0; i < 5; i++) {
            home.chat.say(home.direct, 'bo', '$i');
          }
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          expect(said(talk), ['3', '4']);
          for (var i = 0; i < 4; i++) {
            unawaited(talk.older());
            unawaited(talk.older());
            time.flushMicrotasks();
          }
          expect(said(talk), ['0', '1', '2', '3', '4']);
          expect(talk.fromStart, isTrue);
          expect(home.ana.count('chat.messages'), 4);
        },
      );
    });

    test('asks for none before a page that says there are none', () {
      run(
        before: (home) {
          home.chat
            ..perPage = 2
            ..namesStart = true;
          for (var i = 0; i < 3; i++) {
            home.chat.say(home.direct, 'bo', '$i');
          }
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          for (var i = 0; i < 3; i++) {
            unawaited(talk.older());
            time.flushMicrotasks();
          }
          expect(said(talk), ['0', '1', '2']);
          expect(talk.fromStart, isTrue);
          expect(home.ana.count('chat.messages'), 2);

          final short = home.talk(home.group)..opened();
          time.flushMicrotasks();
          expect(short.fromStart, isTrue);
        },
      );
    });

    test('misses nothing said while its messages were on their way', () {
      run(before: (home) => home.chat.say(home.direct, 'bo', 'one'), (
        home,
        time,
      ) {
        final held = home.ana.holds['chat.messages'] = Completer();
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        home.chat.say(home.direct, 'bo', 'two');
        time.flushMicrotasks();
        held.complete();
        time.flushMicrotasks();
        expect(said(talk), ['one', 'two']);
      });
    });

    test('follows what changes, past one answer\'s worth', () {
      run(before: (home) => home.chat.say(home.direct, 'bo', 'a'), (
        home,
        time,
      ) {
        home.chat.perPage = 2;
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        final first = talk.messages.single.id;
        home.chat.tells = false;
        for (final t in ['b', 'c', 'd', 'e']) {
          home.chat.say(home.direct, 'bo', t);
        }
        home.chat
          ..edit(home.direct, first, 'A')
          ..react(home.direct, 'bo', first, '👍')
          ..tells = true
          ..tell(home.direct);
        time.flushMicrotasks();
        expect(said(talk), ['A', 'b', 'c', 'd', 'e']);
        expect(talk.messages.first.edited, isTrue);
        expect(talk.messages.first.reactions.single.emoji, '👍');
        final asked = home.ana.count('chat.changes');
        home.chat.tell(home.direct);
        time.flushMicrotasks();
        expect(home.ana.count('chat.changes'), asked, reason: 'told again');
      });
    });

    test('leaves a message that is not here for when it is', () {
      run(
        before: (home) {
          home.chat.perPage = 2;
          home.chat.say(home.direct, 'bo', 'old', id: 'old');
          home.chat.say(home.direct, 'bo', 'b');
          home.chat.say(home.direct, 'bo', 'c');
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          home.chat.edit(home.direct, 'old', 'OLD');
          time.flushMicrotasks();
          expect(said(talk), ['b', 'c']);
          unawaited(talk.older());
          time.flushMicrotasks();
          expect(said(talk), ['OLD', 'b', 'c']);
        },
      );
    });

    test('goes on asking for what changed when no answer comes', () {
      run((home, time) {
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        home.ana.fails['chat.changes'] = offline;
        home.chat.say(home.direct, 'bo', 'hi');
        time.elapse(const Duration(seconds: 4));
        expect(said(talk), isEmpty);
        home.ana.fails.clear();
        time.elapse(const Duration(seconds: 10));
        expect(said(talk), ['hi']);
      });
    });

    test('finds one that is on its way, and says so where it cannot', () {
      run(before: (home) => home.chat.say(home.direct, 'bo', 'a'), (
        home,
        time,
      ) {
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        final hold = home.ana.holds['chat.changes'] = Completer();
        home.chat.say(home.direct, 'bo', 'new', id: 'new');
        time.elapse(const Duration(milliseconds: 50));
        bool? found;
        talk.reach('new', wanted: () => true).then((v) => found = v);
        time.elapse(const Duration(milliseconds: 500));
        expect(found, isNull);
        home.ana.holds.clear();
        hold.complete();
        time.elapse(const Duration(milliseconds: 500));
        expect(found, isTrue);

        // Another is, and the home does not answer any more.
        home.ana.fails['chat.changes'] = offline;
        home.chat.say(home.direct, 'bo', 'newer', id: 'newer');
        Object? unheard;
        talk
            .reach('newer', wanted: () => true)
            .then<void>((_) {}, onError: (Object e) => unheard = e);
        time.elapse(const Duration(milliseconds: 500));
        expect(unheard, isNull);
        time.elapse(const Duration(seconds: 10));
        expect(unheard, isA<BackendError>());
        home.ana.fails.clear();
        time.elapse(const Duration(seconds: 30));

        // Read anew, and the home does not answer.
        Object? why;
        home.ana.fails['chat.messages'] = offline;
        talk.forget();
        talk
            .reach('gone', wanted: () => true)
            .then<void>((_) {}, onError: (Object e) => why = e);
        time.elapse(const Duration(seconds: 1));
        expect(why, isA<BackendError>());
      });
    });

    test('is at an end where a service has no more and does not say so', () {
      run(
        before: (home) {
          home.chat.endless = true;
          home.chat.say(home.direct, 'bo', 'a');
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          bool? found;
          talk.reach('nobody', wanted: () => true).then((v) => found = v);
          time.elapse(const Duration(seconds: 1));
          expect(found, isFalse);
          expect(home.ana.count('chat.messages'), 2);
        },
      );
    });

    test('does not mind an answer from before all was forgotten', () {
      run(
        before: (home) {
          home.chat.perPage = 2;
          home.chat.say(home.direct, 'bo', 'old', id: 'old');
          home.chat.say(home.direct, 'bo', 'b');
          home.chat.say(home.direct, 'bo', 'c');
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          final hold = home.ana.holds['chat.messages'] = Completer();
          Object? found;
          talk
              .reach('old', wanted: () => true)
              .then<void>((v) => found = v, onError: (Object e) => found = e);
          time.flushMicrotasks();
          home.ana.holds.clear();
          talk.forget();
          time.flushMicrotasks();
          hold.completeError(const BackendError('bad_request'));
          time.elapse(const Duration(seconds: 1));
          expect(found, isTrue);
        },
      );
    });

    test('knows what is new where one leaves and comes back too soon', () {
      run(
        before: (home) {
          home.chat.say(home.direct, 'bo', 'read');
          home.chat.conversations[home.direct]!.read['ana'] = 1;
          home.chat.say(home.direct, 'bo', 'new', id: 'new');
        },
        (home, time) {
          final hold = home.ana.holds['chat.messages'] = Completer();
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          talk
            ..closed()
            ..opened();
          home.ana.holds.clear();
          hold.complete();
          time.flushMicrotasks();
          expect((talk.firstUnread, talk.fresh), ('new', 1));
        },
      );
    });

    test('says where the person had read to, and that they read on', () {
      run(
        before: (home) {
          home.chat.say(home.direct, 'bo', 'read');
          home.chat.conversations[home.direct]!.read['ana'] = 1;
          home.chat.say(home.direct, 'bo', 'new', id: 'new');
          home.chat.say(home.direct, 'bo', 'newer', id: 'newer');
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          expect((talk.firstUnread, talk.fresh), ('new', 2));
          expect(home.ana.count('chat.read'), 0, reason: 'nobody looked');
          unawaited(talk.look());
          unawaited(talk.look());
          time.flushMicrotasks();
          expect(home.ana.last('chat.read')['message'], 'newer');
          expect(home.ana.count('chat.read'), 1);
          expect(home.chats.unread, 0);
          expect(talk.firstUnread, 'new', reason: 'as long as it is open');
          unawaited(talk.look());
          time.flushMicrotasks();
          expect(home.ana.count('chat.read'), 1);
          home.chat.say(home.direct, 'ana', 'mine');
          home.chat.say(home.direct, 'bo', 'more');
          time.flushMicrotasks();
          expect(talk.fresh, 3, reason: 'and what is said since');
        },
      );
    });

    test('counts as new what is still on its way when it is opened', () {
      run(
        before: (home) {
          home.chat.say(home.direct, 'bo', 'read');
          home.chat.conversations[home.direct]!.read['ana'] = 1;
        },
        (home, time) {
          final talk = home.talk(home.direct)..opened();
          time.flushMicrotasks();
          expect((talk.firstUnread, talk.fresh), (null, 0));
          talk.closed();
          final hold = home.ana.holds['chat.changes'] = Completer();
          home.chat.say(home.direct, 'bo', 'new', id: 'new');
          time.elapse(const Duration(milliseconds: 50));
          talk.opened();
          unawaited(talk.look());
          expect((talk.firstUnread, talk.fresh), (null, 0));
          home.ana.holds.clear();
          hold.complete();
          time.flushMicrotasks();
          expect((talk.firstUnread, talk.fresh), ('new', 1));
          expect(home.ana.count('chat.read'), 0, reason: 'only seen now');
          unawaited(talk.look());
          time.flushMicrotasks();
          expect(home.ana.last('chat.read')['message'], 'new');
          home.chat.say(home.direct, 'bo', 'newer');
          time.flushMicrotasks();
          expect(talk.fresh, 2);
        },
      );
    });
  });

  group('what the person writes', () {
    test('is said in order, once, though no answer comes', () {
      run((home, time) {
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        // The home hears it, and neither its answer nor the news comes.
        final lost = home.ana.holds['chat.say'] = Completer();
        home.ana.fails['chat.changes'] = offline;
        talk
          ..say(const [Words('one')])
          ..say(const [Words('two')]);
        time.flushMicrotasks();
        lost.completeError(offline);
        home.ana.holds.clear();
        time.elapse(const Duration(seconds: 5));
        home.ana.fails.clear();
        time.elapse(const Duration(seconds: 10));
        expect(said(talk), ['one', 'two']);
        expect(talk.unsent, isEmpty);
        expect(home.ana.count('chat.say'), 3);
        expect(home.chat.conversations[home.direct]!.messages, hasLength(2));
      });
    });

    test('is kept here when the home will not have it, and the next goes '
        'on', () {
      run((home, time) {
        final talk = home.talk(home.direct)..opened();
        home.ana.fails['chat.say'] = const BackendError('bad_content');
        talk.say(const [Words('one')]);
        time.flushMicrotasks();
        home.ana.fails.clear();
        talk.say(const [Words('two')]);
        time.elapse(const Duration(minutes: 1));
        expect(said(talk), ['two']);
        expect(talk.unsent.single.failed!.code, 'bad_content');
        expect(home.chats.sending, isTrue);
        talk.sendAgain(talk.unsent.single);
        time.flushMicrotasks();
        expect(said(talk), ['two', 'one']);
        expect(home.chats.sending, isFalse);
      });
    });

    test('is one message, whether its answer or the news of it is first', () {
      run((home, time) {
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        final held = home.ana.holds['chat.say'] = Completer();
        talk.say(const [Words('hi')]);
        time.flushMicrotasks();
        expect(said(talk), ['hi'], reason: 'told of it');
        expect(talk.unsent, isEmpty);
        home.chat.react(home.direct, 'bo', talk.messages.single.id, '👍');
        time.flushMicrotasks();
        held.complete();
        time.flushMicrotasks();
        expect(said(talk), ['hi']);
        expect(
          talk.messages.single.reactions,
          hasLength(1),
          reason: 'the answer is older',
        );
      });
    });

    test('is changed, taken back and reacted to', () {
      run((home, time) {
        home.chat.say(home.direct, 'ana', 'teh', id: 'x');
        final talk = home.talk(home.direct)..opened();
        time.flushMicrotasks();
        unawaited(talk.edit(talk.messages.single, const [Words('the')]));
        time.flushMicrotasks();
        expect(said(talk), ['the']);
        unawaited(talk.react(talk.messages.single, '👍', on: true));
        time.flushMicrotasks();
        expect(talk.messages.single.reactions.single.mine, isTrue);
        unawaited(talk.recall(talk.messages.single));
        time.flushMicrotasks();
        expect(said(talk), ['(recalled)']);
      });
    });

    test('is waited for before the app is stopped', () {
      run((home, time) {
        final talk = home.talk(home.direct)..opened();
        home.ana.fails['chat.say'] = offline;
        talk.say(const [Words('hi')]);
        time.flushMicrotasks();
        bool? may;
        unawaited(home.chats.settle().then((v) => may = v));
        time.elapse(const Duration(seconds: 2));
        expect(may, isNull);
        home.ana.fails.clear();
        time.elapse(const Duration(seconds: 3));
        expect(may, isTrue);

        home.ana.fails['chat.say'] = offline;
        talk.say(const [Words('lost')]);
        may = null;
        unawaited(home.chats.settle().then((v) => may = v));
        time.elapse(const Duration(seconds: 6));
        expect(may, isFalse);
      });
    });
  });

  group('what was being written', () {
    test('is kept on the device once it rests, with whom it calls', () {
      run((home, time) {
        final (chats, host) = (home.chats, home.host);
        chats.setDraft('a', const Draft('hi @Bo', [(name: 'Bo', dot: 'bo')]));
        expect(host.store, isEmpty);
        expect(chats.hasDraft('a'), isTrue);
        time.elapse(const Duration(seconds: 1));
        final kept = Draft.read(host.store['draft/a']);
        expect(kept.text, 'hi @Bo');
        expect(kept.called, [(name: 'Bo', dot: 'bo')]);

        chats.setDraft('a', Draft.none);
        unawaited(chats.settle());
        time.flushMicrotasks();
        expect(host.store, isEmpty, reason: 'at once when it is to stop');
      });
    });

    test('is nothing where what was kept is not one', () {
      for (final bad in [
        null,
        '',
        'text',
        '[]',
        '{"text":1}',
        '{"text":"a"}',
      ]) {
        expect(Draft.read(bad).isEmpty, isTrue, reason: '$bad');
      }
    });
  });

  test('one who leaves a group has it no more', () {
    run((home, time) {
      final talk = home.talk(home.group)..opened();
      time.flushMicrotasks();
      unawaited(talk.remove(['ana']));
      time.flushMicrotasks();
      expect(home.chats[home.group], isNull);
      expect(talk.gone, isTrue);
    });
  });
}
