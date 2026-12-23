# kuri_household

Who lives in a home, their devices, what each may use, and which services the
home runs, as its owners tend them.

It calls one contract, `pub-setup/1`, which
[kuri-pub](https://github.com/kuriyen/kuri-pub) keeps (`docs/setup.md`, "The
setup service"). The home's setup answers it on an owner's own app and on the
setup page, which show these pages, and refuses it to the everyday page, which
does not.

- `lib/src/household.dart`: the contract's calls and answers, and the household
  as it was last read.
- `lib/src/people_view.dart`, `person_view.dart`: everyone, someone new, and
  one person's own page.
- `lib/src/pair_view.dart`, `code.dart`: a device's ticket, as a code to scan
  or a link to open.
- `lib/src/services_view.dart`: what the home runs, and could.
- `lib/src/doing.dart`: how a change is made, and what is said when it was not.
- `lib/src/strings.dart`: every word, in English and Chinese.

Some rules of the pages:

- **What is shown is what the home says.** After each change the household is
  read again, and nothing is shown as changed before that.
- **No change is asked for twice.** One that got no answer may have been made,
  so it is looked for in the household. Where it is not there, the page says
  that nobody knows, and the person decides.
- **Made is not done.** A change waits until every service has followed it. The
  pages say what is waited for, and why, and go on reading while they are
  looked at.
- **A ticket is shown once** and kept nowhere: whoever has it can use it. The
  page names it to nobody, a screen reader included, and forgets it when it is
  left. One that was copied stays in the clipboard until something else is
  copied, and the page says so. What the household lists is a ticket's name,
  which pairs nothing.
- **Someone new is under age** until an owner says otherwise. No program acts
  for someone under age, and no switch here lets one.
- **What a service needs before it is of use** is said on its line, and read on
  until it has it: an owner sees to it on another page.
- **A role, or something waited for or needed, that a newer home has** is shown
  as one this page does not know.
- What cannot be taken back is asked about first: removing someone, unpairing,
  taking a service back.

- **A service is added as it is.** What the machine has to say of it was said
  when the home was installed, and what an owner says comes afterwards, by the
  service's own methods: whoever shows the page gives the way there
  (`ServicesView.next`).

Not here yet: removing several devices at once.

`test/fake_home.dart` is a home's setup made up for the tests, with the
service's rules that the pages lean on. `test/golden/` holds what the service
writes and reads, as its own code encoded it.
