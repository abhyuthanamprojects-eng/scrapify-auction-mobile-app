import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/auction.dart';
import '../services/auction_service.dart';
import 'auth_provider.dart';
import 'auction_refresh.dart';

final _auctionService = AuctionService();

final sellerAuctionsProvider = FutureProvider.autoDispose<List<Auction>>((ref) async {
  ref.watch(authProvider);
  refreshAuctionListPeriodically(ref);
  return _auctionService.myAuctions();
});

final sellerFilterProvider = StateProvider<AuctionStatus?>((ref) => null);

final filteredSellerAuctionsProvider = FutureProvider.autoDispose<List<Auction>>((
  ref,
) async {
  final auctions = await ref.watch(sellerAuctionsProvider.future);
  final filter = ref.watch(sellerFilterProvider);
  if (filter == null) return auctions;
  return auctions.where((a) => a.status == filter).toList();
});
