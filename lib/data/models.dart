/// The rows the app reads, as described in docs/api.md.
library;

import '../core/words.dart';

typedef Json = Map<String, dynamic>;

DateTime? _time(Object? value) => value == null ? null : DateTime.parse(value as String);

List<T> _list<T>(Object? value, T Function(Json) read) => [
  for (final row in (value as List?) ?? const []) read(row as Json),
];

/// The signed-in member. Only they can see their role and suspension.
class Account {
  const Account({
    required this.id,
    required this.fullName,
    required this.role,
    this.suspendedAt,
    this.wantsUpdates = true,
    this.language = 'en',
  });

  Account.fromJson(Json json)
    : id = json['id'],
      fullName = json['full_name'],
      role = json['role'],
      suspendedAt = _time(json['suspended_at']),
      wantsUpdates = json['wants_updates'] ?? true,
      language = json['language'] ?? 'en';

  final String id;
  final String fullName;
  final String role;
  final DateTime? suspendedAt;

  /// Emails about new offers and unread messages.
  final bool wantsUpdates;

  /// The language of those emails.
  final String language;

  bool get isAdmin => role == 'admin' && suspendedAt == null;
  bool get isSuspended => suspendedAt != null;
}

/// A campus or a category.
class Choice {
  const Choice({required this.id, required this.name, this.isActive = true, this.position = 0});

  Choice.fromJson(Json json)
    : id = json['id'],
      name = json['name'],
      isActive = json['is_active'] ?? true,
      position = json['position'] ?? 0;

  final String id;
  final String name;
  final bool isActive;
  final int position;

  /// The name for buyers and sellers. A name that an admin added later has no
  /// translation and stays as it is.
  String get label => tr(name);
}

class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    this.photoPath,
    this.campusId,
    this.campusName,
    this.salesCount = 0,
    this.ratingCount = 0,
    this.ratingAverage,
    this.createdAt,
  });

  Profile.fromJson(Json json)
    : id = json['id'] ?? '',
      fullName = json['full_name'],
      photoPath = json['photo_path'],
      campusId = json['campus_id'],
      campusName = json['campus']?['name'],
      salesCount = json['sales_count'] ?? 0,
      ratingCount = json['rating_count'] ?? 0,
      ratingAverage = (json['rating_average'] as num?)?.toDouble(),
      createdAt = _time(json['created_at']);

  final String id;
  final String fullName;
  final String? photoPath;
  final String? campusId;
  final String? campusName;
  final int salesCount;
  final int ratingCount;
  final double? ratingAverage;
  final DateTime? createdAt;
}

enum Condition {
  isNew('new', 'New'),
  likeNew('like_new', 'Like new'),
  good('good', 'Good'),
  fair('fair', 'Fair'),
  worn('worn', 'Worn');

  const Condition(this.code, this._label);
  final String code;
  final String _label;
  String get label => tr(_label);

  /// Everything that is not new is used, also when it looks like new.
  static final used = values.where((c) => c.isUsed).toSet();
  bool get isUsed => this != isNew;
  String get kind => tr(isUsed ? 'Used' : 'New');
  String get fullLabel => switch (this) {
    isNew => tr('New'),
    likeNew => tr('Used, like new'),
    good => tr('Used, good'),
    fair => tr('Used, fair'),
    worn => tr('Used, worn'),
  };

  static Condition of(String code) => values.firstWhere((c) => c.code == code);
}

enum ListingStatus {
  onSale('on_sale', 'On sale'),
  reserved('reserved', 'Reserved'),
  sold('sold', 'Sold'),
  hidden('hidden', 'Hidden'),
  expired('expired', 'Expired'),
  removed('removed', 'Removed');

  const ListingStatus(this.code, this._label);
  final String code;
  final String _label;
  String get label => tr(_label);

  static ListingStatus of(String code) => values.firstWhere((s) => s.code == code);
}

class PriceChange {
  PriceChange.fromJson(Json json)
    : oldPrice = json['old_price_rwf'],
      newPrice = json['new_price_rwf'],
      at = DateTime.parse(json['created_at']);

  final int oldPrice;
  final int newPrice;
  final DateTime at;
}

/// A listing. Lists load only some fields; the item page loads all of them.
class Listing {
  Listing.fromJson(Json json)
    : id = json['id'],
      title = json['title'],
      price = json['price_rwf'] ?? 0,
      status = ListingStatus.of(json['status'] ?? 'on_sale'),
      condition = Condition.of(json['condition'] ?? 'good'),
      description = json['description'] ?? '',
      faults = json['faults'] ?? '',
      meetingPlace = json['meeting_place'] ?? '',
      sellerId = json['seller_id'] ?? '',
      categoryId = json['category_id'] ?? '',
      campusId = json['campus_id'] ?? '',
      _categoryName = json['category']?['name'] ?? '',
      campusName = json['campus']?['name'] ?? '',
      createdAt = _time(json['created_at']),
      expiresAt = _time(json['expires_at']),
      seller = json['seller'] == null ? null : Profile.fromJson(json['seller']),
      openOffers = ((json['offers'] as List?)?.firstOrNull as Json?)?['count'] ?? 0,
      photoPaths = [
        for (final photo
            in ((json['photos'] as List?) ?? const []).cast<Json>().toList()
              ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int)))
          photo['path'] as String,
      ],
      priceChanges = _list(json['price_changes'], PriceChange.fromJson);

  final String id;
  final String title;
  final int price;
  final ListingStatus status;
  final Condition condition;
  final String description;
  final String faults;
  final String meetingPlace;
  final String sellerId;
  final String categoryId;
  final String campusId;
  final String _categoryName;
  String get categoryName => tr(_categoryName);
  final String campusName;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final Profile? seller;
  final int openOffers;
  final List<String> photoPaths;
  final List<PriceChange> priceChanges;

  /// The clean-up runs every few minutes, so also look at the date.
  bool get isOnSale => status == ListingStatus.onSale && (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  ListingStatus get shownStatus => status == ListingStatus.onSale && !isOnSale ? ListingStatus.expired : status;
}

class Offer {
  Offer.fromJson(Json json)
    : id = json['id'],
      amount = json['amount_rwf'],
      _status = json['status'],
      expiresAt = DateTime.parse(json['expires_at']),
      createdAt = DateTime.parse(json['created_at']),
      listing = json['listing'] == null ? null : Listing.fromJson(json['listing']),
      buyer = json['buyer'] == null ? null : Profile.fromJson(json['buyer']);

  final String id;
  final int amount;
  final String _status;
  final DateTime expiresAt;
  final DateTime createdAt;
  final Listing? listing;
  final Profile? buyer;

  bool get isOpen => status == 'open';
  String get status => _status == 'open' && !expiresAt.isAfter(DateTime.now()) ? 'expired' : _status;
}

class Sale {
  Sale.fromJson(Json json)
    : id = json['id'],
      price = json['price_rwf'],
      status = json['status'],
      handedOverAt = _time(json['handed_over_at']),
      completedAt = _time(json['completed_at']),
      cancelReason = json['cancel_reason'],
      listing = json['listing'] == null ? null : Listing.fromJson(json['listing']),
      seller = Profile.fromJson(json['seller']),
      buyer = Profile.fromJson(json['buyer']),
      ratings = {
        for (final rating in ((json['ratings'] as List?) ?? const []).cast<Json>())
          rating['rater_id'] as String: rating['stars'] as int,
      };

  final String id;
  final int price;
  final String status;
  final DateTime? handedOverAt;
  final DateTime? completedAt;
  final String? cancelReason;
  final Listing? listing;
  final Profile seller;
  final Profile buyer;

  /// Stars by the person who gave them.
  final Map<String, int> ratings;

  bool get isReserved => status == 'reserved';
  bool get isCompleted => status == 'completed';

  bool canRate(String me) =>
      isCompleted && !ratings.containsKey(me) && DateTime.now().difference(completedAt!) < const Duration(days: 14);
}

class Rating {
  Rating.fromJson(Json json)
    : stars = json['stars'],
      comment = json['comment'],
      raterName = json['rater']['full_name'],
      createdAt = DateTime.parse(json['created_at']);

  final int stars;
  final String comment;
  final String raterName;
  final DateTime createdAt;
}

class Conversation {
  Conversation.fromJson(Json json)
    : id = json['id'],
      lastMessageAt = _time(json['last_message_at']),
      buyerReadAt = _time(json['buyer_read_at']),
      sellerReadAt = _time(json['seller_read_at']),
      listing = json['listing'] == null ? null : Listing.fromJson(json['listing']),
      seller = Profile.fromJson(json['seller']),
      buyer = Profile.fromJson(json['buyer']),
      lastMessage = ((json['messages'] as List?)?.firstOrNull as Json?)?['body'];

  final String id;
  final DateTime? lastMessageAt;
  final DateTime? buyerReadAt;
  final DateTime? sellerReadAt;
  final Listing? listing;
  final Profile seller;
  final Profile buyer;
  final String? lastMessage;

  Profile other(String me) => me == seller.id ? buyer : seller;

  bool isUnread(String me) {
    final readAt = me == seller.id ? sellerReadAt : buyerReadAt;
    return lastMessageAt != null && (readAt == null || lastMessageAt!.isAfter(readAt));
  }
}

class Message {
  Message.fromJson(Json json)
    : id = json['id'],
      conversationId = json['conversation_id'] ?? '',
      senderId = json['sender_id'],
      body = json['body'],
      createdAt = DateTime.parse(json['created_at']);

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime createdAt;
}

const reportReasons = {
  'fake_photo': 'Fake photo',
  'wrong_item': 'Not the item shown',
  'not_received': 'Item not received',
  'scam': 'Scam',
  'rude': 'Rude or threatening',
  'forbidden_item': 'Item that is not allowed',
  'other': 'Something else',
};

class Report {
  Report.fromJson(Json json)
    : id = json['id'],
      reason = json['reason'],
      details = json['details'],
      createdAt = DateTime.parse(json['created_at']),
      reporter = Profile.fromJson(json['reporter']),
      member = json['member'] == null ? null : Profile.fromJson(json['member']),
      listing = json['listing'] == null ? null : Listing.fromJson(json['listing']),
      sale = json['sale'],
      conversation = json['conversation'];

  final String id;
  final String reason;
  final String details;
  final DateTime createdAt;
  final Profile reporter;
  final Profile? member;
  final Listing? listing;
  final Json? sale;
  final Json? conversation;

  /// What the report is about, in a few words.
  String get about => switch (this) {
    Report(:final listing?) => tr('Listing: {0}', [listing.title]),
    Report(:final member?) => tr('Member: {0}', [member.fullName]),
    Report(sale: _?) => tr('A sale'),
    _ => tr('A chat'),
  };
}

class MemberRow {
  MemberRow.fromJson(Json json)
    : id = json['id'],
      fullName = json['full_name'],
      role = json['role'],
      suspendedAt = _time(json['suspended_at']),
      salesCount = json['sales_count'],
      openReports = json['open_reports'];

  final String id;
  final String fullName;
  final String role;
  final DateTime? suspendedAt;
  final int salesCount;
  final int openReports;
}

class Figures {
  Figures.fromJson(Json json)
    : members = json['members'],
      listingsOnSale = json['listings_on_sale'],
      salesCompleted = json['sales_completed'],
      reportsOpen = json['reports_open'];

  final int members;
  final int listingsOnSale;
  final int salesCompleted;
  final int reportsOpen;
}

class AdminAction {
  AdminAction.fromJson(Json json)
    : action = json['action'],
      reason = json['reason'],
      adminName = json['admin']['full_name'],
      createdAt = DateTime.parse(json['created_at']);

  final String action;
  final String reason;
  final String adminName;
  final DateTime createdAt;

  String get label => switch (action) {
    'remove_listing' => tr('Removed a listing'),
    'suspend_member' => tr('Suspended a member'),
    'restore_member' => tr('Restored a member'),
    'uphold_report' => tr('Agreed with a report'),
    _ => tr('Dismissed a report'),
  };
}
