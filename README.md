# The Kuri app

The app people use their home with: its library, its mods and its apps, in a
browser first. The services it talks to are at home and have repositories of
their own; this one holds the pages and nothing else.

It began as the front end of [kuri-pub](https://github.com/kuriyen/kuri-pub),
and its history here is that front end's.

- `app/`: the app, in Flutter ([its README](app/README.md)).
- `crates/kuri-pub-ffi`: the one native library it loads, which is
  [Kuri Link](https://github.com/kuriyen/kuri-link)'s bindings: how it
  reaches the home.
- `kuri-pub.build`: how a home that changes its own copy builds this tree.

`app/build.sh` builds the page into `app/build/web`. It needs Rust, Flutter
and wasm-bindgen; its comments say which versions.

Licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), as you
choose.
