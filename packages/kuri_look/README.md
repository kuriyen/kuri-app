# kuri_look

How the pages look. The theme, its colours and its fonts are
[wabisabi](https://github.com/bayanasar/wabisabi)'s, a Flutter widget kit; this
package says which of it these pages use, and holds the few widgets that more
than one of them is drawn with (`lib/parts.dart`).

`lib/kai.dart` is the kit's theme, light and dark (`wabLight`, `wabDark`), with
its WenKai as the face of all text. A page fetches every font of its manifest
before its first frame, and WenKai whole is 15 MB. So `tools/build-page.sh`
takes the kit's Chinese fonts off the manifest, and `loadKai` fetches the kit's
cut of WenKai with the hanzi in common use, 5 MB, then WenKai whole. The first
frame has the kit's Latin cut of it. The kit's other Chinese fonts are left out of a page: WenKai has every
character these pages draw it for.

The kit is pinned by commit, in the `pubspec.yaml` of each package that draws
with it. pub refuses a build in which two of them differ, and
`tools/check-locks.sh` says so before one is made.
