# kuri_library

The home's books and a reader for them: shelves, collections, reading lists,
search, a work's volumes or chapters, pages turned in the work's direction,
two at a time on a wide screen, and where the person is in each.

It is an app of whatever shell lists it (`libraryApp`), and calls one
contract, `pub-library/1`, which kuri-pub keeps
([docs/library.md](https://github.com/kuriyen/kuri-pub/blob/main/docs/library.md)).
Every answer is for the person the page is paired for: what they may read, and
where they are, which the home keeps.

Where the home's library cannot be reached, it shows a sample made up here,
with positions kept in memory, and says why.

- `lib/src/library_client.dart`: the contract's calls.
- `lib/src/library.dart`: works, shelves and positions, as the screens see
  them.
- `lib/src/home_library.dart`: those from the home. A page is fetched once and
  the next ones ahead; a place is written once the pages rest, and before the
  app is stopped.
- `lib/src/sample_library.dart`: those from the sample.
- `lib/src/library_view.dart`, `lib/src/reader.dart`: the screens.
- `lib/src/strings.dart`: every word on them, in English and Chinese, and what
  a refusal is in words. The model keeps the refusal itself, so that the words
  follow the device's language.

[docs/media-front.md](https://github.com/kuriyen/kuri-pub/blob/main/docs/media-front.md)
is its design.

`lib/owners.dart` is apart from that: `LibrariesView`, where an owner makes a
library of a folder, says who reads each and what is kept from a minor, and
rates the books that have no age rating. The home answers it on an owner's own
app and on the setup page, which show it, and refuses it to the everyday page,
which does not. Besides `pub-library/1` it calls `add_library` of
`pub-setup/1`, for setup has the drive keep out of the folder first.

- `lib/src/libraries.dart`: the owners' calls, and what they last said.
- `lib/src/libraries_view.dart`, `library_form.dart`, `unrated_view.dart`: the
  list, a new library, and the books that have no rating.
- `lib/src/libraries_strings.dart`: their words.

Some rules of these pages:

- **What is shown is what the home says.** A choice that did not work is not
  shown as made.
- **A change that got no answer is looked for** before anything is said of it.
  Where it is not there, the page says that nobody knows.
- **A new library is on its way for a minute or two**, and goes on whatever is
  shown meanwhile. One that was not made keeps its name and folder, to be tried
  again: the home makes it once.
- **A folder is chosen where whoever shows the page can show the machine's
  folders** (`folders`), and its path is typed where they cannot.
- **A rated book leaves the list and the rest move up**, so the next page is
  asked for by how many are left.

`test/golden/` holds what the services write and read, as their own code
encoded it.
