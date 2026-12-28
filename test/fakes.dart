import 'package:campuscart/app.dart';
import 'package:campuscart/data/inbox.dart';
import 'package:campuscart/data/market.dart';
import 'package:campuscart/data/models.dart';
import 'package:campuscart/data/session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers the few requests that a guest makes, without a backend. Any other
/// request fails the test.
class FakeMarket extends Fake implements Market {
  List<Listing> items = [];
  Search? lastSearch;

  @override
  Future<List<Choice>> categories({bool all = false}) async => const [Choice(id: 'books', name: 'Books')];

  @override
  Future<List<Choice>> campuses({bool all = false}) async => const [Choice(id: 'huye', name: 'Huye')];

  @override
  Future<List<Listing>> browse(Search search, {int offset = 0}) async {
    lastSearch = search;
    return items;
  }

  @override
  Future<Listing?> listing(String id) async => items.where((item) => item.id == id).firstOrNull;

  @override
  String photoUrl(String path, {Bucket bucket = Bucket.listings}) => 'https://example.test/$path';
}

/// Nobody is signed in.
class GuestSession extends ChangeNotifier implements Session {
  final signIns = <String>[];

  @override
  Account? get account => null;
  @override
  String? get id => null;
  @override
  bool get isSignedIn => false;
  @override
  Future<void> signIn(String email, String password) async => signIns.add(email);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

App guestApp(FakeMarket market, GuestSession session, {String start = '/'}) =>
    App(market: market, session: session, inbox: Inbox(market, session), start: start);
