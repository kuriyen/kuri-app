# kuri_notes

The notes of a home's people and their agents: text, and lists of things to
do. Only who made one sees it, until they share it with someone of the home,
who may then change it as they do.

It is an app of whatever shell lists it (`notesApp`), and calls one contract,
`note/1`, which [kuri-dot](https://github.com/kuriyen/kuri-dot) keeps. Who is
here, and whom they may share with, that service says (`note.people`): a home
need not have a chat, by which the shell names them. Of anyone it does not
name, who may have left, the shell is asked.

- `lib/src/api.dart`: the contract's calls and answers.
- `lib/src/notes.dart`: which notes there are, as they change, and those at
  work.
- `lib/src/paper.dart`: one note at work: what the person did to it, on its way
  to the home, and what they are writing.
- `lib/src/notes_page.dart`, with `note_pane.dart`, `todo_view.dart` and
  `sharing.dart`: the screens.
- `lib/src/strings.dart`: every word on them, in English and Chinese.

Some rules of the screens:

- A place names a note (`n/ID`). It only shows: nothing is made or changed
  because of a place.
- What is written is saved when the person pauses, for a second and a half, or
  goes elsewhere. The service keeps all of a text each time, so it is not at
  every letter.
- What the person does is seen at once, and is sent in the order it was done,
  each under an id of its own that stays the same when it is sent again.
- **No words are lost unseen.** They are said of a version. If someone changed
  that meanwhile, both are shown, and nothing is sent until the person has
  chosen. So it is with each item of a list by itself; one that was taken off
  the list, or a note that is gone, leaves what the person was writing, to be
  put back or made a new note of.
- What is not at the home yet is kept on the device too, and goes on from there
  when the note is opened again.
- When a note cannot be shared with someone the service does not say why, and
  the page guesses at no reason.
- Items that are done are shown below the others, wherever they are on the
  list.

`test/fake_notes.dart` is a home's notes made up for the tests, with the
service's rules that the page leans on, for any number of people.
