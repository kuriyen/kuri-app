# The Kuri app

The app people use their home with: its library, its chat, its calendars, its
notes, its files, its mods and its apps, in a browser first. The services it
talks to are at home and have repositories of their own; this one holds the
pages and nothing else.

It began as the front end of [kuri-pub](https://github.com/kuriyen/kuri-pub),
and its history here is that front end's.

- `app/`: the app, in Flutter ([its README](app/README.md)).
- `setup/`: the page where an owner asks for changes to an app, decides which
  version the home uses, tends its mods, and says who lives in the home and
  what it runs ([its README](setup/README.md)).
- `packages/`: what pages share. `kuri_shell` is what an app and the shell
  around it ask of each other ([its README](packages/kuri_shell/README.md)),
  so that one app runs in more than one shell; `kuri_library`
  ([its README](packages/kuri_library/README.md)), `kuri_chat`
  ([its README](packages/kuri_chat/README.md)), `kuri_calendar`
  ([its README](packages/kuri_calendar/README.md)), `kuri_notes`
  ([its README](packages/kuri_notes/README.md)) and `kuri_drive`
  ([its README](packages/kuri_drive/README.md)) are such apps; `kuri_frame` is
  such a shell ([its README](packages/kuri_frame/README.md)); `kuri_home`
  pairs a browser, keeps its connection and speaks to the home's services;
  `kuri_look` is how they look, which is the widget kit
  [wabisabi](https://github.com/bayanasar/wabisabi)'s theme
  ([its README](packages/kuri_look/README.md)); `kuri_household` is who lives
  in the home and what it runs, as an owner tends them
  ([its README](packages/kuri_household/README.md)); `tinker_view` is the
  conversation with the home's assistant; `pub_shelf` is the home's mods and
  lists, as an owner tends them.
- `crates/kuri-pub-ffi`: the one native library it loads, which is
  [Kuri Link](https://github.com/kuriyen/kuri-link)'s bindings: how it
  reaches the home.
- `kuri-pub.build`: how a home that changes its own copy builds this tree.

`app/build.sh` and `setup/build.sh` build a page each, into its `build/web`.
They need Rust, Flutter and wasm-bindgen; `tools/build-page.sh` says which
versions.

A path in a comment that begins with `docs/`, such as `docs/contract.md`, is
a document of kuri-pub's
([docs](https://github.com/kuriyen/kuri-pub/tree/main/docs)), which keeps
what the services promise.

Licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), as you
choose.
