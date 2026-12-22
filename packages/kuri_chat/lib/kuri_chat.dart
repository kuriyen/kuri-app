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

class _Chat extends Running {
  _Chat(this._shell) {
    // From the start, and not once it is shown: whoever writes to the person
    // is told of meanwhile, in the language of the device until there is a
    // page that has one.
    final words = ChatStrings.forLocale(PlatformDispatcher.instance.locale);
    _chats
      ..preview = ((c, m) => previewOf(words, _chats.names, c, m))
      ..start();
  }

  final Shell _shell;
  late final _chats = Chats(_shell);

  @override
  Widget page(BuildContext context) => ChatPage(chats: _chats, who: _shell.who);

  @override
  bool get loses => _chats.sending;

  @override
  Future<bool> settle() => _chats.settle();

  @override
  void stop() => _chats.stop();
}
