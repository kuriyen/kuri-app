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
import 'src/talk_view.dart' show AtNew, OfLink, WithMessage;

export 'src/chat_page.dart' show Among, AtTop;
export 'src/talk_view.dart'
    show AtNew, MeantMessage, MessageChoice, OfLink, WithMessage;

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

/// [chatApp], where the shell has something of its own to offer in a
/// conversation: [atNew] stands on the line where the messages begin that the
/// person has not read, [atTop] beside what the conversation is called, what
/// [withMessage] gives is in the menu of a message, and what [ofLink] gives for
/// an address stands under the message that has it.
/// What they call, if they call anything, is in [contracts].
KuriApp chatWith({
  AtNew Function(Shell shell)? atNew,
  AtTop Function(Shell shell)? atTop,
  WithMessage Function(Shell shell)? withMessage,
  OfLink Function(Shell shell)? ofLink,
  Set<String> contracts = const {},
}) => KuriApp(
  id: chatApp.id,
  names: chatApp.names,
  icon: chatApp.icon,
  contracts: {...chatApp.contracts, ...contracts},
  small: chatApp.small,
  start: (shell) => _Chat(
    shell,
    atNew: atNew?.call(shell),
    atTop: atTop?.call(shell),
    withMessage: withMessage?.call(shell),
    ofLink: ofLink?.call(shell),
  ),
);

class _Chat extends Running {
  _Chat(this._shell, {this.atNew, this.atTop, this.withMessage, this.ofLink}) {
    // From the start, and not once it is shown: whoever writes to the person
    // is told of meanwhile, in the language of the device until there is a
    // page that has one.
    final words = ChatStrings.forLocale(PlatformDispatcher.instance.locale);
    _chats
      ..preview = ((c, m) => previewOf(words, _chats.names, c, m))
      ..start();
  }

  final Shell _shell;
  final AtNew? atNew;
  final AtTop? atTop;
  final WithMessage? withMessage;
  final OfLink? ofLink;
  late final _chats = Chats(_shell);

  @override
  Widget page(BuildContext context) => ChatPage(
    chats: _chats,
    who: _shell.who,
    atNew: atNew,
    atTop: atTop,
    withMessage: withMessage,
    ofLink: ofLink,
  );

  @override
  bool get loses => _chats.sending;

  @override
  Future<bool> settle() => _chats.settle();

  @override
  void stop() => _chats.stop();
}
