import 'dart:async';

import 'package:flutter/foundation.dart';

import 'market.dart';
import 'models.dart';
import 'session.dart';

/// The member's chats, kept up to date by the live connection.
class Inbox extends ChangeNotifier {
  Inbox(this._market, this._session) {
    _session.addListener(_follow);
    _follow();
  }

  final Market _market;
  final Session _session;
  final _arrivals = StreamController<Message>.broadcast();
  final _connected = StreamController<void>.broadcast();

  String? _me;
  Future<void> Function()? _stop;

  List<Conversation>? conversations;
  Object? error;

  /// New messages, for the chat that is open.
  Stream<Message> get arrivals => _arrivals.stream;

  /// Fires when the live connection starts or comes back, so that open chats
  /// can fetch what they missed.
  Stream<void> get connected => _connected.stream;

  int get unread {
    final me = _me;
    return me == null ? 0 : (conversations ?? const []).where((c) => c.isUnread(me)).length;
  }

  void _follow() {
    if (_session.id == _me) return;
    _me = _session.id;
    conversations = null;
    unawaited(_stop?.call());
    _stop = null;
    if (_me != null) {
      _stop = _market.listen(
        onMessage: (message) {
          _arrivals.add(message);
          refresh();
        },
        onConnected: () {
          _connected.add(null);
          refresh();
        },
      );
      refresh();
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    final me = _me;
    if (me == null) return;
    try {
      final found = await _market.conversations(me);
      if (me != _me) return;
      conversations = found;
      error = null;
    } on Exception catch (problem) {
      error = problem;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _session.removeListener(_follow);
    unawaited(_stop?.call());
    _arrivals.close();
    _connected.close();
    super.dispose();
  }
}
