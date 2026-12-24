# kuri_frame

The shell of these pages: apps as tabs, beside the page or under it, each at an
address of its own that outlives a reload. `packages/kuri_shell` says what a
shell and its apps owe each other; this is one that keeps to it.

It knows nothing of a home, a pairing or an account's kind. Whoever mounts it
gives it these, so a page of another service can have the same shell:

```dart
final device = thisDevice();
HomeShell(
  apps: const [libraryApp, chatApp],   // the tabs, in their order
  who: who,                            // a kuri_shell Who: starts and stops them
  backend: (me) => ...,                // a kuri_shell Backend, for all of theirs
  device: device,                      // the browser, or a MemoryDevice in a test
  trail: trailOf(apps, device, start: 'library'),
  settings: (context) => ...,          // the page's own part, if it has one
)
```

`thisDevice(paths: true)` puts the place in the address's path, for a page whose
server answers `/chat/c/…` with it. A `ShellExit` says which apps would lose
something if the person went now, and has them save it first.

- `lib/src/shell.dart`: the tabs, and the `Host` each app has. Under a narrow
  page there are as many tabs as have room; the others are behind the last,
  "More", which counts what waits in them.
- `lib/src/trail.dart`: where the person is, and the browser's history under
  it: `#/APP/PLACE`, or `/APP/PLACE`.
- `lib/src/device.dart`, `device_web.dart`: what it needs of a browser: files
  in and out, texts kept, links, and a word before the page closes.

```sh
flutter test
```
