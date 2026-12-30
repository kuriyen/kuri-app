# kuri_chat

Talk between a home's people and their agents: conversations with one or in a
group, answers, reactions, what was said changed or taken back, and what has
not been read.

It is an app of whatever shell lists it (`chatApp`), and calls one contract,
`chat/1`, which [kuri-dot](https://github.com/kuriyen/kuri-dot) keeps. Who the
people are, and whom one may reach, it asks of the shell and not of the
service.

It follows what happens from when the shell starts it, before its page is
shown: whoever is written to is told of it wherever in the shell they are.

A shell that has something to offer about messages not read yet puts it on the
line they begin at, what is about a conversation beside its name, what may be
done with a message in its menu, and what it has to show of an address under
the message that has it:
`chatWith(atNew: …, atTop: …, withMessage: …, ofLink: …)` is `chatApp` with
those.

- `lib/src/api.dart`: the contract's calls and answers.
- `lib/src/blocks.dart`: what a message says, from what a person types and
  back. Someone is called only when they were picked from a list; the same
  letters typed are letters.
- `lib/src/chats.dart`: the conversations as they change, what to tell the
  person of, and what they were writing, kept on the device.
- `lib/src/talk.dart`: one conversation: its messages, what is missed between
  an answer and the news of it, and what is on its way out. A message has its
  id before it is sent, so that one sent twice is said once.
- `lib/src/chat_page.dart`, `lib/src/talk_view.dart`,
  `lib/src/composer.dart`, `lib/src/people.dart`: the screens.
- `lib/src/strings.dart`: every word on them, in English and Chinese.

Some rules of the screens:

- A place names a conversation (`c/ID`), one message of it
  (`c/ID/m/MESSAGE`), or whom to talk to (`with/DOT`). A message named so is
  read back to, however old it is, and is brought before the person. A place
  begins nothing: a conversation with someone is begun by the first
  word the person sends them.
- What is said while the person reads further up waits below, so that what
  they read does not move. It counts as read once they have it before them.
- A link with words of its own says where it leads, and only `http`, `https`
  and `mailto` are links.
- A kind of block that this version does not know is said to be one, and a
  message that has it cannot be changed here.

`test/fake_chat.dart` is a home's chat made up for the tests, with the
service's rules that the page leans on, for any number of people.
