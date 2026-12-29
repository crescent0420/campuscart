import 'package:campuscart/app.dart';
import 'package:campuscart/core/look.dart';
import 'package:campuscart/core/words.dart';
import 'package:campuscart/data/inbox.dart';
import 'package:campuscart/data/market.dart';
import 'package:campuscart/data/models.dart';
import 'package:campuscart/data/session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

String ago(Duration time) => DateTime.now().subtract(time).toUtc().toIso8601String();
String ahead(Duration time) => DateTime.now().add(time).toUtc().toIso8601String();

const aline = {'id': 'aline', 'full_name': 'Aline Uwase'};
const grace = {'id': 'grace', 'full_name': 'Grace Mutoni'};

Json listingRow(
  String id,
  String title,
  int price, {
  String seller = 'aline',
  String status = 'on_sale',
  String condition = 'like_new',
}) => {
  'id': id,
  'title': title,
  'price_rwf': price,
  'status': status,
  'condition': condition,
  'description': 'Used for one year.',
  'meeting_place': 'Library gate',
  'seller_id': seller,
  'category_id': 'books',
  'campus_id': 'huye',
  'category': {'name': 'Books'},
  'campus': {'name': 'Huye'},
  'seller': seller == 'aline' ? aline : grace,
  'photos': [
    {'path': '$seller/$id.jpg', 'position': 1},
  ],
  'created_at': ago(const Duration(days: 1)),
  'expires_at': ahead(const Duration(days: 59)),
};

/// A small marketplace in memory. Aline sells a lamp and Grace sells a bike.
/// Requests that change something are written down in [calls], and a request
/// that is not faked here fails the test.
class FakeMarket extends Fake implements Market {
  final calls = <String>[];

  /// When set, every change is refused with this error.
  Object? refusal;

  /// When set, the browse page cannot load.
  Object? readingProblem;

  List<Listing> items = [
    Listing.fromJson(listingRow('lamp', 'Desk lamp', 8000)),
    Listing.fromJson(listingRow('bike', 'City bicycle', 95000, seller: 'grace', condition: 'new')),
  ];
  Search? lastSearch;
  List<Offer> offers = [];
  List<Sale> sales = [];
  List<Report> reports = [];
  List<Conversation> chats = [];
  List<Message> chatMessages = [];
  void Function(Message)? _deliver;

  void deliver(Message message) {
    chatMessages = [message, ...chatMessages];
    _deliver!(message);
  }

  Future<void> _note(String call) async {
    if (refusal != null) throw refusal!;
    calls.add(call);
  }

  Future<String> _made(String call, String id) => _note(call).then((_) => id);

  // Reading
  @override
  Future<List<Choice>> categories({bool all = false}) async => const [Choice(id: 'books', name: 'Books')];
  @override
  Future<List<Choice>> campuses({bool all = false}) async => const [Choice(id: 'huye', name: 'Huye')];
  @override
  Future<List<Listing>> browse(Search search, {int offset = 0}) async {
    lastSearch = search;
    if (readingProblem != null) throw readingProblem!;
    return items.skip(offset).take(pageSize).toList();
  }

  @override
  Future<Listing?> listing(String id) async => items.where((item) => item.id == id).firstOrNull;
  @override
  String photoUrl(String path, {Bucket bucket = Bucket.listings}) => 'https://example.test/$path';
  @override
  Future<Profile?> profile(String id) async => Profile.fromJson({
    'id': id,
    'full_name': id == 'aline' ? 'Aline Uwase' : 'Grace Mutoni',
    'sales_count': 3,
    'rating_count': 2,
    'rating_average': 4.5,
    'campus_id': 'huye',
    'campus': {'name': 'Huye'},
    'created_at': '2026-12-01T10:00:00Z',
  });
  @override
  Future<List<Rating>> ratings(String memberId) async => [
    Rating.fromJson({
      'stars': 5,
      'comment': 'Honest and on time.',
      'rater': {'full_name': 'Eric Nkurunziza'},
      'created_at': '2026-12-20T10:00:00Z',
    }),
  ];
  @override
  Future<List<Listing>> onSaleBy(String memberId) async => items.where((item) => item.sellerId == memberId).toList();
  @override
  Future<List<(String, Listing?)>> saved() async => [('bike', items.last), ('gone', null)];
  @override
  Future<Set<String>> savedIds() async => {'bike'};
  @override
  Future<bool> isSaved(String listingId) async => false;
  @override
  Future<List<Listing>> myListings(String me) async => [
    for (final status in ['on_sale', 'reserved', 'sold', 'hidden', 'expired'])
      Listing.fromJson(listingRow(status, 'Item $status', 5000, status: status)),
  ];
  @override
  Future<List<Offer>> offersOn(String listingId) async => offers;
  @override
  Future<List<Offer>> myOffers(String me, {String? listingId}) async => offers;
  @override
  Future<bool> isBuyerOf(String listingId, String me) async => false;
  @override
  Future<List<Sale>> mySales(String me) async => sales;
  @override
  Future<List<Conversation>> conversations(String me) async => chats;
  @override
  Future<Conversation?> conversation(String id) async => chats.where((chat) => chat.id == id).firstOrNull;
  @override
  Future<List<Message>> messages(String conversationId, {DateTime? before}) async =>
      before == null ? chatMessages : const [];
  @override
  Future<void> Function() listen({required void Function(Message) onMessage, required void Function() onConnected}) {
    _deliver = onMessage;
    return () async {};
  }

  @override
  Future<List<Profile>> blocked() async => [Profile.fromJson(grace)];
  @override
  Future<Figures> figures() async =>
      Figures.fromJson(const {'members': 12, 'listings_on_sale': 1, 'sales_completed': 4, 'reports_open': 1});
  @override
  Future<List<Report>> openReports() async => reports;
  @override
  Future<List<MemberRow>> members({String search = '', bool suspendedOnly = false}) async => [
    MemberRow.fromJson(const {
      'id': 'grace',
      'full_name': 'Grace Mutoni',
      'role': 'member',
      'suspended_at': null,
      'sales_count': 2,
      'open_reports': 1,
    }),
  ];
  @override
  Future<List<AdminAction>> adminLog() async => [
    AdminAction.fromJson(const {
      'action': 'suspend_member',
      'reason': 'Sold a fake phone.',
      'admin': {'full_name': 'Jean Habimana'},
      'created_at': '2026-12-20T10:00:00Z',
    }),
  ];

  // Changing
  @override
  Future<void> save(String me, String listingId) => _note('save $listingId');
  @override
  Future<void> unsave(String listingId) => _note('unsave $listingId');
  @override
  Future<void> hide(String id) => _note('hide $id');
  @override
  Future<void> relist(String id) => _note('relist $id');
  @override
  Future<void> editListing(String id, Json changes) => _note('edit $id $changes');
  @override
  Future<String> makeOffer(String listingId, int amount) => _made('offer $amount on $listingId', 'offer');
  @override
  Future<void> withdrawOffer(String id) => _note('withdraw $id');
  @override
  Future<void> declineOffer(String id) => _note('decline $id');
  @override
  Future<String> acceptOffer(String id) => _made('accept $id', 'sale');
  @override
  Future<void> cancelSale(String id, String reason) => _note('cancel $id: $reason');
  @override
  Future<void> markHandedOver(String id) => _note('handed over $id');
  @override
  Future<void> confirmReceived(String id) => _note('received $id');
  @override
  Future<void> rate(String saleId, int stars, String comment) => _note('rate $saleId $stars: $comment');
  @override
  Future<String> openConversation(String listingId) => _made('chat about $listingId', 'chat');
  @override
  Future<String> openSaleConversation(String saleId) => _made('chat about sale $saleId', 'chat');
  @override
  Future<void> sendMessage(String conversationId, String body) => _note('send $body');
  @override
  Future<void> markRead(String conversationId) async => calls.add('read $conversationId');
  @override
  Future<void> editProfile(String me, Json changes) => _note('profile $changes');
  @override
  Future<void> block(String me, String memberId) => _note('block $memberId');
  @override
  Future<void> unblock(String memberId) => _note('unblock $memberId');
  @override
  Future<void> report(String about, String id, String reason, String details) =>
      _note('report $about $id $reason: $details');
  @override
  Future<void> closeReport(String id, {required bool upheld, required String reason}) =>
      _note('${upheld ? 'uphold' : 'dismiss'} $id: $reason');
  @override
  Future<void> removeListing(String id, String reason) => _note('remove $id: $reason');
  @override
  Future<void> suspend(String memberId, String reason) => _note('suspend $memberId: $reason');
  @override
  Future<void> restore(String memberId, String reason) => _note('restore $memberId: $reason');
  @override
  Future<void> addChoice(String table, String name, int position) => _note('add $name to $table at $position');
  @override
  Future<void> editChoice(String table, String id, Json changes) => _note('edit $table $id $changes');
}

/// Someone who is signed in, or a guest when there is no account.
class FakeSession extends ChangeNotifier implements Session {
  FakeSession([this._account]);
  FakeSession.member({bool isSuspended = false})
    : this(
        Account(id: 'aline', fullName: 'Aline Uwase', role: 'member', suspendedAt: isSuspended ? DateTime.now() : null),
      );
  FakeSession.admin() : this(const Account(id: 'jean', fullName: 'Jean Habimana', role: 'admin'));

  Account? _account;
  final calls = <String>[];

  /// When set, signing in is refused with this error.
  Object? refusal;

  @override
  Account? get account => _account;
  @override
  String? get id => _account?.id;
  @override
  bool get isSignedIn => _account != null;
  @override
  Future<void> refresh() async => notifyListeners();
  @override
  Future<void> signIn(String email, String password) async {
    if (refusal != null) throw refusal!;
    _account = const Account(id: 'aline', fullName: 'Aline Uwase', role: 'member');
    notifyListeners();
  }

  @override
  Future<void> signUp(String name, String email, String password) async => calls.add('sign up $name $email');
  @override
  Future<void> resendCode(String email) async => calls.add('new code $email');
  @override
  Future<void> confirm(String email, String code) async {
    calls.add('confirm $email $code');
    await signIn(email, '');
  }

  @override
  Future<void> sendResetCode(String email) async => calls.add('reset $email');
  @override
  Future<void> resetPassword(String email, String code, String password) async {
    calls.add('new password $email $code');
    await signIn(email, password);
  }

  @override
  Future<void> signOut() async {
    _account = null;
    notifyListeners();
    // The real one tells the app first, and is done a moment later.
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

App fakeApp(FakeMarket market, FakeSession session, {String start = '/', Look? look, Tongue? tongue}) => App(
  market: market,
  session: session,
  inbox: Inbox(market, session),
  look: look ?? Look(),
  tongue: tongue ?? Tongue(),
  start: start,
);

/// Opens the app at [start] on a screen of this [size] and waits for the data.
Future<void> openApp(
  WidgetTester tester,
  FakeMarket market,
  FakeSession session, {
  String start = '/',
  Size size = const Size(390, 1400),
  double text = 1,
  Brightness brightness = Brightness.light,
  Tongue? tongue,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher
    ..textScaleFactorTestValue = text
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  // A new key, so that opening a second page starts from the beginning.
  await tester.pumpWidget(
    KeyedSubtree(
      key: UniqueKey(),
      child: fakeApp(market, session, start: start, tongue: tongue),
    ),
  );
  await settle(tester);
}

/// Lets one second pass. `pumpAndSettle` would wait forever, because a button
/// turns while its question is open.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await settle(tester);
}

/// The app in this [language], and back in English for the next test. Reading
/// the file with the words needs real time.
Future<Tongue> speak(WidgetTester tester, Language language) async {
  final tongue = Tongue();
  await tester.runAsync(() => tongue.choose(language));
  addTearDown(() => tongue.choose(Language.english));
  return tongue;
}
