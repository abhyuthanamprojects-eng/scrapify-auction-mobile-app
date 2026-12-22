import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/formatters.dart';
import '../../models/auction.dart';
import '../../models/bid_receipt.dart';
import '../../services/auction_service.dart';
import '../../services/bid_service.dart';
import '../../services/live_auction_updates.dart';
import '../../models/bid.dart';
import '../../widgets/shared/bid_confirmation_sheet.dart';

class LiveAuctionScreen extends ConsumerStatefulWidget {
  final String lotId;
  const LiveAuctionScreen({super.key, required this.lotId});

  @override
  ConsumerState<LiveAuctionScreen> createState() => _LiveAuctionScreenState();
}

class _LiveAuctionScreenState extends ConsumerState<LiveAuctionScreen> {
  late Auction _auction;
  late double _currentHighest;
  late int _secondsRemaining;
  late int _bidders;
  int _myRank = 0;
  bool _isAutoBidEnabled = false;
  double _autoBidCeiling = 0;
  String? _bannerNotice;
  String? _pauseMessage;
  DateTime? _resumeAt;
  Timer? _tickerTimer;
  DateTime? _slotEndsAt;
  int _serverOffsetMs = 0;
  int? _lastBidId;
  DateTime? _lastBidAt;
  bool _loading = true;
  String? _loadError;
  final _updates = LiveAuctionUpdates();
  bool _hasBids = false;
  bool _canBid = true;

  final List<Map<String, dynamic>> _bidFeed = [];

  @override
  void initState() {
    super.initState();
    _auction = Auction(code: widget.lotId, title: '', company: '');
    _currentHighest = 0;
    _secondsRemaining = 0;
    _bidders = 0;
    _loadAuction();

    // Main Countdown Timer
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (_slotEndsAt != null) {
          _secondsRemaining = _slotEndsAt!
              .difference(DateTime.now().add(Duration(milliseconds: _serverOffsetMs)))
              .inSeconds
              .clamp(0, 999999);
        }
      });
    });

  }

  Future<void> _loadAuction() async {
    try {
      final auction = await AuctionService().show(widget.lotId);
      if (!auction.isRegistered || (auction.emdAmountInr > 0 && !auction.emdPaid)) {
        throw Exception(auction.registrationOpen
            ? (auction.emdAmountInr > 0 && !auction.emdPaid
                ? 'Your EMD is not confirmed for this auction.'
                : 'You are not registered for this auction.')
            : 'Auction registration has closed. This auction is view-only.');
      }
      final bids = await AuctionService().bids(widget.lotId);
      final live = await AuctionService().liveState(widget.lotId);
      final end = ((live['active_slot'] as Map<String, dynamic>?)?['ends_at'] ??
          live['schedule_end']) as String?;
      final slotEndsAt = DateTime.tryParse(end ?? '');
      final serverTime = DateTime.tryParse(live['server_time'] as String? ?? '');
      final offset = serverTime?.difference(DateTime.now()).inMilliseconds ?? _serverOffsetMs;
      if (!mounted) return;
      setState(() {
        _auction = auction;
        _pauseMessage = live['status'] == 'paused' ? (live['pause_message'] as String? ?? 'Auction paused') : null;
        _resumeAt = DateTime.tryParse(live['resume_at'] as String? ?? '');
        _hasBids = ((live['bid_count'] as num?)?.toInt() ?? bids.length) > 0;
        _currentHighest = (live['current_highest_inr'] as num?)?.toDouble() ??
            (_hasBids ? auction.currentHighestInr : auction.startingPriceInr);
        _canBid = live['status'] == 'live' || live['status'] == 'extended';
        _secondsRemaining = slotEndsAt == null || live['status'] == 'paused'
            ? (live['seconds_remaining'] as num?)?.toInt() ?? 0
            : slotEndsAt.difference(DateTime.now().add(Duration(milliseconds: offset))).inSeconds.clamp(0, 999999);
        _bidders = (live['bidders'] as num?)?.toInt() ?? auction.bidders;
        _myRank = (live['own_rank'] as num?)?.toInt() ?? 0;
        _slotEndsAt = live['status'] == 'paused' ? null : slotEndsAt;
        _serverOffsetMs = offset;
        _bidFeed
          ..clear()
          ..addAll(bids.map((bid) => {
                'bidder': bid.vendorName,
                'amount': bid.amountInr,
                'time': bid.at.toLocal().toString(),
                'isMe': bid.vendorName == 'You',
              }));
        _loading = false;
      });
      unawaited(_updates.start(auction.code, _applyUpdate));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loading = false;
      });
    }
  }

  void _applyUpdate(Map<String, dynamic> live, List<Bid> bids) {
    if (!mounted) return;
    final end = (live['active_slot'] as Map<String, dynamic>?)?['ends_at'] ??
        live['schedule_end'];
    final serverTime = DateTime.tryParse(live['server_time'] as String? ?? '');
    setState(() {
      _pauseMessage = live['status'] == 'paused' ? (live['pause_message'] as String? ?? 'Auction paused') : null;
      _resumeAt = DateTime.tryParse(live['resume_at'] as String? ?? '');
      _hasBids = ((live['bid_count'] as num?)?.toInt() ?? bids.length) > 0;
      _currentHighest = (live['current_highest_inr'] as num?)?.toDouble() ??
          (_hasBids ? _auction.currentHighestInr : _auction.startingPriceInr);
      _canBid = live['status'] == 'live' || live['status'] == 'extended';
      _bidders = (live['bidders'] as num?)?.toInt() ?? _bidders;
      _myRank = (live['own_rank'] as num?)?.toInt() ?? 0;
      _slotEndsAt = live['status'] == 'paused' ? null : DateTime.tryParse(end as String? ?? '');
      if (live['status'] == 'paused') _secondsRemaining = (live['seconds_remaining'] as num?)?.toInt() ?? 0;
      if (serverTime != null) {
        _serverOffsetMs = serverTime.difference(DateTime.now()).inMilliseconds;
      }
      _bidFeed
        ..clear()
        ..addAll(bids.map((bid) => {
          'bidder': bid.vendorName,
          'amount': bid.amountInr,
          'time': bid.at.toLocal().toString(),
          'isMe': bid.vendorName == 'You',
        }));
    });
  }

  @override
  void dispose() {
    _tickerTimer?.cancel();
    unawaited(_updates.dispose());
    super.dispose();
  }

  Future<bool> _submitBid(double amount, {bool isAuto = false}) async {
    try {
      final result = await BidService().placeBid(auctionCode: _auction.code, amount: amount);
      if (!mounted) return true;
      Map<String, dynamic> live = {};
      try {
        live = await AuctionService().liveState(_auction.code);
      } catch (_) {
        // The bid was accepted even if the follow-up refresh fails.
      }
      if (!mounted) return true;
      setState(() {
      _hasBids = true;
      _currentHighest = (live['current_highest_inr'] as num?)?.toDouble() ?? result.currentHighest;
      _myRank = (live['own_rank'] as num?)?.toInt() ?? 0;
      _bidders = (live['bidders'] as num?)?.toInt() ?? result.bidders;
      _lastBidId = result.bid.id;
      _lastBidAt = result.bid.at;
      _bannerNotice = isAuto ? 'Auto-bid accepted; server state refreshed' : 'Bid accepted; server rank refreshed';
      _bidFeed.insert(0, {
        'bidder': isAuto ? 'You (Auto-Proxy)' : 'You',
        'amount': amount,
        'time': 'Just now',
        'isMe': true,
      });
      });
      return true;
    } catch (error) {
      if (mounted) setState(() => _bannerNotice = 'Bid rejected: $error');
      return false;
    }
  }

  void _openAutoBidSheet() {
    final step = _auction.bidIncrementInr > 0 ? _auction.bidIncrementInr : 20000;
    double ceiling = _autoBidCeiling > _currentHighest + step
        ? _autoBidCeiling
        : _currentHighest + step;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.smart_toy_outlined, color: AppColors.auction),
                  const SizedBox(width: 8),
                  Text('Set Auto-Bid Proxy Ceiling', style: AppTextStyles.heading(size: 17, weight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Scrapify system will automatically increment bids by ${Formatters.formatINR(step)} on your behalf up to your maximum limit.',
                style: AppTextStyles.caption,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.appBg, borderRadius: BorderRadius.circular(AppSpacing.radiusLg)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Max Bid Ceiling:', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy)),
                    Text(Formatters.formatINR(ceiling), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.navy)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Slider.adaptive(
                min: _currentHighest + step,
                max: _currentHighest + (step * 25),
                divisions: 24,
                value: ceiling.clamp(_currentHighest + step, _currentHighest + (step * 25)),
                activeColor: AppColors.auction,
                onChanged: (v) => setSheetState(() => ceiling = v),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () async {
                    try {
                      await BidService().setProxyBid(
                        auctionCode: _auction.code,
                        maxAmount: ceiling,
                      );
                      if (!mounted) return;
                      setState(() {
                        _autoBidCeiling = ceiling;
                        _isAutoBidEnabled = true;
                        _bannerNotice = 'Auto-bid enabled up to ${Formatters.formatINR(ceiling)}';
                      });
                      if (!mounted) return;
                      Navigator.of(context).pop();
                    } catch (error) {
                      if (mounted) {
                        setState(() => _bannerNotice = 'Auto-bid rejected: $error');
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.auction,
                    foregroundColor: AppColors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusXl)),
                  ),
                  child: const Text('Enable Auto-Proxy Bidding', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBidReceipt(double amount) {
    final receipt = BidReceipt(
      receiptId: _lastBidId?.toString() ?? '—',
      auctionCode: _auction.code,
      auctionTitle: _auction.title,
      amountInr: amount,
      timestamp: _lastBidAt?.toIso8601String() ?? '—',
    );

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, color: AppColors.success, size: 50),
              const SizedBox(height: 10),
              Text('Official Bid Receipt', style: AppTextStyles.heading(size: 17, weight: FontWeight.w800)),
              Text('Receipt #${receipt.receiptId}', style: AppTextStyles.captionMuted),
              const Divider(height: 24),
              _receiptRow('Event ID', receipt.auctionCode),
              _receiptRow('Bid Amount', Formatters.formatINR(receipt.amountInr)),
              _receiptRow('Timestamp', receipt.timestamp.split('T').first),
              _receiptRow('Server status', 'Accepted by auction API'),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.navy),
                  child: const Text('Download Receipt (PDF)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          Text(v, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.navy)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.navyDark,
        body: Center(child: CircularProgressIndicator(color: AppColors.auction)),
      );
    }
    if (_loadError != null) {
      return Scaffold(
        backgroundColor: AppColors.navyDark,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: AppColors.white),
            onPressed: () => context.pop(),
          ),
          title: Text(widget.lotId, style: const TextStyle(color: AppColors.white, fontSize: 16)),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 52, color: AppColors.goldSoft),
                const SizedBox(height: 14),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.white, fontSize: 14),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.white),
                      onPressed: () => context.pop(),
                      child: const Text('Go Back'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _loading = true;
                          _loadError = null;
                        });
                        _loadAuction();
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    final step = _auction.bidIncrementInr > 0 ? _auction.bidIncrementInr : 20000;
    final nextValidBid = _hasBids ? _currentHighest + step : _auction.startingPriceInr;
    final isLeading = _myRank == 1;

    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: SafeArea(
        child: Column(
          children: [
            // Top Live Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      ),
                      child: const Icon(Icons.arrow_back, size: 18, color: AppColors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(color: AppColors.destructive, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'FORWARD LIVE AUCTION ROOM',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.goldSoft,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          _auction.title,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Notice Alert Banner
            if (_pauseMessage != null)
              Padding(padding: const EdgeInsets.all(12), child: Text('Bidding paused · $_pauseMessage${_resumeAt == null ? '' : ' · Resumes ${_resumeAt!.toLocal()}'}')),
            if (_bannerNotice != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: isLeading ? AppColors.success : AppColors.auction,
                child: Text(
                  _bannerNotice!,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.white),
                  textAlign: TextAlign.center,
                ),
              ),

            // Main Market Bidding Box
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: AppColors.gradientNoir,
                borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                border: Border.all(
                  color: isLeading ? AppColors.success.withValues(alpha: 0.5) : AppColors.auction.withValues(alpha: 0.4),
                  width: 1.5,
                ),
                boxShadow: isLeading ? AppColors.shadowSm : AppColors.shadowGold,
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CURRENT HIGHEST BID',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.goldSoft,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            Formatters.formatINR(_currentHighest),
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: AppColors.white,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                      // Rank Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isLeading ? AppColors.success : AppColors.destructive,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(isLeading ? Icons.emoji_events : Icons.trending_down, size: 14, color: AppColors.white),
                            const SizedBox(width: 4),
                            Text(
                              isLeading ? 'RANK #1 LEADING' : 'RANK #2 OUTBID',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.people_alt_outlined, size: 14, color: AppColors.goldSoft),
                          const SizedBox(width: 4),
                          Text('$_bidders active bidders',
                              style: TextStyle(fontSize: 11, color: AppColors.white.withValues(alpha: 0.8))),
                        ],
                      ),
                      Row(
                        children: [
                          const Icon(Icons.timer_outlined, size: 14, color: AppColors.auction),
                          const SizedBox(width: 4),
                          Text(
                            Formatters.formatCountdown(_secondsRemaining),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.goldSoft),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Live Feed List
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'LIVE BID STREAM (MASKED)',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF94A3B8)),
                  ),
                  TextButton.icon(
                    onPressed: _openAutoBidSheet,
                    icon: Icon(Icons.smart_toy_outlined, size: 14, color: _isAutoBidEnabled ? AppColors.success : AppColors.goldSoft),
                    label: Text(
                      _isAutoBidEnabled ? 'Auto-Bid Active' : 'Set Auto-Bid',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _isAutoBidEnabled ? AppColors.success : AppColors.goldSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F2648),
                  borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                  border: Border.all(color: AppColors.white.withValues(alpha: 0.08)),
                ),
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _bidFeed.length,
                  separatorBuilder: (_, _) => Divider(height: 12, color: AppColors.white.withValues(alpha: 0.06)),
                  itemBuilder: (ctx, i) {
                    final item = _bidFeed[i];
                    final isMe = item['isMe'] as bool;
                    return Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                isMe ? Icons.person_pin : Icons.shield_outlined,
                                size: 14,
                                color: isMe ? AppColors.success : AppColors.white.withValues(alpha: 0.5),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item['bidder'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isMe ? FontWeight.w800 : FontWeight.w500,
                                    color: isMe ? AppColors.success : AppColors.white.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Formatters.formatINR((item['amount'] as num).toDouble()),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: isMe ? AppColors.success : AppColors.white,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              item['time'] as String,
                              style: TextStyle(fontSize: 10, color: AppColors.white.withValues(alpha: 0.4)),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            // Bottom Bid Control Area
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFF0B1F3A),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  // Quick Increment Pills
                  Row(
                    children: [1, 2, 5, 10].map((multiplier) {
                      final inc = _auction.bidIncrementInr * multiplier;
                      final targetAmount = _currentHighest + inc;
                      return Expanded(
                        child: GestureDetector(
                          onTap: _secondsRemaining <= 0 || !_canBid
                              ? null
                              : () => _confirmAndSubmit(targetAmount),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                              border: Border.all(color: AppColors.white.withValues(alpha: 0.15)),
                            ),
                            child: Center(
                              child: Text(
                                '+${Formatters.formatINR(inc).replaceAll('₹', '')}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.goldSoft),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  // Master Bid CTA Button
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _secondsRemaining <= 0 || !_canBid
                          ? null
                          : () => _confirmAndSubmit(nextValidBid),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.auction,
                        foregroundColor: AppColors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusXl)),
                        elevation: 0,
                      ),
                      child: Text(
                        _secondsRemaining <= 0
                            ? 'AUCTION CONCLUDED'
                            : 'BID ${Formatters.formatINR(nextValidBid)}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmAndSubmit(double amount) async {
    final confirmed = await BidConfirmationSheet.show(
      context,
      auctionTitle: _auction.title,
      auctionCode: _auction.code,
      bidAmount: amount,
      currentAmount: _currentHighest,
      increment: _auction.bidIncrementInr,
      isReverse: false,
      onConfirm: () => _submitBid(amount),
    );

    if (confirmed == true && mounted) {
      _showBidReceipt(amount);
    }
  }
}
