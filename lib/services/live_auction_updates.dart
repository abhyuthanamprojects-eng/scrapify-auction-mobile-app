import 'dart:async';

import 'auction_service.dart';
import 'live_auction_channel.dart';
import '../models/bid.dart';

/// Refreshes the room from the API after broadcasts and after reconnecting.
class LiveAuctionUpdates {
  final LiveAuctionChannel _channel = LiveAuctionChannel();
  final AuctionService _auctions = AuctionService();
  StreamSubscription<Bid>? _bidSubscription;
  StreamSubscription<Map<String, dynamic>>? _stateSubscription;
  bool _disposed = false;
  bool _refreshing = false;
  bool _refreshAgain = false;

  Future<void> start(
    String code,
    void Function(Map<String, dynamic>, List<Bid>) onUpdate,
  ) async {
    Future<void> refresh() async {
      if (_disposed) return;
      if (_refreshing) {
        _refreshAgain = true;
        return;
      }
      _refreshing = true;
      try {
        do {
          _refreshAgain = false;
          try {
            final snapshot = await _auctions.liveState(code);
            final bids = await _auctions.bids(code);
            if (!_disposed) onUpdate(snapshot, bids);
          } catch (_) {
            // A later broadcast or reconnect will retry the snapshot.
          }
        } while (_refreshAgain && !_disposed);
      } finally {
        _refreshing = false;
      }
    }

    _bidSubscription = _channel.onBid.listen((_) => unawaited(refresh()));
    _stateSubscription = _channel.onStateChange.listen((_) => unawaited(refresh()));
    await _channel.connect(code, pollRequest: () => _auctions.liveState(code));
  }

  Future<void> dispose() async {
    _disposed = true;
    await _bidSubscription?.cancel();
    await _stateSubscription?.cancel();
    await _channel.dispose();
  }
}
