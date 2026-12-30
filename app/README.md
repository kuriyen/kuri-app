# The home's page

A Flutter app that shows the home's apps in one page: its library, its chat,
its mods, and its depot, from which versions or a list are delivered to the
share where a PC's mod manager reads them. It builds for the web first; the
same code is meant for the other platforms Flutter builds for, each loading
`crates/kuri-pub-ffi` as its native library.

A page cannot send UDP, so it reaches the home only through its relay.
It pairs with a **browser ticket** from the home's gateway (one with a
temporary key the relay carries while the ticket is live), then binds its node
to the relay. Pair first, then connect: a relay that carries only paired keys
refuses a node bound to it earlier. The ticket travels after the `#` of the
page's address, which a browser never sends to the page's server, and the page
removes it from the address bar and the history as soon as it has read it.

A page that should only browse, such as a candidate being looked at
(docs/preview.md), pairs with a ticket limited to the contract's read-only
methods (§3). With the gateway of Kuri Link 0.7 or later:

```sh
kuri-link-gateway pair browser --role preview --app pub/kinds --app pub/list --app pub/versions \
  --app pub/manifest --app pub/has --app pub/get
```

**A change to this page is asked for on the home's setup page**, never here:
this page is what a change changes, so nothing in it may speak for its person
(docs/setup.md, "The setup page"). When the page's server says what app the
page is and where the setup page is, **Ask for a change**, beside the tabs and
in Settings, opens the setup page for this app. The server answers `/.kuri/app.json` with
`{"kind": …, "name": …, "channel": …, "setup": "https://…"}`: the name the
depot keeps the page under, the channel the server serves, and the setup
page's address, which has a host name of its own. The server serves this file
itself, outside the version's files, so no version can change what it claims.
Without the file, without `setup` in it, or with a setup page on this page's
own host, there is no such button.

The page keeps its key and the home's address in the origin's local storage
(through `shared_preferences`), so a reload reconnects without a ticket;
clearing the site's data means pairing again. A link for another home than the
page's is not redeemed until the person has said so: the page shows the first
digits of both homes' ids, and staying is the first choice.

What this page shares with the setup page is in packages beside it:
`packages/kuri_home` pairs, keeps the connection and speaks to the home's
services, `packages/pub_shelf` is the patch tab (below), and
`packages/kuri_look` is the theme and its fonts. The depot is spoken to in CBOR
from Dart (`packages/kuri_home/lib/depot.dart`), as
[the contract](https://github.com/kuriyen/kuri-pub/blob/main/docs/contract.md) writes it down: Kuri Link's Dart package
carries the calls, and its bindings are the only generated API the library
can hold.

Needs Kuri Link 0.4.0: browser tickets, and the Dart bindings built for the
web.

## The shell

Once paired, the page is a shell (`packages/kuri_frame`) around the home's
apps, each a tab: Library, Chat, Calendar, Notes, Drive, Patch, Depot, then
Settings. The list is `lib/apps.dart`, and adding an app is adding an entry to
it. What the shell and an app owe each other is
[kuri_shell's](../packages/kuri_shell/README.md) to say; an app never names
the shell it runs in.

- **Who is here** is what the home's chat says of whoever this browser was
  paired for (`packages/kuri_home/lib/home_who.dart`), or no more than that
  they were paired, where the home has no chat or it is slow to answer. The
  apps are started for them, and stopped and started anew when it is somebody
  else; whom the home names after it was slow is nobody else.
- **The address** says which app is shown and where in it:
  `#/library/series/7`. It stays in the browser: what follows a `#` is never
  sent to the page's server. A visit without one begins with the app this
  browser showed last. A pairing ticket also comes after the `#`, and never
  begins with a `/`.
- **Back** first closes the page or dialog that is open over the apps, then
  goes to the place before.
- **An app elsewhere**, one that may do what no change to this page may, is
  only opened, in a tab of its own. The list has none yet, and the page's own
  apps may not call the services such an app does (`test/apps_test.dart`).

## The patch tab

Next to the depot's own view, **Patch** shows what the depot holds for each
game as a shelf of covers, whether Nexus has something newer, and publishes
and delivers it. It is `packages/pub_shelf`
([its README](../packages/pub_shelf/README.md)); this page adds an app's files
to download to the device.

## Downloading an app to this device

A version of an app (kind `app`, or `app.` and a second segment, such as
`app.android`) shows its `meta` facts and, for each file, **Download**, in
the depot's view and in the patch tab's Apps. The page fetches the file's
blob over `get` (the contract, §3) through the same pairing, into one buffer
the size its manifest lists, hashing it as it comes. A stream that ends or
breaks short is asked again from where it stopped (`offset`); one that
brings nothing more while the file is short, or bytes that do not hash to
the manifest's digest, end the download with the reason shown, and nothing
is saved. A checked file is handed to the browser as a download under the
last segment of its path; an `.apk` is named as an Android package, so a
phone offers to install it. A file is held whole before it is saved, so
files over 512 MiB are delivered to the share instead (`lib/download.dart`).

## The library

**Library**, beside **Patch** and **Depot**, is a library of books and a
reader for them: shelves, collections, reading lists, search, a work's
volumes or chapters, pages turned in the work's direction, two at a time on
a wide screen, and where the person is in each. Where the page's pairing
includes app `pub-library`, it reads the home's library; elsewhere it shows a
sample, and says why. It is a package,
[`kuri_library`](../packages/kuri_library/README.md).

## Chat

**Chat** is talk between the home's people and their agents. Where the page is
paired as one of a person of the home, with app `chat`, it speaks to the
home's [kuri-dot](https://github.com/kuriyen/kuri-dot); elsewhere it says what
is missing. It is a package, [`kuri_chat`](../packages/kuri_chat/README.md).

## Calendar

**Calendar** is what is on for the home's people and their agents, and who
comes. Where the page is paired as one of a person of the home, with app
`calendar`, it speaks to the home's kuri-dot, as Chat does; elsewhere it says
what is missing. It reminds the person of what begins while the page is open.
It is a package, [`kuri_calendar`](../packages/kuri_calendar/README.md).

## Notes

**Notes** is what the home's people write down, and their lists of things to
do, each seen by who made it and those they share it with. Where the page is
paired as one of a person of the home, with app `note`, it speaks to the
home's kuri-dot, as Chat does; elsewhere it says what is missing. It is a
package, [`kuri_notes`](../packages/kuri_notes/README.md).

## Files

**Drive** is the folders the home shares with a person: what is in them is
looked through, downloaded, sent, moved and removed. Where the page's pairing
includes app `pub-drive`, it speaks to the home's drive; elsewhere it says
what is missing. It is a package,
[`kuri_drive`](../packages/kuri_drive/README.md). A file of 64 MiB or more goes
straight to the disk in a browser that can write there, and the person says
where; another browser holds it, up to 2 GiB.

## Pairing a page

A page is paired for a person, with the apps it is to reach:

```sh
kuri-link-gateway pair browser --role page --person ana \
  --app pub --app pub-library --app chat --app calendar \
  --app note --app pub-drive
```

## Build

```sh
cargo install wasm-bindgen-cli --version 0.2.129   # once: the version in Cargo.lock
app/build.sh
```

It needs Flutter 3.41 or later, and the network the first time: the design kit,
wabisabi, comes from its public repository at the commit `pubspec.yaml` names.
A sandbox prepared before that commit was named has to be prepared again, online;
until then the build stops and says what it lacks.

`build.sh` runs `tools/build-page.sh`, which builds `kuri-pub-ffi` for
`wasm32-unknown-unknown`, writes its glue with `wasm-bindgen --target web` into
`web/pkg`, and runs `flutter build web --no-web-resources-cdn --csp`. Serve `app/build/web` from
an origin of its own, with a policy like the harness's:

```
default-src 'none'; script-src 'self' 'wasm-unsafe-eval';
style-src 'self' <Flutter's three style hashes, as in harness.mjs>;
img-src 'self' https://staticdelivery.nexusmods.com;
connect-src 'self' <the home's relay> https://api.nexusmods.com
  https://staticdelivery.nexusmods.com;
base-uri 'self'; form-action 'none'; frame-ancestors 'none'
```

The two Nexus hosts are for the patch tab (below): its API, and the image
host its covers come from. A cover is fetched first; where the image host
sends no CORS headers, the browser's own image element draws it, which is
what `img-src` is for. Without them the tab still works, with initials for
covers and no checks.

No `'unsafe-eval'`, no `'unsafe-inline'`, and no cross-origin isolation
headers are needed.

## Run it end to end

`harness.mjs` starts on loopback an `iroh-relay` that asks a
`kuri-link-gateway` whom to carry, a depot behind the gateway with a share,
the home's library before a Kavita made up in `kavita.mjs`, and a publisher on
the home network that publishes two mods, a second version and a list
(`cargo run --example publish`). It serves the page under that
policy and drives headless Chrome over the DevTools protocol through the
page's hooks (`window.kuriPub`, the steps a person takes): a damaged ticket is
reported, pair by a browser ticket, open a book and turn its page (the page
comes, and the Kavita is told), browse by kind, ask for a version that is not
there (the hook fails with what the depot said), deliver a version in a
tree and a list flat, deliver again (nothing written), reload (reconnects
without a ticket). It then reads the share and checks every file. Any page
error, a policy violation included, fails the run. An app named in Chinese
checks that fallback fonts come from the page's own origin.

```sh
(cd /path/to/kuri-pub && cargo build -p kuri-pub-depot -p kuri-pub-library --bins --examples)
BIN=/path/to/kuri-pub/target/debug \
CHROME=/path/to/chrome-headless-shell \
KURI_LINK_BIN=/path/to/kuri-link/target/debug \
IROH_RELAY=$(command -v iroh-relay) \
  node app/harness.mjs
```

`BIN` holds the depot, the library and the publisher of
[kuri-pub](https://github.com/kuriyen/kuri-pub), and `KURI_LINK_BIN` holds
`kuri-link-gateway`. Build them just before: programs left there from another
state of their sources can fail a page that has nothing wrong. Node 22 or
later. `SHOT=file.png` saves what the page shows after the second delivery,
`SHOT_BOOK` the book.

## Fonts

Flutter draws its own text, and for a character its bundled fonts lack (CJK,
symbols, emoji) it loads a fallback font, by default from Google's font CDN.
This page loads them from its own `fonts/` instead
(`web/flutter_bootstrap.js` sets `fontFallbackBaseUrl`), so it talks to no
one but its origin and the home's relay. `tools/build-page.sh` fetches the
files the engine names (725, about 24 MB) once into `FONT_CACHE` and copies
them in; they are split, so a browser loads only the few it shows. Each has to
be as `tools/fallback-fonts.sha256` has it, one in `FONT_CACHE` too: a font
more, one less or one with other bytes fails the build, which says which it
is. After a change of Flutter's version, `tools/fallback-fonts.sh --write
app/build/web` writes the list anew. That script needs the GNU tools, which a
Mac does not have by itself.

The harness names an app in Chinese and checks that its font came from this
origin: WenKai, or a Noto fallback from `fonts/` if WenKai is not in yet.

The page's own face is wabisabi's WenKai (`packages/kuri_look/README.md`). Its
Latin cut, 270 KB, comes with the first frame; its cut of the hanzi in common
use, 5 MB, is fetched after it, and then the whole font, 15 MB. Until one that
has it is in, a Chinese character is drawn in the Noto fallback above; then
the text is laid out again.

The fallback fonts are Google's Noto and Roboto, under the SIL Open Font License; whoever
hosts a build in public hosts them too, and the license goes with them.
The kit's fonts are under it as well: `tools/build-page.sh` puts their licence
texts beside them, in `assets/packages/wabisabi/assets/fonts/`.

## Publishing

```sh
kuri-pub-upload STATE mod.bg3 "Better Camera" 1.0 path/to/mod/
kuri-pub-upload STATE mod.bg3 Evening 1 \
  --dep mod.bg3 "Better Camera" 1.0 --dep mod.bg3 Tweaks 3 --channel stable
```

The first run pairs with a ticket from `kuri-link-gateway pair phone` (on the
home network), with an `--app` for each method it calls, left in STATE as
`home.ticket`, and keeps the home's address there; see the top-level README.
