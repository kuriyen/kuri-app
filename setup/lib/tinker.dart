// The person's conversation with their assistant, through the home's bridge:
// the methods of app `pub-tinker` (docs/tinker.md), as the widget that shows
// it asks for them. They are here and not in the package this page
// shares: the home's other page is what the assistant changes, and code it
// wrote is not to speak to it.

import 'dart:async';

import 'package:kuri_home/home_app.dart';
import 'package:kuri_link/kuri_link.dart';
import 'package:tinker_view/tinker_view.dart';

import 'items.dart';
import 'words.dart';

/// Kuri Link's name for the bridge (`kuri_pub::tinker::APP`).
const tinkerApp = 'pub-tinker';

class HomeTinker implements TinkerSource {
  /// Reaches the bridge at the first request, and again at the next if
  /// that failed.
  HomeTinker(Future<LinkClient> Function() reach, {this.onEnded}) {
    _app = HomeApp.reaching(() async {
      try {
        return await reach();
      } catch (_) {
        throw TinkerFault.unreachable;
      }
    });
  }

  late final HomeApp _app;

  /// Called when the assistant is done with something, as it happens and not
  /// for what is told again: there may be a candidate now.
  final void Function()? onEnded;

  /// A refusal by the name the widget knows it by. What else went wrong is
  /// passed on as it is, a link that broke.
  Future<T> _told<T>(Future<T> asked) async {
    try {
      return await asked;
    } on DepotFault catch (e) {
      throw TinkerFault(e.code, e.detail);
    } on LinkError catch (e) {
      // The gateway refuses what the pairing does not include.
      if (isRefusal(e)) throw TinkerFault('read_only', e.message);
      if (e.fault == FaultCode.methodNotFound) throw TinkerFault.unknownHere;
      // Nothing serves the bridge's name now.
      if (e.fault == FaultCode.unavailable) throw TinkerFault.unreachable;
      rethrow;
    }
  }

  @override
  Stream<Map<String, Object?>> follow({String? log, int? since}) {
    LinkStream? stream;
    var cancelled = false;
    void free() {
      stream?.dispose();
      stream = null;
    }

    late final StreamController<Map<String, Object?>> out;
    Future<void> read() async {
      try {
        final opened = await _told(
          _app.open('follow', {'log': log, 'since': since}),
        );
        if (cancelled) {
          opened.dispose();
          return;
        }
        stream = opened;
        final reader = ItemReader();
        // What is up to here was already so when this was opened.
        var known = since;
        while (true) {
          final bytes = await opened.read(max: maxItem);
          if (cancelled) return;
          if (bytes.isEmpty) break;
          for (final item in reader.add(bytes)) {
            out.add(item);
            switch (item) {
              case {'welcome': {'last': final int last}}:
                known ??= last;
              case {'event': {'kind': 'ended', 'n': final int n}}
                  when n > (known ?? n):
                onEnded?.call();
            }
          }
        }
        if (reader.midItem) {
          throw const FormatException('the bridge stopped within an item');
        }
      } catch (e, at) {
        if (!cancelled) out.addError(e, at);
      } finally {
        free();
        if (!cancelled) unawaited(out.close());
      }
    }

    out = StreamController(
      onListen: () => unawaited(read()),
      onCancel: () {
        cancelled = true;
        free();
      },
    );
    return out.stream;
  }

  @override
  Future<String> say(String text, {required String log}) async {
    final r = await _told(_app.call('say', {'log': log, 'text': text}));
    return (r as Map)['message'] as String;
  }

  @override
  Future<void> answer({
    required String log,
    required String question,
    required bool allow,
  }) => _told(
    _app.call('answer', {'log': log, 'question': question, 'allow': allow}),
  );

  @override
  Future<void> stop({required String log, required String turn}) =>
      _told(_app.call('stop', {'log': log, 'turn': turn}));

  Future<Map<Object?, Object?>> _linking(String method) async =>
      await _told(_app.call(method, const {})) as Map<Object?, Object?>;

  @override
  Future<Map<Object?, Object?>> link() => _linking('link');

  @override
  Future<Map<Object?, Object?>> linking() => _linking('linking');

  @override
  Future<Map<Object?, Object?>> stopLinking() => _linking('stop_linking');
}
