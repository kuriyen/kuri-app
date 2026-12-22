# The setup page

Where an owner of the home asks for changes to an app, looks at what was
made, and decides which version every device of the home uses.

It is a page of its own, on an address of its own, because it speaks for an
owner. An app's page is what a change changes: code a model wrote and an owner
has perhaps not read. Such code must not decide which version the home uses,
nor speak to the assistant in the person's name. So this page is built from a
release and never from a home's own changed copy, the builder is never given
it, and an app's page only leads here.

- **Versions.** The version in use, the changes that wait for a decision, and
  the others. A change shows what was asked for, in the person's words. One
  that did not begin with the version in use says so, since keeping it changes
  more than was asked for. Choosing a version is refused if someone chose
  another meanwhile, and can be taken back.
- **Look at it** opens a candidate in a tab of its own, through the home's
  previewer: a link that works once.
- **The conversation** with the home's assistant is `packages/tinker_view`;
  here is only how it reaches the home (`lib/tinker.dart`).

An app leads here with `?app=KIND/NAME`. That says which app to show first and
nothing else: the page takes no words to say and no answer from a link. Open
it in the system's browser, never in a web view of the app's own.

## Build

```sh
setup/build.sh
```

This builds the page into `setup/build/web`, as `tools/build-page.sh` does
for either page. Serve it with these headers, where `RELAY` is the home's
relay and `STYLE` the two hashes `web/index.html` names:

```text
Content-Security-Policy: default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' STYLE; img-src 'self'; connect-src 'self' https://RELAY wss://RELAY; base-uri 'self'; form-action 'none'; frame-ancestors 'none'
Cache-Control: no-cache
```

`frame-ancestors` matters most: a page that could show this one inside itself
could have its buttons pressed.

## Pair a browser

At the gateway, for someone who is an owner:

```sh
kuri-link-gateway pair browser --role setup --origin https://setup.example \
  --person ana --app pub --app pub-tinker --app pub-preview
```

The ticket goes after a `#` in this page's address, and is good for ten
minutes and one browser.

## Tests

```sh
cd setup && flutter test
```

`test/golden/` holds what the services at home write and read, as their own
code encoded it.
