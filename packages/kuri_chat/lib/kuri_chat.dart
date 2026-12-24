/// Talk between a home's people and agents, as an app of whatever shell it is
/// listed in.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'src/api.dart' show chatContract;
import 'src/chat_page.dart';
import 'src/chats.dart';
import 'src/parts.dart' show previewOf;
import 'src/strings.dart';
import 'src/talk_view.dart' show AtNew;

export 'src/talk_view.dart' show AtNew;

/// Its places: `c/ID`, a conversation, and `with/DOT`, the direct one with
/// somebody, whose id is written as in an address.
const chatApp = KuriApp(
  id: 'chat',
  names: {'en': 'Chat', 'zh': '聊天'},
  icon: Icons.forum_outlined,
  contracts: {chatContract},
  small: true,
  start: _Chat.new,
);

/// [chatApp], where the shell has something to offer about messages the person
/// has not read: [atNew] stands on the line they begin at. What it calls, if it
/// calls anything, is in [contracts].
KuriApp chatWith({
  required AtNew Function(Shell shell) atNew,
  Set<String> contracts = const {},
}) => KuriApp(
  id: chatApp.id,
  names: chatApp.names,
  icon: chatApp.icon,
  contracts: {...chatApp.contracts, ...contracts},
  small: chatApp.small,
  start: (shell) => _Chat(shell, atNew(shell)),
);

class _Chat extends Running {
  _Chat(this._shell, [this._atNew]) {
    // From the start, and not once it is shown: whoever writes to the person
    // is told of meanwhile, in the language of the device until there is a
    // page that has one.
    final words = ChatStrings.forLocale(PlatformDispatcher.instance.locale);
    _chats
      ..preview = ((c, m) => previewOf(words, _chats.names, c, m))
      ..start();
  }

  final Shell _shell;
  final AtNew? _atNew;
  late final _chats = Chats(_shell);

  @override
  Widget page(BuildContext context) =>
      ChatPage(chats: _chats, who: _shell.who, atNew: _atNew);

  @override
  bool get loses => _chats.sending;

  @override
  Future<bool> settle() => _chats.settle();

  @override
  void stop() => _chats.stop();
}
