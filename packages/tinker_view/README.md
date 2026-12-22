# tinker_view

The conversation with a home's assistant, Tinker, as one Flutter widget:
what it says and does, what it may not do without being allowed, and a field
to speak to it. The conversation itself is `docs/tinker.md`.

The widget opens no connection, no file and no page. The app that shows it
says where the conversation comes from, as a `TinkerSource` with the methods
of `docs/tinker.md`:

```dart
Scaffold(body: TinkerView(source: MySource(link)))
```

`follow` hands over each item as it was decoded, the map of one key. What a
newer assistant says and this widget does not know is passed over. A refusal
is a `TinkerFault` with the name the server gave it. Any other error is a link
that broke: the widget follows again, from where it was.

Where not to put it: in a page the assistant can change. Code it wrote could
press the buttons.

A person who has no Tinker here is offered to connect theirs, in place of the
field. They answer in the app of their account, and the widget finds out by
itself, also when the page was closed or asleep meanwhile. Where the home's
bridge links nobody, it only says that there is none.

What it takes care of:

- **An answer reaches the question the person saw.** It goes with the `log`
  the question came from. One that comes too late changes nothing, and the
  person is told so.
- **Nobody allows what they could not read.** A question that is cut, or
  longer than a glance, says so beside its buttons. Characters that hide
  something in a command are shown by their number. The buttons work only
  once the question was on the screen for a moment.
- **Nothing is said twice by itself.** When it is not certain that words
  arrived, the widget first looks for them in the conversation, and then leaves
  it to the person to send them again.
- **Nothing waits for a Tinker that was taken away.** The messages in the
  queue and the questions leave the screen; the other side dropped them.
- **What the assistant wrote is only text.** Nothing in it can be pressed,
  and a link shows its address.
- **A button that leads elsewhere says where.** The site stands above it, as
  the address will be opened and not as it is written.

```sh
flutter test
```
