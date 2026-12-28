import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/messages.dart';
import '../../core/theme.dart';
import '../../data/market.dart';
import '../../data/models.dart';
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
    final theme = Theme.of(context);
    final session = Scope.of(context).session;
    final side = ((MediaQuery.sizeOf(context).width - 1200) / 2).clamp(16.0, 400.0);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: ColoredBox(
              color: Shades.board,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(side, 16, side, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'CampusCart',
                                style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                              ),
                            ),
                          ),
                          if (!session.isSignedIn)
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: Colors.white),
                              onPressed: () => context.push('/sign-in'),
                              child: const Text('Sign in'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Buy and sell used things with other UR students.',
                        style: TextStyle(color: Color(0xFFD9E8E0)),
                      ),
                      const SizedBox(height: 14),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: TextField(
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
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
          SliverToBoxAdapter(
            child: SizedBox(
              height: 64,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: side, vertical: 8),
                children: [
                  _chip('All', _search.categoryId == null, () => _change(_search.withCategory(null))),
                  for (final category in _categories)
                    _chip(
                      category.name,
                      _search.categoryId == category.id,
                      () => _change(_search.withCategory(category.id)),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: side),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Text(_search.sortBy.label, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                  ),
                  TextButton.icon(
                    onPressed: _campuses.isEmpty ? null : _openFilters,
                    icon: const Icon(Icons.tune, size: 20),
                    label: Text(
                      _search.filterCount == 0 ? 'Filter and sort' : 'Filter and sort (${_search.filterCount})',
                    ),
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
              padding: EdgeInsets.fromLTRB(side, 8, side, 24),
              sliver: SliverGrid.builder(
                gridDelegate: listingGrid(context),
                itemCount: _found.length,
                itemBuilder: (_, index) => ListingTile(_found[index]),
              ),
            ),
          if (_isLoading && _error == null) const SliverToBoxAdapter(child: Waiting()),
        ],
      ),
    );
  }

  Widget _chip(String label, bool isOn, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(label: Text(label), selected: isOn, showCheckmark: false, onSelected: (_) => onTap()),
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
