// The list the shell is given, and what may be in it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_calendar/kuri_calendar.dart';
import 'package:kuri_chat/kuri_chat.dart';
import 'package:kuri_drive/kuri_drive.dart';
import 'package:kuri_home/backend.dart';
import 'package:kuri_library/kuri_library.dart';
import 'package:kuri_notes/kuri_notes.dart';
import 'package:kuri_pub_app/apps.dart';
import 'package:kuri_pub_app/front.dart';
import 'package:kuri_pub_app/patch.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';
import 'package:kuri_look/kai.dart';

/// The services an app of this page may call. A change to the page is code
/// that the home's assistant may have written, so none is here that acts for
/// an owner, speaks to an assistant, or says what the page is to become: those
/// are another program's, and what pairs this page leaves them out.
const _services = {
  'pub',
  'pub-library',
  'chat',
  'calendar',
  'note',
  'pub-drive',
};

const _packages = [libraryApp, chatApp, calendarApp, notesApp, driveApp];

void main() {
  final apps = homeApps(
    Front(),
    packages: _packages,
    shelf: () => throw StateError('not shown'),
    hooks: PatchHooks(openLink: (_) {}, pickArchive: () async => null),
  );

  test('no app calls a service that is not this page\'s to call', () {
    for (final app in apps.whereType<KuriApp>()) {
      expect(app.services.difference(_services), isEmpty, reason: app.id);
    }
  });

  for (final app in _packages) {
    testWidgets('${app.id} asks for nothing that this page cannot carry', (
      tester,
    ) async {
      // A home that never answers: which streams there are is known here.
      final backend = LinkBackend((_) => Completer<Never>().future);
      final running = app.start(
        Shell(
          who: FakeWho(const Dot(id: 'ana', name: 'Ana')),
          backend: backend,
          host: FakeHost(),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: running.page)),
        ),
      );
      await tester.pump(const Duration(seconds: 10));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      running.stop();
      await tester.pump(const Duration(minutes: 1));
    });
  }

  test('what is written on gold can be read, light and dark', () {
    double contrast(Color a, Color b) {
      final [low, high] = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (high + 0.05) / (low + 0.05);
    }

    for (final MapEntry(key: name, value: theme) in {
      'light': wabLight,
      'dark': wabDark,
    }.entries) {
      final colors = theme.colorScheme;
      expect(
        contrast(colors.primary, colors.onPrimary),
        greaterThanOrEqualTo(4.5),
        reason: name,
      );
    }
  });

  test('each has an id of its own, a name, and contracts with a version', () {
    expect(apps.map((a) => a.id).toSet(), hasLength(apps.length));
    for (final app in apps) {
      expect(app.id, matches(RegExp(r'^[a-z][a-z0-9-]*$')));
      expect(app.names['en'], isNotEmpty);
    }
    for (final app in apps.whereType<KuriApp>()) {
      expect(app.contracts, everyElement(matches(RegExp(r'^[a-z-]+/[0-9]+$'))));
      expect(
        app.outside.map((o) => Uri.parse(o).origin),
        app.outside,
        reason: 'origins, and no more than that',
      );
    }
  });
}
