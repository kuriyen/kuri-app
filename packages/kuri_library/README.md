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
