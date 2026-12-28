# kuri_shell

An app here is a package that exports one `KuriApp`: its name, its icon, the
contracts it calls, and how to start it. A shell has a list of them. Adding
an app is adding a line to that list.

```dart
final notes = KuriApp(
  id: 'notes',
  names: {'en': 'Notes'},
  icon: Icons.notes,
  contracts: {'notes/1'},
  start: (shell) => Notes(shell),
);
```

What the shell gives an app when it starts it:

- `Who`: whose account this is, what they may do, and how to name others.
- `Backend`: its service, by contract and method. The shell picks the
  transport; the app sees values, events and files.
- `Host`: its place in the address, the other apps, its window, notices, and
  files in and out.

A shell that can say more of someone than their name puts a `WhoIs` over its
apps, and over its navigator: what is opened over a page is beside that, not in
it. A name or a sign in an app is a `Someone`, which can be pressed there, and
is no more than a name where the shell cannot.

The app shows whatever its place says, so the same package runs as a tab, in
a window, or as a program by itself. One that may do what the shell's program
must not is no `KuriApp` but an `Elsewhere`: the shell only opens it.

What an app has to keep to:

- **It starts afresh for each account** and is stopped when that account goes.
  A dot that only stood in (`Dot.standsIn`) is not another account than the
  one named after it.
- **A place only points.** Never say, fill in or answer anything because of
  one: it may come from a program that others have changed. The shell gives a
  place to a program elsewhere behind `#/`, and that program reads nothing
  else of its address as one.
- **The end of a stream is no proof that all of it came.** Count a file's
  bytes, and take a thing as done only when an event says so.
- **It never sees the transport**: no `kuri_link`, no `kuri_home`, no HTTP,
  and nothing of the browser's. `tools/check-apps.sh` checks that.

`package:kuri_shell/testing.dart` has a `FakeWho`, a `FakeBackend` and a
`FakeHost` for an app's own tests.

An app's `example/main.dart` is the app as a program by itself, in `Alone`, the
least shell there is: `tools/build-alone.sh PACKAGE` builds it for a browser. A
test runs it, so that a package cannot come to need the program that lists it.

```sh
flutter test
```
