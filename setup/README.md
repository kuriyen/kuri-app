# The setup page

Where an owner of the home asks for changes to an app, looks at what was
made, decides which version every device of the home uses, and tends the
home's mods and lists; who lives in the home, with which devices, and which
services it runs; and which of its folders are shared, and with whom.

It is a page of its own, on an address of its own, because it speaks for an
owner. An app's page is what a change changes: code a model wrote and an owner
has perhaps not read. Such code must not decide which version the home uses,
nor speak to the assistant in the person's name. So this page is built from a
release and never from a home's own changed copy, the builder is never given
it, and an app's page only leads here.

- **Versions.** The version in use, the changes that wait for a decision, and
  the others. A change shows what its person said to the assistant, as the
  record of the assistant's program has it, and below it what the assistant
  says it was asked for. The page names both as the assistant's: its program
  and the model run as one user, so the first shows an account that was bent,
  and not a record that was forged. Where the home has no record, the page
  says so. One that did not begin with the version in use says
  so too, since keeping it changes more than was asked for. Choosing a version
  is refused if someone chose another meanwhile, and can be taken back.
- **Look at it** opens a candidate in a tab of its own, through the home's
  previewer: a link that works once. The candidate needs the home to show
  anything, so the link also carries a ticket that pairs its tab, from the
  home's setup service (`look_ticket` of `pub-setup`). In a home without that
  service it opens all the same, and shows the home only if the browser was
  paired there before.
- **The conversation** with the home's assistant is `packages/tinker_view`;
  here is only how it reaches the home (`lib/tinker.dart`).
- **Mods**, beside the apps, is `packages/pub_shelf`
  ([its README](../packages/pub_shelf/README.md)): the home's mods, patches and
  lists, whether Nexus has something newer, publishing it, and delivering to
  the home's share. Here each has its versions besides: which one is in use,
  another chosen, and the choice taken back (`lib/item_versions.dart`). All of
  it takes an owner's methods, so none of it is in an app's page.

- **People** and **Services** are `packages/kuri_household`
  ([its README](../packages/kuri_household/README.md)): who lives in the home,
  who of them is an owner or under age, what each may use, pairing a device and
  unpairing one; and what the home runs. They ask the home's setup service, and
  say so where a home has none. A home without a depot is being set up: there
  the page opens on People.
- **Folders** is `packages/kuri_drive`'s page for owners
  ([its README](../packages/kuri_drive/README.md)): which folders of the home
  its drive shares, who may look at each, and who may change it. The drive
  takes this from an owner's own app and from this page, and refuses it to the
  everyday page. Whom a folder is shared with is chosen from the household where
  that can be read, and typed by name where it cannot. A browser paired before
  the home had a drive is paired again, with `--app pub-drive`.
- **Library** is `packages/kuri_library`'s page for owners
  ([its README](../packages/kuri_library/README.md)): which folders are
  libraries, who reads each, and what is kept from a minor. A folder is chosen
  from those the drive shows, and typed where the home runs no drive. Nothing is
  asked before a service is added: its line under Services leads here, or to
  Folders, once it runs.

An app leads here with `?app=KIND/NAME`, the name of an app or of a mod. That
says what to show first and nothing else: the page takes no words to say and
no answer from a link. Open it in the system's browser, never in a web view of
the app's own.

## Build

```sh
setup/build.sh
```

This builds the page into `setup/build/web`, as `tools/build-page.sh` does
for either page. Serve it with these headers, where `RELAY` is the home's
relay and `STYLE` the three hashes `web/index.html` names:

```text
Content-Security-Policy: default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' STYLE; img-src 'self' https://staticdelivery.nexusmods.com; connect-src 'self' https://RELAY wss://RELAY https://api.nexusmods.com https://staticdelivery.nexusmods.com; base-uri 'self'; form-action 'none'; frame-ancestors 'none'
Cache-Control: no-cache
```

The two hosts of Nexus Mods are there for the mods alone: the page asks Nexus
itself whether a mod has something newer, with the owner's own key, and shows
the mod's picture. They are named whole, and nothing from them is run; once a
service at home asks Nexus instead, both go.

`frame-ancestors` matters most: a page that could show this one inside itself
could have its buttons pressed.

## Pair a browser

At the gateway, for someone who is an owner:

```sh
kuri-link-gateway pair browser --role setup --origin https://setup.example \
  --person ana --app pub --app pub-tinker --app pub-preview --app pub-drive
```

The ticket goes after a `#` in this page's address, and is good for ten
minutes and one browser.

In a home with the setup service, setup says what a browser may use, and an
owner makes the link on this page, under People. The first owner's comes from
the service's own machine: `kuri-pub-setup CONFIG pair '{"person": "ana",
"role": "setup"}'`. Such a browser is let in a moment after it is paired, and
the page waits for that.

`--origin` binds the pairing to this page's address, and only a relay that
sees where a connection comes from carries such a pairing: the one the
gateway serves itself (its `--serve-relay`). With a separate
relay that asks the gateway, the page pairs and then never connects.

**No link moves the page to another home.** Anyone can make a link, and this
page's address does not say which home is behind it, so an owner could be led
to decide things in a home that is not theirs. Opened with a link for another
home, the page redeems nothing and shows the first digits of both homes' ids.
To move it on purpose, unpair it there and then open the link again.
The first link a page is given it can only believe, so which home it is paired
with stands above everything it shows.

## Tests

```sh
cd setup && flutter test
```

`test/golden/` holds what the services at home write and read, as their own
code encoded it.
