# pub_shelf

What the home's depot holds for each game, as a shelf of covers, and what its
owner does with it: ask Nexus for something newer, publish a downloaded
archive as the next version, publish the lists that follow, and deliver to the
depot's share, where a PC's mod manager reads.

The game is a kind's second segment (`mod.bg3` and `bin.bg3` are Baldur's Gate
3), `app` kinds are Apps. Each game's shelf has Lists, Mods and Patches
(`bin.*`). A name is shown at its `stable` channel's version, or else its last
published. A list shows its members in its order, which is the load order, and
delivers either BG3 Mod Manager's archive of it (kind `bg3mm`, same name and
version, made at home by kuri-pub-bg3mm) or each member.

- `shelf.dart`: the shelf itself, `Shelf`, on the depot's client.
- `shelf_view.dart`: the shelf on screen, `ShelfView`.
- `nexus.dart`: Nexus's API, with the person's key.
- `browser.dart`: a request to Nexus, and a file from the person's machine.

## Where things came from

Where each came from is in its manifest's `meta`, which the depot does not
read:

| Key | Meaning |
|---|---|
| `source.url` | The page it came from, for people. Not `source`, which the contract keeps for an origin type. |
| `nexus.game` | Nexus's name for the game, as in its addresses (`baldursgate3`). |
| `nexus.mod` | The mod's id on Nexus. |
| `nexus.file` | Optional: the id of the Nexus file this version was made from, decimal. |

## The Nexus key

**The Nexus API key is the person's own**, typed into the page (Nexus key)
and kept in the local storage of the page's origin. It is sent to
`api.nexusmods.com`, in the `apikey` header, and nowhere else: never to the
depot, into a manifest, or to a log. Nexus's API answers any origin, so no
server of ours stands between. Local storage is readable by any script the
origin runs, so the key is as safe as the page's scripts are: the page's
policy has to let only its own files run, and nothing it loads from elsewhere.
Encrypting it would not help, since the same scripts could decrypt it. To take
it away, press **Forget the Nexus key** beside it, or revoke it on Nexus.

A free account's key is enough: with it, the shelf shows each mod's picture
and summary and checks for updates. Without a key, Nexus is never asked, and
each item links to its files on Nexus.

## Updates

**Check for update** reads the mod's files on Nexus. Where the version
records `nexus.file`, a main file with a greater id is newer (Nexus's ids
only grow), and that is certain. Without it only the version texts can be
compared: different texts are shown as a possible update, and the shelf
says it is unsure.

Downloading stays a click on Nexus's own page (**Download on Nexus**): only
Premium gets download links from the API. The person then picks the
downloaded `.zip` (**Publish the download…**), and the page publishes it as
a new version: each file the current version has is taken from the archive
by its path, or by the end of its path where the archive keeps it in a
folder; the meta is the current version's, with `nexus.file` set to the file
picked on Nexus, and dropped when the archive came from elsewhere. Only what
the depot lacks is uploaded (`has`, `put`, `publish`). The lists that named
the version replaced can then be published again naming the new one, their
channels moved from where they were (`set_channel` with `expect`). A `.7z`
or `.rar` is not read in the page, and a page paired without `has`, `put`
and `publish` cannot publish: either way the page says so, and gives the
`kuri-pub-upload` command that does it from home.

## What the page's policy opens

```
connect-src https://api.nexusmods.com https://staticdelivery.nexusmods.com;
img-src https://staticdelivery.nexusmods.com
```

The first is the API; the second is the image host the covers come from. A
cover is fetched; where the image host sends no CORS headers, the browser's
own image element draws it, which is what `img-src` is for. A picture named
anywhere else is not shown, and what Nexus says of a mod is shown as text,
never as a link or markup. Without the two hosts the shelf still works, with
initials for covers and no checks.
