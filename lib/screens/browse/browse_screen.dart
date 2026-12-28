import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/messages.dart';
import '../../core/theme.dart';
import '../../data/market.dart';
import '../../data/models.dart';
import '../../widgets/brand.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import 'filter_sheet.dart';

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final _words = TextEditingController();
  final _scroll = ScrollController();

  Search _search = const Search();
  List<Choice> _categories = const [];
  List<Choice> _campuses = const [];
  List<Listing> _found = const [];
  bool _isLoading = true;
  bool _hasMore = false;
  Object? _error;

  /// The items with a filled bookmark, and for whom and when they were loaded.
  Set<String> _saved = const {};
  String? _savedFor;

  /// Goes up with every new search, so a slow old answer is ignored.
  int _turn = 0;

  Market get _market => Scope.read(context).market;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _loadMore();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  /// Someone signed in or out, or came back from a page where they could save.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final me = Scope.of(context).session.id;
    final now = '$me ${VisibleTab.of(context)}';
    if (now == _savedFor) return;
    _savedFor = now;
    if (me == null) {
      _saved = const {};
    } else {
      _loadSaved();
    }
  }

  /// Bookmarks are extra: when they cannot load, the items still show.
  Future<void> _loadSaved() async {
    final asked = _savedFor;
    try {
      final saved = await _market.savedIds();
      if (mounted && asked == _savedFor) setState(() => _saved = saved);
    } catch (_) {}
  }

  Future<void> _toggleSaved(Listing listing) => withSignIn(context, () async {
    final wasSaved = _saved.contains(listing.id);
    wasSaved ? await _market.unsave(listing.id) : await _market.save(Scope.read(context).session.id!, listing.id);
    if (!mounted) return;
    setState(() => _saved = wasSaved ? ({..._saved}..remove(listing.id)) : {..._saved, listing.id});
  });

  @override
  void dispose() {
    _words.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _change(Search search) {
    _search = search;
    _refresh(clear: true);
  }

  Future<void> _refresh({bool clear = false}) async {
    final turn = ++_turn;
    setState(() {
      _isLoading = true;
      _error = null;
      if (clear) _found = const [];
    });
    try {
      final (found, categories, campuses) = await (
        _market.browse(_search),
        _categories.isEmpty ? _market.categories() : Future.value(_categories),
        _campuses.isEmpty ? _market.campuses() : Future.value(_campuses),
      ).wait;
      if (!mounted || turn != _turn) return;
      setState(() {
        _found = found;
        _categories = categories;
        _campuses = campuses;
        _hasMore = found.length == pageSize;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || turn != _turn) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore || _error != null) return;
    final turn = _turn;
    setState(() => _isLoading = true);
    try {
      final more = await _market.browse(_search, offset: _found.length);
      if (!mounted || turn != _turn) return;
      final known = {for (final item in _found) item.id};
      setState(() {
        _found = [..._found, ...more.where((item) => !known.contains(item.id))];
        _hasMore = more.length == pageSize;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || turn != _turn) return;
      setState(() {
        _hasMore = false;
        _isLoading = false;
      });
      showNote(context, messageFor(error));
    }
  }

  Future<void> _openFilters() async {
    final search = await showModalBottomSheet<Search>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => FilterSheet(search: _search, campuses: _campuses),
    );
    if (search != null) _change(search);
  }

  @override
  Widget build(BuildContext context) {
    final session = Scope.of(context).session;
    final side = pageSide(context);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _header(side)),
          if (session.account?.isSuspended ?? false)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 16, side, 0),
              sliver: const SliverToBoxAdapter(
                child: Notice(
                  isBad: true,
                  icon: Icons.block,
                  text: 'Your account is suspended. You can look around, but you cannot sell, offer or chat.',
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 12, side, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Heading(_search.sortBy.label)),
                      TextButton.icon(
                        onPressed: _campuses.isEmpty ? null : _openFilters,
                        icon: const Icon(Icons.tune, size: 20),
                        label: Text(
                          _search.filterCount == 0 ? 'Filter and sort' : 'Filter and sort (${_search.filterCount})',
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      _kindChip('New and used', const {}),
                      _kindChip('New', const {Condition.isNew}),
                      _kindChip('Used', Condition.used),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            SliverToBoxAdapter(
              child: ErrorNote(error: _error!, onRetry: _refresh),
            )
          else if (_found.isEmpty && !_isLoading)
            SliverToBoxAdapter(child: _nothing())
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 16, side, 24),
              sliver: SliverGrid.builder(
                gridDelegate: listingGrid(context),
                itemCount: _found.length,
                itemBuilder: (_, index) {
                  final item = _found[index];
                  final isMine = item.sellerId == session.id;
                  return ListingTile(
                    item,
                    isSaved: _saved.contains(item.id),
                    onSave: isMine ? null : () => _toggleSaved(item),
                  );
                },
              ),
            ),
          if (_isLoading && _error == null) const SliverToBoxAdapter(child: Waiting()),
        ],
      ),
    );
  }

  Widget _kindChip(String label, Set<Condition> conditions) => ChoiceChip(
    label: Text(label),
    selected: setEquals(_search.conditions, conditions),
    showCheckmark: false,
    onSelected: (_) => _change(_search.withConditions(conditions)),
  );

  /// The name, the search and the categories. On wide screens the name is in
  /// the menu above, and the categories stand next to the search.
  Widget _header(double side) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= wideScreen;
    final title = Semantics(
      header: true,
      child: Text(
        'Find what you need on campus',
        style: (width >= 1100 ? theme.textTheme.headlineLarge : theme.textTheme.headlineSmall)?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          height: 1.15,
        ),
      ),
    );
    final search = TextField(
      controller: _words,
      textInputAction: TextInputAction.search,
      onSubmitted: (words) => _change(_search.withWords(words)),
      decoration: InputDecoration(
        hintText: 'Search for a book, a lamp, a phone...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: ListenableBuilder(
          listenable: _words,
          builder: (_, _) => _words.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Clear the search',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _words.clear();
                    _change(_search.withWords(''));
                  },
                ),
        ),
      ),
    );

    return ColoredBox(
      color: Shades.header(context),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(top: isWide ? 20 : 12, bottom: 16),
          child: width >= 1100
              ? Padding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [title, const SizedBox(height: 16), search],
                        ),
                      ),
                      const SizedBox(width: 32),
                      SizedBox(width: math.min(588, 84.0 * (_categories.length + 1)), child: _categoryRow(0)),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: side),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isWide) const Padding(padding: EdgeInsets.only(bottom: 10), child: BrandRow()),
                          title,
                          const SizedBox(height: 14),
                          search,
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _categoryRow(side - 8),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _categoryRow(double side) => SizedBox(
    height: 64 + MediaQuery.textScalerOf(context).scale(20),
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: side),
      children: [
        _CategoryButton('All', _search.categoryId == null, () => _change(_search.withCategory(null))),
        for (final category in _categories)
          _CategoryButton(
            category.name,
            _search.categoryId == category.id,
            () => _change(_search.withCategory(category.id)),
          ),
      ],
    ),
  );

  Widget _nothing() {
    final isFiltered = _search.words.isNotEmpty || _search.categoryId != null || _search.filterCount > 0;
    return isFiltered
        ? EmptyNote(
            icon: Icons.search_off,
            title: 'Nothing matches',
            text: 'Try fewer words or filters.',
            action: OutlinedButton(
              onPressed: () {
                _words.clear();
                _change(const Search());
              },
              child: const Text('Show all items'),
            ),
          )
        : EmptyNote(
            icon: Icons.sell_outlined,
            title: 'Nothing is on sale yet',
            text: 'Be the first: a book you finished or a lamp you no longer need.',
            action: FilledButton(onPressed: () => context.push('/sell'), child: const Text('Sell something')),
          );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton(this.name, this.isOn, this.onTap);
  final String name;
  final bool isOn;
  final VoidCallback onTap;

  /// Admins can add categories, so one without its own picture is normal.
  static const _icons = {
    'All': Icons.apps,
    'Books': Icons.menu_book_outlined,
    'Clothing': Icons.checkroom_outlined,
    'Electronics': Icons.devices_outlined,
    'Furniture': Icons.chair_outlined,
    'Kitchen': Icons.soup_kitchen_outlined,
  };

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      selected: isOn,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: MediaQuery.textScalerOf(context).scale(84).clamp(84, 140),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: isOn ? Colors.white : Shades.headerTile(context),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(_icons[name] ?? Icons.category_outlined, color: isOn ? Shades.indigo : Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: isOn ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
