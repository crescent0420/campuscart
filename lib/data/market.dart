import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/words.dart';
import 'models.dart';

enum SortBy {
  newest('Newest first'),
  cheapest('Lowest price'),
  dearest('Highest price');

  const SortBy(this._label);
  final String _label;
  String get label => tr(_label);
}

/// What the buyer is looking for on the browse page.
class Search {
  const Search({
    this.words = '',
    this.categoryId,
    this.campusId,
    this.conditions = const {},
    this.minPrice,
    this.maxPrice,
    this.sortBy = SortBy.newest,
  });

  final String words;
  final String? categoryId;
  final String? campusId;
  final Set<Condition> conditions;
  final int? minPrice;
  final int? maxPrice;
  final SortBy sortBy;

  /// How many filters are on, for the number on the filter button. The words
  /// and the category are visible on the page itself, so they do not count.
  int get filterCount =>
      (campusId == null ? 0 : 1) + (conditions.isEmpty ? 0 : 1) + (minPrice == null && maxPrice == null ? 0 : 1);

  Search withWords(String words) => _copy(words: words, categoryId: categoryId);
  Search withCategory(String? categoryId) => _copy(words: words, categoryId: categoryId);
  Search withConditions(Set<Condition> conditions) =>
      _copy(words: words, categoryId: categoryId, conditions: conditions);

  Search _copy({required String words, required String? categoryId, Set<Condition>? conditions}) => Search(
    words: words,
    categoryId: categoryId,
    campusId: campusId,
    conditions: conditions ?? this.conditions,
    minPrice: minPrice,
    maxPrice: maxPrice,
    sortBy: sortBy,
  );
}

/// The fields of the listing form.
class ListingDraft {
  const ListingDraft({
    required this.title,
    required this.description,
    required this.faults,
    required this.categoryId,
    required this.condition,
    required this.price,
    required this.campusId,
    required this.meetingPlace,
  });

  final String title;
  final String description;
  final String faults;
  final String categoryId;
  final Condition condition;
  final int price;
  final String campusId;
  final String meetingPlace;

  Json toJson() => {
    'title': title.trim(),
    'description': description.trim(),
    'faults': faults.trim(),
    'category_id': categoryId,
    'condition': condition.code,
    'price_rwf': price,
    'campus_id': campusId,
    'meeting_place': meetingPlace.trim(),
  };
}

/// A photo the person chose, already made smaller.
class NewPhoto {
  const NewPhoto(this.bytes, this.type);
  final Uint8List bytes;

  /// `image/jpeg`, `image/png` or `image/webp`.
  final String type;

  String get ending => type == 'image/jpeg' ? 'jpg' : type.split('/').last;
}

enum Bucket {
  listings('listing-photos'),
  profiles('profile-photos');

  const Bucket(this.id);
  final String id;
}

const pageSize = 20;

/// Every request the app makes about the market. The rules live in the
/// database; this class only asks. The requests are explained in docs/api.md.
class Market {
  Market(this._client);
  final SupabaseClient _client;

  static const _card =
      'id,title,price_rwf,condition,status,seller_id,expires_at,created_at,campus:campuses(name),photos:listing_photos(path,position)';

  Future<List<Json>> _call(String name, [Json fields = const {}]) async {
    final answer = await _client.rpc(name, params: fields);
    return answer is List ? answer.cast<Json>() : const [];
  }

  Future<void> _do(String name, Json fields) async => _client.rpc(name, params: fields);
  Future<String> _make(String name, Json fields) async => await _client.rpc(name, params: fields) as String;

  // Lists -------------------------------------------------------------------

  Future<List<Choice>> campuses({bool all = false}) => _choices('campuses', all);
  Future<List<Choice>> categories({bool all = false}) => _choices('categories', all);

  Future<List<Choice>> _choices(String table, bool all) async {
    var query = _client.from(table).select('id,name,is_active,position');
    if (!all) query = query.eq('is_active', true);
    return [for (final row in await query.order('position', ascending: true)) Choice.fromJson(row)];
  }

  // Browsing ----------------------------------------------------------------

  Future<List<Listing>> browse(Search search, {int offset = 0}) async {
    var query = _client
        .from('listings')
        .select(_card)
        .eq('photos.position', 1)
        .eq('status', 'on_sale')
        .gt('expires_at', 'now');
    if (search.words.trim().isNotEmpty) {
      query = query.textSearch('search', search.words.trim(), config: 'simple', type: TextSearchType.websearch);
    }
    if (search.categoryId != null) query = query.eq('category_id', search.categoryId!);
    if (search.campusId != null) query = query.eq('campus_id', search.campusId!);
    if (search.conditions.isNotEmpty) {
      query = query.inFilter('condition', [for (final c in search.conditions) c.code]);
    }
    if (search.minPrice != null) query = query.gte('price_rwf', search.minPrice!);
    if (search.maxPrice != null) query = query.lte('price_rwf', search.maxPrice!);
    final sorted = switch (search.sortBy) {
      SortBy.newest => query.order('created_at', ascending: false),
      SortBy.cheapest => query.order('price_rwf', ascending: true),
      SortBy.dearest => query.order('price_rwf', ascending: false),
    };
    final rows = await sorted.order('id', ascending: true).range(offset, offset + pageSize - 1);
    return rows.map(Listing.fromJson).toList();
  }

  /// The item page, or null when it does not exist or is not for this person.
  Future<Listing?> listing(String id) async {
    final row = await _client
        .from('listings')
        .select(
          '*,category:categories(name),campus:campuses(name),photos:listing_photos(path,position),'
          'price_changes(old_price_rwf,new_price_rwf,created_at),'
          'seller:profiles!listings_seller_id_fkey(id,full_name,photo_path,sales_count,rating_count,rating_average,created_at)',
        )
        .eq('id', id)
        .order('created_at', referencedTable: 'price_changes', ascending: true)
        .maybeSingle();
    return row == null ? null : Listing.fromJson(row);
  }

  Future<Profile?> profile(String id) async {
    final row = await _client
        .from('profiles')
        .select(
          'id,full_name,photo_path,campus_id,sales_count,rating_count,rating_average,created_at,campus:campuses(name)',
        )
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }

  Future<List<Rating>> ratings(String memberId) async {
    final rows = await _client
        .from('ratings')
        .select('stars,comment,created_at,rater:profiles!ratings_rater_id_fkey(full_name)')
        .eq('rated_id', memberId)
        .order('created_at', ascending: false)
        .limit(pageSize);
    return rows.map(Rating.fromJson).toList();
  }

  Future<List<Listing>> onSaleBy(String memberId) async {
    final rows = await _client
        .from('listings')
        .select(_card)
        .eq('photos.position', 1)
        .eq('seller_id', memberId)
        .eq('status', 'on_sale')
        .gt('expires_at', 'now')
        .order('created_at', ascending: false);
    return rows.map(Listing.fromJson).toList();
  }

  // Saved items -------------------------------------------------------------

  /// Newest first. An entry is null when that item can no longer be seen.
  Future<List<(String, Listing?)>> saved() async {
    final rows = await _client
        .from('saved_listings')
        .select('listing_id,listing:listings($_card)')
        .order('created_at', ascending: false);
    return [
      for (final row in rows)
        (row['listing_id'] as String, row['listing'] == null ? null : Listing.fromJson(row['listing'] as Json)),
    ];
  }

  Future<Set<String>> savedIds() async => {
    for (final row in await _client.from('saved_listings').select('listing_id')) row['listing_id'] as String,
  };

  Future<bool> isSaved(String listingId) async =>
      (await _client.from('saved_listings').select('listing_id').eq('listing_id', listingId)).isNotEmpty;

  Future<void> save(String me, String listingId) =>
      _client.from('saved_listings').upsert({'member_id': me, 'listing_id': listingId}, ignoreDuplicates: true);

  Future<void> unsave(String listingId) => _client.from('saved_listings').delete().eq('listing_id', listingId);

  // Photos ------------------------------------------------------------------

  String photoUrl(String path, {Bucket bucket = Bucket.listings}) => _client.storage.from(bucket.id).getPublicUrl(path);

  /// Uploads into the member's own folder and returns the path.
  Future<String> upload(String me, NewPhoto photo, {Bucket bucket = Bucket.listings}) async {
    final random = Random.secure();
    final name = [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    final path = '$me/$name.${photo.ending}';
    await _client.storage
        .from(bucket.id)
        .uploadBinary(
          path,
          photo.bytes,
          fileOptions: FileOptions(contentType: photo.type, cacheControl: '31536000'),
        );
    return path;
  }

  /// Deletes uploads that are not used anywhere. Used photos stay by rule.
  Future<void> forgetUploads(List<String> paths, {Bucket bucket = Bucket.listings}) async {
    if (paths.isNotEmpty) await _client.storage.from(bucket.id).remove(paths);
  }

  // Selling -----------------------------------------------------------------

  Future<List<Listing>> myListings(String me) async {
    final rows = await _client
        .from('listings')
        .select('$_card,offers(count)')
        .eq('photos.position', 1)
        .eq('offers.status', 'open')
        .gt('offers.expires_at', 'now')
        .eq('seller_id', me)
        .order('created_at', ascending: false);
    return rows.map(Listing.fromJson).toList();
  }

  Future<String> createListing(ListingDraft draft, List<String> photoPaths) =>
      _make('create_listing', {...draft.toJson(), 'photo_paths': photoPaths});

  Future<void> editListing(String id, Json changes) async {
    if (changes.isEmpty) return;
    final rows = await _client.from('listings').update(changes).eq('id', id).select('id');
    if (rows.isEmpty) {
      throw const PostgrestException(message: 'LISTING_NOT_FOUND', code: 'P0001');
    }
  }

  Future<void> setPhotos(String id, List<String> photoPaths) =>
      _do('set_listing_photos', {'listing_id': id, 'photo_paths': photoPaths});
  Future<void> hide(String id) => _do('hide_listing', {'listing_id': id});
  Future<void> relist(String id) => _do('relist_listing', {'listing_id': id});

  // Offers and sales --------------------------------------------------------

  Future<List<Offer>> offersOn(String listingId) async {
    final rows = await _client
        .from('offers')
        .select(
          'id,amount_rwf,status,expires_at,created_at,'
          'buyer:profiles!offers_buyer_id_fkey(id,full_name,photo_path,rating_count,rating_average)',
        )
        .eq('listing_id', listingId)
        .order('created_at', ascending: false);
    return rows.map(Offer.fromJson).toList();
  }

  Future<List<Offer>> myOffers(String me, {String? listingId}) async {
    var query = _client
        .from('offers')
        .select('id,amount_rwf,status,expires_at,created_at,listing:listings($_card)')
        .eq('buyer_id', me);
    if (listingId != null) query = query.eq('listing_id', listingId);
    final rows = await query.order('created_at', ascending: false).limit(50);
    return rows.map(Offer.fromJson).toList();
  }

  Future<String> makeOffer(String listingId, int amount) =>
      _make('make_offer', {'listing_id': listingId, 'amount_rwf': amount});
  Future<void> withdrawOffer(String id) => _do('withdraw_offer', {'offer_id': id});
  Future<void> declineOffer(String id) => _do('decline_offer', {'offer_id': id});
  Future<String> acceptOffer(String id) => _make('accept_offer', {'offer_id': id});

  /// Whether this member is the buyer of the item. An accepted offer is not
  /// enough, because the sale can be cancelled later.
  Future<bool> isBuyerOf(String listingId, String me) async {
    final rows = await _client
        .from('sales')
        .select('id')
        .eq('listing_id', listingId)
        .eq('buyer_id', me)
        .neq('status', 'cancelled')
        .limit(1);
    return rows.isNotEmpty;
  }

  Future<List<Sale>> mySales(String me) async {
    final rows = await _client
        .from('sales')
        .select(
          'id,price_rwf,status,handed_over_at,completed_at,cancel_reason,'
          'listing:listings($_card,meeting_place),'
          'seller:profiles!sales_seller_id_fkey(id,full_name),'
          'buyer:profiles!sales_buyer_id_fkey(id,full_name),ratings(rater_id,stars)',
        )
        .or('seller_id.eq.$me,buyer_id.eq.$me')
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(Sale.fromJson).toList();
  }

  Future<void> cancelSale(String id, String reason) => _do('cancel_sale', {'sale_id': id, 'reason': reason});
  Future<void> markHandedOver(String id) => _do('mark_handed_over', {'sale_id': id});
  Future<void> confirmReceived(String id) => _do('confirm_received', {'sale_id': id});
  Future<void> rate(String saleId, int stars, String comment) =>
      _do('rate_sale', {'sale_id': saleId, 'stars': stars, 'comment': comment});

  // Chat --------------------------------------------------------------------

  static const _chat =
      'id,last_message_at,buyer_read_at,seller_read_at,listing:listings(id,title,price_rwf,status,expires_at),'
      'seller:profiles!conversations_seller_id_fkey(id,full_name,photo_path),'
      'buyer:profiles!conversations_buyer_id_fkey(id,full_name,photo_path),messages(body,sender_id)';

  /// Chats that have at least one message, the latest first.
  Future<List<Conversation>> conversations(String me) async {
    final rows = await _client
        .from('conversations')
        .select(_chat)
        .or('seller_id.eq.$me,buyer_id.eq.$me')
        .not('last_message_at', 'is', null)
        .order('created_at', referencedTable: 'messages', ascending: false)
        .limit(1, referencedTable: 'messages')
        .order('last_message_at', ascending: false)
        .limit(100);
    return rows.map(Conversation.fromJson).toList();
  }

  Future<Conversation?> conversation(String id) async {
    final row = await _client
        .from('conversations')
        .select(_chat)
        .eq('id', id)
        .limit(1, referencedTable: 'messages')
        .maybeSingle();
    return row == null ? null : Conversation.fromJson(row);
  }

  Future<String> openConversation(String listingId) => _make('open_conversation', {'listing_id': listingId});

  Future<String> openSaleConversation(String saleId) => _make('open_sale_conversation', {'sale_id': saleId});

  /// Newest first; [before] loads older ones.
  Future<List<Message>> messages(String conversationId, {DateTime? before}) async {
    var query = _client
        .from('messages')
        .select('id,conversation_id,sender_id,body,created_at')
        .eq('conversation_id', conversationId);
    if (before != null) query = query.lt('created_at', before.toUtc().toIso8601String());
    final rows = await query.order('created_at', ascending: false).limit(50);
    return rows.map(Message.fromJson).toList();
  }

  Future<void> sendMessage(String conversationId, String body) =>
      _do('send_message', {'conversation_id': conversationId, 'body': body});
  Future<void> markRead(String conversationId) => _do('mark_conversation_read', {'conversation_id': conversationId});

  /// Calls [onMessage] for each new message in the member's chats, and
  /// [onConnected] each time the live connection starts or comes back.
  /// The answer stops listening.
  Future<void> Function() listen({required void Function(Message) onMessage, required void Function() onConnected}) {
    final channel = _client
        .channel('my-messages')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (change) => onMessage(Message.fromJson(change.newRecord)),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) onConnected();
        });
    return () async => _client.removeChannel(channel);
  }

  // Profile, blocks and reports ----------------------------------------------

  Future<void> editProfile(String me, Json changes) => _client.from('profiles').update(changes).eq('id', me);

  Future<List<Profile>> blocked() async {
    final rows = await _client
        .from('blocks')
        .select('member:profiles!blocks_blocked_id_fkey(id,full_name,photo_path)')
        .order('created_at', ascending: false);
    return [for (final row in rows) Profile.fromJson(row['member'] as Json)];
  }

  Future<void> block(String me, String memberId) =>
      _client.from('blocks').upsert({'blocker_id': me, 'blocked_id': memberId}, ignoreDuplicates: true);
  Future<void> unblock(String memberId) => _client.from('blocks').delete().eq('blocked_id', memberId);

  /// [about] is `listing`, `member`, `conversation` or `sale`.
  Future<void> report(String about, String id, String reason, String details) =>
      _do('send_report', {'about': about, 'target_id': id, 'reason': reason, 'details': details});

  // Admin -------------------------------------------------------------------

  Future<Figures> figures() async => Figures.fromJson((await _call('dashboard_figures')).single);

  Future<List<Report>> openReports() async {
    final rows = await _client
        .from('reports')
        .select(
          '*,reporter:profiles!reports_reporter_id_fkey(id,full_name),member:profiles!reports_member_id_fkey(id,full_name),'
          'listing:listings(id,title,status,seller_id),sale:sales(id,status,seller_id,buyer_id),'
          'conversation:conversations(id,seller_id,buyer_id)',
        )
        .eq('status', 'open')
        .order('created_at', ascending: true)
        .limit(100);
    return rows.map(Report.fromJson).toList();
  }

  Future<void> closeReport(String id, {required bool upheld, required String reason}) =>
      _do('close_report', {'report_id': id, 'upheld': upheld, 'reason': reason});
  Future<void> removeListing(String id, String reason) => _do('remove_listing', {'listing_id': id, 'reason': reason});

  Future<List<MemberRow>> members({String search = '', bool suspendedOnly = false}) async => [
    for (final row in await _call('admin_members', {'search': search, 'suspended_only': suspendedOnly}))
      MemberRow.fromJson(row),
  ];

  Future<void> suspend(String memberId, String reason) =>
      _do('suspend_member', {'member_id': memberId, 'reason': reason});
  Future<void> restore(String memberId, String reason) =>
      _do('restore_member', {'member_id': memberId, 'reason': reason});

  Future<List<AdminAction>> adminLog() async {
    final rows = await _client
        .from('admin_actions')
        .select('action,reason,created_at,admin:profiles!admin_actions_admin_id_fkey(full_name)')
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(AdminAction.fromJson).toList();
  }

  /// [table] is `campuses` or `categories`. Entries are switched off, never
  /// deleted, because old listings still use them.
  Future<void> addChoice(String table, String name, int position) => _client.from(table).insert({
    'name': name.trim(),
    'position': position,
    if (table == 'categories')
      'slug': name.trim().toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), ''),
  });
  Future<void> editChoice(String table, String id, Json changes) => _client.from(table).update(changes).eq('id', id);
}
