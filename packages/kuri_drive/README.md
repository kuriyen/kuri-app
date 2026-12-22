# kuri_drive

A home's files, in the folders it shares: looked through, fetched, sent,
renamed, moved, removed and put back, from anywhere a paired page reaches.

It is an app of whatever shell lists it (`driveApp`), and calls one contract,
`pub-drive/1`, which [kuri-pub](https://github.com/kuriyen/kuri-pub) keeps
(`docs/drive.md`). The files stay where they are, in ordinary folders.

- `lib/src/api.dart`: the contract's calls and answers.
- `lib/src/spot.dart`: where one is, as an address says it: `in/PLACE/PATH`,
  `at/PLACE/PATH`, `trash/PLACE`.
- `lib/src/drive.dart`: the folders as they were last seen, and the changes
  made in them.
- `lib/src/transfers.dart`: files on their way, three sent at once; and one
  fetched, asked for again from where it was cut.
- `lib/src/acts.dart`: what a person does with a file, wherever they see it.
- `lib/src/drive_page.dart`, `folder_view.dart`, `file_view.dart`,
  `trash_view.dart`, `transfers_view.dart`: the screens.
- `lib/src/strings.dart`: every word on them, in English and Chinese.

Some rules of the screens:

- **Nothing is changed unseen.** Every change says the tag of what the person
  saw. Where that is no longer so, the page says it was changed elsewhere and
  offers to load it again; it neither tries again nor loads by itself.
- **A name that is taken is asked about**, with the size and time of what has
  it: replace that, keep both, or skip.
- **To remove asks nothing**, for what is removed waits in the trash, and the
  way back is offered at once.
- **Whether a place can be changed is what `places` says of it**, never worked
  out from who the person is.
- **A file is whole when its bytes are counted**, not when the stream ends. It
  is fetched by the tag it was seen with, so two contents are never joined.
- A link is listed and never opened. A name that not every computer can open
  can be fetched, and is not changed here.
- The kind of a place gives it its sign and nothing else.

Not here yet: choosing several files at once, sending a folder, going on with a
file that was cut on its way up, which the contract has no way for, and
the owner's page for adding places.

`test/fake_drive.dart` is a home's drive made up for the tests, with the
service's rules that the page leans on.
