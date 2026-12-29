import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/messages.dart';
import '../../data/market.dart';
import '../../data/models.dart';
import '../../widgets/brand.dart';
import '../../widgets/common.dart';
import '../../widgets/market_widgets.dart';
import '../../widgets/scope.dart';
import 'filter_sheet.dart';
import '../../core/words.dart';

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final _words = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();

  /// On phones the search field opens with a button.
  bool _isSearching = false;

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
    _searchFocus.dispose();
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
    final isWide = MediaQuery.sizeOf(context).width >= wideScreen;

    return PageName(
      '',
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _header(side)),
            if (session.account?.isSuspended ?? false)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 0, side, 16),
                sliver: SliverToBoxAdapter(
                  child: Notice(
                    isBad: true,
                    icon: Icons.block,
                    text: tr('Your account is suspended. You can look around, but you cannot sell, offer or chat.'),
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
                padding: EdgeInsets.fromLTRB(isWide ? side : 0, 0, isWide ? side : 0, 24),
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
      ),
    );
  }

  Widget _kindChip(String label, Set<Condition> conditions) => ChoiceChip(
    label: Text(label),
    selected: setEquals(_search.conditions, conditions),
    showCheckmark: false,
    onSelected: (_) => _change(_search.withConditions(conditions)),
  );

  /// The name, what the app is, the search, the categories and the filters. On
  /// wide screens the name is in the menu above.
  Widget _header(double side) {
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= wideScreen;
    final isSearchShown = isWide || _isSearching || _search.words.isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(side, isWide ? 24 : 8, side, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isWide)
                  BrandRow(
                    actions: [
                      IconButton(
                        tooltip: isSearchShown ? tr('Close the search') : tr('Search'),
                        icon: Icon(isSearchShown ? Icons.close : Icons.search),
                        onPressed: () => _openSearch(!isSearchShown),
                      ),
                    ],
                  ),
                if (isSearchShown && !isWide) Padding(padding: const EdgeInsets.only(top: 10), child: _searchField()),
                Padding(
                  padding: EdgeInsets.only(top: isWide ? 0 : 18, bottom: isWide ? 16 : 10),
                  child: Heading(
                    tr('Find what you need on campus'),
                    style: width >= 1100
                        ? text.displayMedium
                        : isWide
                        ? text.displaySmall
                        : text.headlineLarge,
                  ),
                ),
              ],
            ),
          ),
          if (isWide)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Row(
                children: [
                  Expanded(child: _categoryRow(0)),
                  const SizedBox(width: 24),
                  SizedBox(width: 360, child: _searchField()),
                ],
              ),
            )
          else
            _categoryRow(side),
          Padding(
            padding: EdgeInsets.fromLTRB(side, isWide ? 12 : 4, side, 12),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    children: [
                      _kindChip(tr('New and used'), const {}),
                      _kindChip(tr('New'), const {Condition.isNew}),
                      _kindChip(tr('Used'), Condition.used),
                    ],
                  ),
                ),
                _filterButton(isWide),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterButton(bool isWide) {
    final count = _search.filterCount;
    final label = count == 0 ? tr('Filter and sort') : tr('Filter and sort ({0})', [count]);
    final press = _campuses.isEmpty ? null : _openFilters;
    if (isWide) return TextButton.icon(onPressed: press, icon: const Icon(Icons.tune, size: 20), label: Text(label));
    return IconButton(
      tooltip: label,
      onPressed: press,
      icon: Badge(
        isLabelVisible: count > 0,
        label: ExcludeSemantics(child: Text('$count')),
        child: const Icon(Icons.tune),
      ),
    );
  }

  void _openSearch(bool isOpen) {
    setState(() => _isSearching = isOpen);
    if (isOpen) {
      // Ready to type at once, also for people who use a screen reader.
      WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
      return;
    }
    _words.clear();
    if (_search.words.isNotEmpty) _change(_search.withWords(''));
  }

  Widget _searchField() => TextField(
    controller: _words,
    focusNode: _searchFocus,
    textInputAction: TextInputAction.search,
    onSubmitted: (words) => _change(_search.withWords(words)),
    decoration: InputDecoration(
      hintText: tr('Search for a book, a lamp, a phone'),
      prefixIcon: const Icon(Icons.search),
      suffixIcon: ListenableBuilder(
        listenable: _words,
        builder: (_, _) => _words.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                tooltip: tr('Clear the search'),
                icon: const Icon(Icons.close),
                onPressed: () {
                  _words.clear();
                  _change(_search.withWords(''));
                },
              ),
      ),
    ),
  );

  Widget _categoryRow(double side) => SizedBox(
    height: 28 + MediaQuery.textScalerOf(context).scale(22),
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: side),
      children: [
        _CategoryTab(tr('All'), _search.categoryId == null, () => _change(_search.withCategory(null))),
        for (final category in _categories)
          _CategoryTab(
            category.label,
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
            title: tr('Nothing matches'),
            text: tr('Try fewer words or filters.'),
            action: OutlinedButton(
              onPressed: () {
                _words.clear();
                _change(const Search());
              },
              child: Text(tr('Show all items')),
            ),
          )
        : EmptyNote(
            icon: Icons.sell_outlined,
            title: tr('Nothing is on sale yet'),
            text: tr('Be the first: a book you finished or a lamp you no longer need.'),
            action: FilledButton(onPressed: () => context.push('/sell'), child: Text(tr('Sell something'))),
          );
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab(this.name, this.isOn, this.onTap);
  final String name;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isOn,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.only(right: 22),
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(width: 2, color: isOn ? colors.onSurface : Colors.transparent)),
              ),
              child: Text(
                name,
                style: TextStyle(
                  color: isOn ? colors.onSurface : colors.onSurfaceVariant,
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: isOn ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
