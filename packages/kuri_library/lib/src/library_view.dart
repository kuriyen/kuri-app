// The library tab: collections, a search, what is being read, and the works
// as covers; a work's own page with its volumes. The model is
// `library.dart`; the reader is `reader.dart`.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';
import 'package:wabisabi/tokens/spacing.dart';

import 'library.dart';
import 'library_client.dart' show Format, ListItem;
import 'reader.dart';
import 'strings.dart';

/// At this width and wider the collections stand in a column of their own.
const collectionsWidth = 840.0;

const _coverWidth = 132.0;
const _coverRatio = 0.68;
const _captionHeight = 52.0;
const _gap = 16.0;

class LibraryTab extends StatefulWidget {
  const LibraryTab({super.key, required this.library});

  final Library library;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  /// Held here, so the words outlive the change of shape at
  /// [collectionsWidth].
  final _search = TextEditingController();

  Library get library => widget.library;

  @override
  void initState() {
    super.initState();
    _search.text = library.query;
    _search.addListener(() => library.search(_search.text));
    if (library.works.isEmpty && !library.loading) library.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= collectionsWidth;
        final pad = box.maxWidth < narrowWidth ? 12.0 : 24.0;
        final main = _shelf(
          context,
          box.maxWidth - (wide ? 240 : 0),
          pad,
          wide,
        );
        if (!wide) return main;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 240,
              child: library.source.keepsShelves
                  ? ShelfList(library: library)
                  : CollectionList(library: library),
            ),
            VerticalDivider(width: 1, color: WabColors.of(context).lineColor),
            Expanded(child: main),
          ],
        );
      },
    ),
  );

  Widget _shelf(BuildContext context, double width, double pad, bool wide) {
    final shown = library.shown;
    final reading =
        library.query.isEmpty &&
            library.collection.isEmpty &&
            library.shelf == null
        ? library.reading
        : const <(Work, Position)>[];
    final finding = library.showsFound;
    final onList = !finding && library.shelf?.kind == ShelfKind.readingList;
    final inner = width - 2 * pad;
    final words = LibraryStrings.of(context);
    // Three across even on a phone: a cover is there to be told from the
    // next, and a column of two leaves a screen showing four books.
    final columns = ((inner + _gap) / (_coverWidth + _gap)).floor().clamp(
      3,
      10,
    );
    final tile = (inner - _gap * (columns - 1)) / columns;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
          sliver: SliverToBoxAdapter(child: _searchField(context)),
        ),
        if (library.notice case final notice?)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
            sliver: SliverToBoxAdapter(child: _Notice(words.why(notice))),
          ),
        if (!wide)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
            sliver: SliverToBoxAdapter(
              child: library.source.keepsShelves
                  ? ShelfChips(library: library)
                  : CollectionChips(library: library),
            ),
          ),
        if (library.loading && library.works.isEmpty && library.listed.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (library.error case final why?)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Empty(
              icon: Icons.error_outline,
              title: words.outOfReach,
              body: words.why(why),
            ),
          )
        else if (finding && library.searching)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (library.searchError case final why? when finding)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Empty(
              icon: Icons.error_outline,
              title: words.why(why),
              body: words.searchAgain,
            ),
          )
        else if (library.shelfError case final why? when !finding)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Empty(
              icon: Icons.error_outline,
              title: words.why(why),
              body: words.shelfAgain,
            ),
          )
        else if (!finding && library.shelf == null && library.works.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Empty(
              icon: Icons.auto_stories_outlined,
              title: words.noBooks,
              body: words.noBooksWhy,
            ),
          )
        else ...[
          if (reading.isNotEmpty) ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 28, pad, 12),
              sliver: SliverToBoxAdapter(
                child: SectionHeader(
                  title: words.reading,
                  count: reading.length,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: _ReadingCard.height,
                child: ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  scrollDirection: Axis.horizontal,
                  itemCount: reading.length,
                  separatorBuilder: (_, _) => const SizedBox(width: _gap),
                  itemBuilder: (_, n) => _ReadingCard(
                    library: library,
                    work: reading[n].$1,
                    at: reading[n].$2,
                  ),
                ),
              ),
            ),
          ],
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 28, pad, 12),
            sliver: SliverToBoxAdapter(
              child: SectionHeader(
                title: finding
                    ? words.found
                    : switch (library.shelf) {
                        final shelf? => words.shelf(shelf),
                        null when library.collection.isEmpty => words.allBooks,
                        null => library.collection.join(' › '),
                      },
                count: onList ? library.listed.length : shown.length,
              ),
            ),
          ),
          if (onList)
            library.listed.isEmpty
                ? SliverFillRemaining(
                    hasScrollBody: false,
                    child: Empty(
                      icon: Icons.playlist_remove,
                      title: words.listEmpty,
                      body: words.listEmptyWhy,
                    ),
                  )
                : SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverList.list(
                      children: [
                        for (final item in library.listed)
                          ListedChapter(library: library, item: item),
                      ],
                    ),
                  )
          else if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              // Empty for want of works, or for want of works the words
              // narrow to: with the home's library, only what it found is.
              child:
                  (library.source.keepsShelves
                      ? !finding
                      : library.query.trim().isEmpty)
                  ? Empty(
                      icon: Icons.auto_stories_outlined,
                      title: words.shelfEmpty,
                      body: words.shelfEmptyWhy,
                    )
                  : Empty(
                      icon: Icons.search_off,
                      title: words.nothingHolds(library.query),
                      body: words.nothingHoldsWhy,
                    ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: _gap,
                  crossAxisSpacing: _gap,
                  mainAxisExtent: tile / _coverRatio + _captionHeight,
                ),
                delegate: SliverChildBuilderDelegate(
                  (_, n) => BookCover(
                    library: library,
                    work: shown[n],
                    onTap: () => openWork(context, library, shown[n]),
                  ),
                  childCount: shown.length,
                ),
              ),
            ),
          if (!finding && (library.more || library.moreError != null))
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
              sliver: SliverToBoxAdapter(child: _more(context)),
            ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
      ],
    );
  }

  /// The way to the next page of the library's works, and why the last
  /// try failed if it did.
  Widget _more(BuildContext context) => Column(
    children: [
      if (library.moreError case final why?)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            LibraryStrings.of(context).why(why),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (library.more)
        library.loadingMore
            ? const CircularProgressIndicator()
            : OutlinedButton(
                onPressed: library.loadMore,
                child: Text(LibraryStrings.of(context).more),
              ),
    ],
  );

  Widget _searchField(BuildContext context) {
    final wab = WabColors.of(context);
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: wab.lineColor),
    );
    return TextField(
      controller: _search,
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        hintText: library.source.keepsShelves
            ? LibraryStrings.of(context).findSeries
            : LibraryStrings.of(context).findWork,
        filled: true,
        fillColor: wab.surfaceColor,
        border: edge,
        enabledBorder: edge,
      ),
    );
  }
}

/// Why the shelf shows the sample and not the home's library.
class _Notice extends StatelessWidget {
  const _Notice(this.why);
  final String why;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: WAB_PADDING_ALL,
      decoration: BoxDecoration(
        color: wab.surfaceColor,
        borderRadius: BorderRadius.circular(WAB_SECTION_BORDER_RADIUS),
        border: Border.all(color: wab.lineColor.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: wab.hintColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(why, style: text.bodyMedium),
                Text(
                  LibraryStrings.of(context).sample,
                  style: text.bodySmall?.copyWith(color: wab.hintColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The shelves a source keeps, for a wide screen: all its works, what the
/// person wants to read, the collections, and the reading lists.
class ShelfList extends StatelessWidget {
  const ShelfList({super.key, required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final text = Theme.of(context).textTheme;
    final words = LibraryStrings.of(context);
    Widget row(LibraryShelf? shelf) => ListTile(
      dense: true,
      selected: library.shelf == shelf,
      title: Text(shelf == null ? words.allBooks : words.shelf(shelf)),
      trailing: shelf?.count == null
          ? null
          : Text('${shelf!.count}', style: TextStyle(color: wab.hintColor)),
      onTap: () => library.showShelf(shelf),
    );
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: text.labelMedium?.copyWith(color: wab.hintColor),
      ),
    );
    List<Widget> group(ShelfKind kind, String? title) {
      final some = [
        for (final s in library.shelves)
          if (s.kind == kind) s,
      ];
      return [
        if (some.isNotEmpty && title != null) heading(title),
        for (final s in some) row(s),
      ];
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        row(null),
        ...group(ShelfKind.wanted, null),
        ...group(ShelfKind.collection, words.collections),
        ...group(ShelfKind.readingList, words.readingLists),
      ],
    );
  }
}

/// The shelves a source keeps as a row of chips, for a phone.
class ShelfChips extends StatelessWidget {
  const ShelfChips({super.key, required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        _Chip(
          label: LibraryStrings.of(context).allBooks,
          on: library.shelf == null,
          onTap: () => library.showShelf(null),
        ),
        for (final s in library.shelves)
          _Chip(
            label: LibraryStrings.of(context).shelf(s),
            on: library.shelf == s,
            onTap: () => library.showShelf(s),
          ),
      ],
    ),
  );
}

/// A chapter on a reading list: its series and title, and a tap opens it
/// in the reader.
class ListedChapter extends StatelessWidget {
  const ListedChapter({super.key, required this.library, required this.item});

  final Library library;
  final ListItem item;

  Future<void> _open(BuildContext context) async {
    final words = LibraryStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final (work, volume, page) = await library.openListed(item);
      if (!context.mounted) return;
      await openReader(context, library, work, volume: volume, page: page);
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(words.why(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = LibraryStrings.of(context);
    return ListTile(
      title: Text(
        item.title.isEmpty
            ? item.seriesName
            : '${item.seriesName} · ${item.title}',
      ),
      subtitle: Text(
        !item.format.readable
            ? item.format == Format.epub
                  ? words.epub
                  : words.otherForm
            : words.pages(item.pages),
      ),
      onTap: () => _open(context),
    );
  }
}

/// The collections as a tree, for a wide screen.
class CollectionList extends StatelessWidget {
  const CollectionList({super.key, required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) {
    final root = library.collections;
    final rows = <Widget>[
      _row(
        context,
        LibraryStrings.of(context).allBooks,
        const [],
        root.works,
        0,
      ),
    ];
    void walk(Collection c, int depth) {
      for (final child in c.children.values) {
        rows.add(_row(context, child.name, child.path, child.works, depth));
        walk(child, depth + 1);
      }
    }

    walk(root, 0);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: rows,
    );
  }

  Widget _row(
    BuildContext context,
    String name,
    List<String> path,
    int count,
    int depth,
  ) {
    final wab = WabColors.of(context);
    final on = _same(path, library.collection);
    return ListTile(
      dense: true,
      selected: on,
      contentPadding: EdgeInsets.only(left: 16 + depth * 16.0, right: 16),
      title: Text(name),
      trailing: Text('$count', style: TextStyle(color: wab.hintColor)),
      onTap: () => library.showCollection(path),
    );
  }
}

bool _same(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var n = 0; n < a.length; n++) {
    if (a[n] != b[n]) return false;
  }
  return true;
}

/// The collections as a row of chips, for a phone: the one shown, those
/// beside it, and those within it.
class CollectionChips extends StatelessWidget {
  const CollectionChips({super.key, required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) {
    final path = library.collection;
    var at = library.collections;
    for (final s in path) {
      at = at.children[s] ?? at;
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (path.isEmpty)
            _Chip(label: LibraryStrings.of(context).allBooks, on: true)
          else
            _Chip(
              label: '‹ ${path.last}',
              on: true,
              onTap: () =>
                  library.showCollection(path.sublist(0, path.length - 1)),
            ),
          for (final c in at.children.values)
            _Chip(
              label: c.name,
              on: false,
              onTap: () => library.showCollection(c.path),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, this.onTap});

  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: on,
      onSelected: onTap == null ? null : (_) => onTap!(),
    ),
  );
}

/// A work on the shelf: its first volume's cover page, its title, and how
/// many volumes it has.
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.library,
    required this.work,
    this.onTap,
  });

  final Library library;
  final Work work;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(WAB_CARD_BORDER_RADIUS),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(WAB_CARD_BORDER_RADIUS),
                boxShadow: wab.lift(strength: 0.6, reach: 0.6),
              ),
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _coverWidth,
                  height: _coverWidth / _coverRatio,
                  child: library.source.cover(work),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            work.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(color: wab.textColor),
          ),
          Text(
            [
              if (work.multiVolume) partsOf(LibraryStrings.of(context), work),
              if (work.author.isNotEmpty) work.author,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: wab.hintColor),
          ),
        ],
      ),
    );
  }
}

/// How many parts `work` is in: a series of the home's library is in
/// chapters, a work of the depot in volumes.
String partsOf(LibraryStrings words, Work work) =>
    (work.series != null ? words.chapters : words.volumes)(work.volumes.length);

/// A work being read, and where: which volume and page, on which device.
class _ReadingCard extends StatelessWidget {
  const _ReadingCard({
    required this.library,
    required this.work,
    required this.at,
  });

  static const height = 120.0;

  final Library library;
  final Work work;
  final Position at;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final text = Theme.of(context).textTheme;
    final words = LibraryStrings.of(context);
    // The library offers only positions in a volume the work has.
    final volume = work.volumes[at.volume];
    final elsewhere = at.device != library.progress.device;
    return SizedBox(
      width: 280,
      child: Material(
        color: wab.surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WAB_SECTION_BORDER_RADIUS),
          side: BorderSide(color: wab.lineColor.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openReader(
            context,
            library,
            work,
            volume: at.volume,
            page: at.page,
          ),
          child: Row(
            children: [
              SizedBox(
                width: height * _coverRatio,
                height: height,
                child: library.source.page(
                  work,
                  volume,
                  volume.cover,
                  thumb: true,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: WAB_PADDING_ALL,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        work.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                      Text(
                        [
                          if (work.multiVolume) volume.label,
                          words.pageOf(at.page, volume.pages),
                        ].join(' · '),
                        style: text.bodySmall?.copyWith(color: wab.hintColor),
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: volume.pages == 0 ? 0 : at.page / volume.pages,
                        color: wab.progressColor,
                        backgroundColor: wab.lineColor.withValues(alpha: 0.3),
                      ),
                      if (elsewhere) ...[
                        const SizedBox(height: 6),
                        Text(
                          words.onDevice(at.device),
                          style: text.bodySmall?.copyWith(
                            color: wab.accentColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openWork(BuildContext context, Library library, Work work) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkPage(library: library, work: work),
      ),
    );

/// A work's own page: what it is, where it is shelved, its volumes, and
/// where to go on reading, here or from another device. A work of the
/// home's library is opened first: its volumes, and where the person is.
class WorkPage extends StatefulWidget {
  const WorkPage({super.key, required this.library, required this.work});

  final Library library;
  final Work work;

  @override
  State<WorkPage> createState() => _WorkPageState();
}

class _WorkPageState extends State<WorkPage> {
  late Future<Work> _opened = widget.library.open(widget.work);

  Library get library => widget.library;

  @override
  Widget build(BuildContext context) => FutureBuilder<Work>(
    future: _opened,
    builder: (context, opened) => switch (opened) {
      AsyncSnapshot(hasData: true, :final data!) => _WorkView(
        library: library,
        work: data,
      ),
      AsyncSnapshot(hasError: true, :final error!) => Scaffold(
        appBar: AppBar(title: Text(widget.work.title)),
        body: Empty(
          icon: Icons.error_outline,
          title: LibraryStrings.of(context).why(error),
          body: LibraryStrings.of(context).backAgain,
        ),
        floatingActionButton: FloatingActionButton.extended(
          icon: const Icon(Icons.refresh),
          label: Text(LibraryStrings.of(context).tryAgain),
          onPressed: () => setState(() => _opened = library.open(widget.work)),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(widget.work.title)),
        body: const Center(child: CircularProgressIndicator()),
      ),
    },
  );
}

class _WorkView extends StatelessWidget {
  const _WorkView({required this.library, required this.work});

  final Library library;
  final Work work;

  /// Puts the work on what the person wants to read, or takes it off; why
  /// not, in words, if the library refuses.
  Future<void> _want(BuildContext context, bool on) async {
    final words = LibraryStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await library.want(work, on);
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(words.why(e))));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) {
      final wab = WabColors.of(context);
      final text = Theme.of(context).textTheme;
      final words = LibraryStrings.of(context);
      final here = library.here(work);
      final there = library.elsewhere(work);
      String where(Position p) => work.multiVolume
          ? words.pageIn(work.volumes[p.volume].label, words.page(p.page))
          : words.page(p.page);
      final facts = [
        if (work.author.isNotEmpty) (words.author, work.author),
        if (work.edition.isNotEmpty) (words.edition, work.edition),
        if (work.collection.isNotEmpty)
          (words.collection, work.collection.join(' › ')),
        if (work.langs.isNotEmpty)
          (words.languages, work.langs.join(words.and)),
        (
          words.pagesTurn,
          library.directionOf(work) == Direction.rtl
              ? words.rightToLeft
              : words.leftToRight,
        ),
      ];
      return Scaffold(
        appBar: AppBar(title: Text(work.title)),
        body: LayoutBuilder(
          builder: (context, box) {
            final narrow = box.maxWidth < narrowWidth;
            final cover = SizedBox(
              width: narrow ? 120 : 180,
              child: library.source.cover(work),
            );
            final about = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(work.title, style: text.headlineSmall),
                const SizedBox(height: 8),
                for (final (k, v) in facts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$k  ',
                            style: TextStyle(color: wab.hintColor),
                          ),
                          TextSpan(text: v),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.auto_stories),
                      label: Text(
                        work.volumes.isEmpty
                            ? words.nothingToRead
                            : here == null
                            ? words.read
                            : words.goOn(where(here)),
                      ),
                      onPressed: work.volumes.isEmpty
                          ? null
                          : () => openReader(context, library, work),
                    ),
                    if (there != null)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.devices),
                        label: Text(words.deviceAt(there.device, where(there))),
                        onPressed: () => openReader(
                          context,
                          library,
                          work,
                          volume: there.volume,
                          page: there.page,
                        ),
                      ),
                    if (library.wants(work) case final wanted?)
                      OutlinedButton.icon(
                        icon: Icon(
                          wanted
                              ? Icons.bookmark_added
                              : Icons.bookmark_add_outlined,
                        ),
                        label: Text(wanted ? words.wanted : words.wantToRead),
                        onPressed: () => _want(context, !wanted),
                      ),
                  ],
                ),
                if (library.unwritten(work) case final why?) ...[
                  const SizedBox(height: 12),
                  Text(
                    words.notKept(words.why(why)),
                    style: text.bodySmall?.copyWith(color: wab.hintColor),
                  ),
                  TextButton(
                    onPressed: library.leave,
                    child: Text(words.tryAgain),
                  ),
                ],
              ],
            );
            return ListView(
              padding: EdgeInsets.all(narrow ? 12 : 24),
              children: [
                if (narrow) ...[
                  Center(child: cover),
                  const SizedBox(height: 16),
                  about,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cover,
                      const SizedBox(width: 24),
                      Expanded(child: about),
                    ],
                  ),
                if (work.multiVolume) ...[
                  const SizedBox(height: 28),
                  SectionHeader(
                    title: work.series != null
                        ? words.chaptersHere
                        : words.volumesHere,
                    count: work.volumes.length,
                  ),
                  const SizedBox(height: 8),
                  for (final (n, v) in work.volumes.indexed)
                    ListTile(
                      title: Text(v.label),
                      subtitle: Text(
                        v.readable
                            ? words.pages(v.pages)
                            : v.pages < 1
                            ? words.noPages
                            : v.format == Format.epub
                            ? words.epub
                            : words.otherForm,
                      ),
                      trailing: here?.volume == n
                          ? Text(
                              words.page(here!.page),
                              style: TextStyle(color: wab.accentColor),
                            )
                          : null,
                      onTap: () =>
                          openReader(context, library, work, volume: n),
                    ),
                ],
              ],
            );
          },
        ),
      );
    },
  );
}
