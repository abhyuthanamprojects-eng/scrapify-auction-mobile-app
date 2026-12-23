import '../../widgets/cards/rfq_document_card.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/formatters.dart';
import '../../models/auction.dart';
import '../../providers/auction_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/shared/status_chip.dart';
import '../../widgets/shared/price_display.dart';
import '../../widgets/lot_details/clarifications_sheet.dart';

class LotDetailsScreen extends ConsumerStatefulWidget {
  final String lotId;
  final bool guestMode;

  const LotDetailsScreen({
    super.key,
    required this.lotId,
    this.guestMode = false,
  });

  @override
  ConsumerState<LotDetailsScreen> createState() => _LotDetailsScreenState();
}

class _LotDetailsScreenState extends ConsumerState<LotDetailsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _tabs = const [
    'Overview',
    'Lots / Items',
    'Commercial',
    'Terms',
    'Eligibility',
    'Timeline',
    'Docs',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _shareAuction(Auction auction) async {
    final imageName = '${_safeFileName(auction.title)}-${auction.code}.jpg';
    final shareText = [
      'Scrapify Auctions',
      '',
      auction.title,
      'Auction code: ${auction.code}',
      'Status: ${auction.status.name}',
      if (auction.category?.isNotEmpty == true) 'Category: ${auction.category}',
      if (auction.company.isNotEmpty) 'Company: ${auction.company}',
      if (auction.location?.isNotEmpty == true) 'Location: ${auction.location}',
      'Current highest bid: ₹${_formatAmount(auction.currentHighestInr > 0 ? auction.currentHighestInr : auction.startingPriceInr)}',
      if (auction.reservePriceInr > 0)
        'Reserve price: ₹${_formatAmount(auction.reservePriceInr)}',
      if (auction.emdAmountInr > 0)
        'EMD: ₹${_formatAmount(auction.emdAmountInr)}',
      if (auction.scheduleEnd?.isNotEmpty == true)
        'Closes: ${auction.scheduleEnd}',
      if (auction.description.isNotEmpty) '',
      if (auction.description.isNotEmpty) auction.description,
      '',
      'Image: $imageName',
      'Open Scrapify Auctions and search for auction code ${auction.code}.',
    ].join('\n');

    try {
      final imageFiles = <XFile>[];
      if (auction.photos.isNotEmpty) {
        final response = await Dio().get<List<int>>(
          auction.photos.first,
          options: Options(responseType: ResponseType.bytes),
        );
        final bytes = response.data;
        if (bytes != null && bytes.isNotEmpty) {
          imageFiles.add(
            XFile.fromData(
              Uint8List.fromList(bytes),
              name: imageName,
              mimeType: _imageMimeType(auction.photos.first),
            ),
          );
        }
      }

      if (imageFiles.isEmpty) {
        await Share.share(shareText, subject: auction.title);
      } else {
        await Share.shareXFiles(
          imageFiles,
          text: shareText,
          subject: auction.title,
        );
      }
    } catch (_) {
      // Sharing the details must still work if an image host is unavailable.
      await Share.share(shareText, subject: auction.title);
    }
  }

  static String _safeFileName(String value) {
    final name = value.trim().replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '-');
    return name.replaceAll(RegExp(r'^-+|-+$'), '').isEmpty
        ? 'auction-image'
        : name.replaceAll(RegExp(r'^-+|-+$'), '').toLowerCase();
  }

  static String _imageMimeType(String url) {
    final lower = url.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  static String _formatAmount(double amount) {
    return amount.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final auctionAsync = ref.watch(auctionDetailProvider(widget.lotId));
    final isWatchlisted = ref.watch(watchlistProvider).contains(widget.lotId);

    return auctionAsync.when(
      data: (auction) => _buildBody(context, auction, isWatchlisted),
      loading: () => Scaffold(
        backgroundColor: AppColors.appBg,
        appBar: AppBar(
          leading: const BackButton(),
          title: Text(widget.lotId, style: AppTextStyles.titleMedium),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.auction),
        ),
      ),
      error: (e, _) => Scaffold(
        backgroundColor: AppColors.appBg,
        appBar: AppBar(
          leading: const BackButton(),
          title: Text(widget.lotId, style: AppTextStyles.titleMedium),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 52,
                  color: AppColors.destructive,
                ),
                const SizedBox(height: 14),
                Text(
                  'Auction Not Found',
                  style: AppTextStyles.heading(
                    size: 18,
                    weight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'The requested auction "${widget.lotId}" could not be found or has ended.',
                  style: AppTextStyles.body(
                    size: 13,
                    color: AppColors.navyWithOpacity(0.6),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Go Back'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: () =>
                          ref.invalidate(auctionDetailProvider(widget.lotId)),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, Auction auction, bool isWatchlisted) {
    final isReverse = auction.isReverse;

    return Scaffold(
      backgroundColor: AppColors.appBg,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // Sliver App Bar with Media Carousel
              SliverAppBar(
                expandedHeight: 250,
                pinned: true,
                backgroundColor: AppColors.navy,
                leading: Consumer(
                  builder: (context, ref, _) {
                    final isAuthenticated = ref
                        .watch(authProvider)
                        .isAuthenticated;
                    return isAuthenticated || widget.guestMode
                        ? GestureDetector(
                            onTap: () => context.pop(),
                            child: Container(
                              margin: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.white.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                boxShadow: AppColors.shadowSm,
                              ),
                              child: const Icon(
                                Icons.arrow_back,
                                size: 18,
                                color: AppColors.navy,
                              ),
                            ),
                          )
                        : const SizedBox.shrink();
                  },
                ),
                actions: [
                  GestureDetector(
                    onTap: () {
                      final isAuth = ref.read(authProvider).isAuthenticated;
                      if (!isAuth) {
                        _showLoginRequiredDialog(context);
                        return;
                      }
                      ref.read(watchlistProvider.notifier).toggle(auction.code);
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isWatchlisted ? Icons.bookmark : Icons.bookmark_border,
                        size: 18,
                        color: isWatchlisted
                            ? AppColors.auction
                            : AppColors.navy,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _shareAuction(auction),
                    child: Container(
                      margin: const EdgeInsets.only(
                        top: 8,
                        bottom: 8,
                        right: 14,
                        left: 4,
                      ),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.share_outlined,
                        size: 18,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      auction.photos.isNotEmpty
                          ? Image.network(
                              auction.photos.first,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _mediaPlaceholder(),
                            )
                          : _mediaPlaceholder(),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.45),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.7),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 14,
                        left: 20,
                        right: 20,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.white.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                auction.code,
                                style: AppTextStyles.mono,
                              ),
                            ),
                            AuctionTypeChip(direction: auction.direction),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Title & Core Summary Card
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                    border: Border.all(color: AppColors.cardBorder),
                    boxShadow: AppColors.shadowSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (auction.category != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.navy.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                auction.category!,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.navy,
                                ),
                              ),
                            ),
                          const Spacer(),
                          if (auction.isLive)
                            StatusChip.live()
                          else
                            StatusChip.fromStatus(auction.status.name),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        auction.title,
                        style: AppTextStyles.heading(
                          size: 18,
                          weight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.business,
                            size: 14,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 5),
                          Text(auction.company, style: AppTextStyles.caption),
                          if (auction.location != null) ...[
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.location_on_outlined,
                              size: 14,
                              color: Color(0xFF64748B),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              auction.location!,
                              style: AppTextStyles.captionMuted,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),
                      // Price & Countdown Banner
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.appBg,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusLg,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            PriceDisplay(
                              label: isReverse
                                  ? 'CURRENT L1 OFFER'
                                  : 'CURRENT HIGHEST BID',
                              amount: auction.currentHighestInr > 0
                                  ? auction.currentHighestInr
                                  : auction.startingPriceInr,
                              isReverse: isReverse,
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'CLOSING IN',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.timer_outlined,
                                      size: 14,
                                      color: AppColors.auction,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      Formatters.formatCountdown(
                                        auction.secondsRemaining,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.auction,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (ref.watch(authProvider).isAuthenticated &&
                  !ref.watch(authProvider).isSeller &&
                  !ref.watch(authProvider).isAdmin &&
                  auction.rfqRequired)
                SliverToBoxAdapter(child: RfqDocumentCard(auction: auction)),
              if (ref.watch(authProvider).isAuthenticated &&
                  !ref.watch(authProvider).isSeller &&
                  !ref.watch(authProvider).isAdmin &&
                  (auction.isLive || auction.status == AuctionStatus.published))
                SliverToBoxAdapter(child: _buildJoinCard(auction)),

              // Tab Selector Strip
              SliverToBoxAdapter(
                child: Container(
                  height: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0).withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelColor: AppColors.white,
                    unselectedLabelColor: AppColors.navyWithOpacity(0.6),
                    labelStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                    indicator: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerHeight: 0,
                    tabs: _tabs.map((t) => Tab(text: t)).toList(),
                  ),
                ),
              ),

              // Tab Content Area
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
                    border: Border.all(color: AppColors.cardBorder),
                    boxShadow: AppColors.shadowSm,
                  ),
                  child: AnimatedBuilder(
                    animation: _tabController,
                    builder: (ctx, _) {
                      switch (_tabController.index) {
                        case 0:
                          return _buildOverviewTab(auction);
                        case 1:
                          return _buildLotsTab(auction);
                        case 2:
                          return _buildCommercialTab(auction);
                        case 3:
                          return _buildTermsTab(auction);
                        case 4:
                          return _buildEligibilityTab(auction);
                        case 5:
                          return _buildTimelineTab(auction);
                        case 6:
                          return _buildDocumentsTab(auction);
                        default:
                          return _buildOverviewTab(auction);
                      }
                    },
                  ),
                ),
              ),
            ],
          ),

          // Contextual Bottom CTA
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _buildStickyBottomCTA(context, auction),
          ),
        ],
      ),
    );
  }

  Widget _mediaPlaceholder() {
    return Container(
      color: AppColors.navyDark,
      child: const Center(
        child: Icon(Icons.gavel_rounded, size: 60, color: AppColors.white),
      ),
    );
  }

  Widget _buildOverviewTab(Auction a) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle('Event Description & Scope'),
        const SizedBox(height: 8),
        Text(
          a.description.isNotEmpty
              ? a.description
              : 'Detailed industrial auction lot. Inspection encouraged before participation. Material sold strictly on as-is where-is basis.',
          style: AppTextStyles.body(
            size: 13.5,
            color: AppColors.navy.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 18),
        _tabSectionTitle('Key Parameters'),
        const SizedBox(height: 8),
        _keyValRow('Event ID', a.code),
        _keyValRow('Category', a.category ?? 'Industrial Asset'),
        _keyValRow('Auction Format', a.direction.toUpperCase()),
        _keyValRow('Quantity / Unit', '${a.quantity ?? '1'} ${a.uom ?? 'Lot'}'),
        _keyValRow('Plant / Location', a.location ?? 'Pan-India'),
        _keyValRow(
          'Inspection',
          a.inspectionRequired
              ? 'Mandatory Site Inspection'
              : 'Optional / Online BOQ',
        ),
        if (a.inspectionDate != null)
          _keyValRow('Inspection Window', a.inspectionDate!),
      ],
    );
  }

  Widget _buildLotsTab(Auction a) {
    if (a.subLots.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tabSectionTitle('Single Consolidated Lot'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.appBg,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.navy,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.title, style: AppTextStyles.labelLarge),
                      const SizedBox(height: 2),
                      Text(
                        'Quantity: ${a.quantity ?? '1'} ${a.uom ?? 'Units'}',
                        style: AppTextStyles.captionMuted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle('Sub-Lots Breakdown (${a.subLots.length} Items)'),
        const SizedBox(height: 10),
        ...a.subLots.map(
          (sl) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.appBg,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    sl.code,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sl.name, style: AppTextStyles.labelMedium),
                      Text(
                        'Qty: ${sl.quantity ?? "1"} ${sl.uom ?? "Units"}',
                        style: AppTextStyles.captionMuted,
                      ),
                    ],
                  ),
                ),
                Text(
                  Formatters.formatINR(sl.currentBidInr),
                  style: AppTextStyles.labelLarge,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCommercialTab(Auction a) {
    final isReverse = a.isReverse;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle(
          isReverse ? 'Reverse Pricing Structure' : 'Forward Bidding Rules',
        ),
        const SizedBox(height: 10),
        _keyValRow(
          isReverse ? 'Opening Ceiling Price' : 'Starting Price',
          Formatters.formatINR(a.startingPriceInr),
        ),
        _keyValRow(
          isReverse ? 'Minimum Decrement Step' : 'Minimum Increment Step',
          Formatters.formatINR(isReverse ? a.decrementInr : a.bidIncrementInr),
        ),
        _keyValRow(
          'EMD Security Deposit',
          Formatters.formatINR(a.emdAmountInr),
        ),
        _keyValRow(
          'Reserve / Target Visibility',
          a.reserveNa ? 'Not Applicable' : 'Confidential (Admin Evaluated)',
        ),
        if (a.landedCosts.isNotEmpty) ...[
          const SizedBox(height: 14),
          _tabSectionTitle('Landed Cost Components'),
          const SizedBox(height: 6),
          ...a.landedCosts.map(
            (lc) => _keyValRow(lc.label, Formatters.formatINR(lc.amount)),
          ),
        ],
      ],
    );
  }

  Widget _buildTermsTab(Auction a) {
    final tncs = a.termsConditions;
    final auctionTerms =
        a.terms
            ?.split(RegExp(r'\r?\n'))
            .where((s) => s.trim().isNotEmpty)
            .toList() ??
        [];

    if (tncs.isEmpty && auctionTerms.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            'No terms & conditions published for this auction.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tncs.isNotEmpty) ...[
          _tabSectionTitle('Admin-published terms'),
          const SizedBox(height: 8),
          ...tncs.map(
            (tnc) => _tncCard(
              tnc['title'] as String? ?? '',
              tnc['content'] as String? ?? '',
              tnc['type'] as String? ?? 'general',
            ),
          ),
        ],
        if (auctionTerms.isNotEmpty) ...[
          const SizedBox(height: 14),
          _tabSectionTitle('Seller-added auction terms'),
          const SizedBox(height: 8),
          ...auctionTerms.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppColors.auction,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (a.paymentTerms != null && a.paymentTerms!.isNotEmpty) ...[
          const SizedBox(height: 14),
          _tabSectionTitle('Payment Terms'),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              a.paymentTerms!,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _tncCard(String title, String content, String type) {
    final typeColors = {
      'general': AppColors.accentBlue,
      'payment': AppColors.auction,
      'inspection': AppColors.warning,
      'delivery': AppColors.purple,
      'liability': AppColors.destructive,
      'dispute': AppColors.warning,
      'compliance': const Color(0xFF0D9488),
    };
    final color = typeColors[type] ?? AppColors.accentBlue;

    return Container(
      margin: const EdgeInsets.only(bottom: 10, left: 4, right: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  type.toUpperCase(),
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEligibilityTab(Auction a) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle('Bidder Qualification Checklist'),
        const SizedBox(height: 12),
        _eligibilityItem(
          'Company Registration & GST Verified',
          true,
          'Verified via GSTIN Portal',
        ),
        _eligibilityItem(
          'Category Authorization',
          true,
          'Eligible for ${a.category ?? "General Auctions"}',
        ),
        _eligibilityItem(
          'Auction Terms & Conditions',
          a.termsAccepted,
          a.termsAccepted
              ? 'Accepted v1.2'
              : 'Action Required: Acceptance Pending',
        ),
        _eligibilityItem(
          'EMD Security Escrow',
          a.emdPaid,
          a.emdPaid
              ? 'Locked in Escrow'
              : 'Deposit required before live bidding',
        ),
        if (a.inspectionRequired)
          _eligibilityItem(
            'Physical Site Inspection',
            false,
            'Book inspection slot prior to event',
          ),
      ],
    );
  }

  Widget _buildTimelineTab(Auction a) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle('Event Schedule & Deadlines'),
        const SizedBox(height: 12),
        _timelineStep(
          'Inspection Window',
          a.inspectionDate ?? 'Not scheduled',
          true,
        ),
        _timelineStep(
          'Registration & EMD Cutoff',
          '2 hours prior to live start',
          true,
        ),
        _timelineStep(
          'Live Auction Start',
          a.scheduleStart ?? 'Not scheduled',
          a.isLive,
        ),
        _timelineStep(
          'Auction Closure & Sniping Extension',
          a.scheduleEnd ?? 'Not scheduled',
          false,
        ),
        _timelineStep(
          'Award Acceptance & 100% Settlement',
          'Within 48h of closure',
          false,
        ),
      ],
    );
  }

  Widget _buildDocumentsTab(Auction a) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle('Tender Documents & Addenda'),
        const SizedBox(height: 10),
        _docTile(
          'Full Technical Specification & BOQ.pdf',
          '2.4 MB • Verified',
          Icons.picture_as_pdf,
        ),
        _docTile(
          'General Auction Terms & Lifting Policy.pdf',
          '1.1 MB • Legal Version 1.2',
          Icons.description,
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () => ClarificationsSheet.show(
            context,
            auctionCode: a.code,
            auctionTitle: a.title,
          ),
          icon: const Icon(
            Icons.forum_outlined,
            size: 18,
            color: AppColors.navy,
          ),
          label: const Text(
            'Pre-Bid Clarifications & Q&A (2 Published)',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
          ),
        ),
        if (a.addenda.isNotEmpty) ...[
          const SizedBox(height: 14),
          _tabSectionTitle('Addenda & Corrigenda'),
          const SizedBox(height: 6),
          ...a.addenda.map(
            (ad) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warningLight,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: AppColors.warning,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Addendum #${ad.number}: ${ad.title}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          ad.description,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _tabSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: AppColors.navy.withValues(alpha: 0.7),
        letterSpacing: 0.4,
      ),
    );
  }

  Widget _keyValRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _eligibilityItem(String title, bool isComplete, String subtitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isComplete
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked,
            color: isComplete ? AppColors.success : AppColors.auction,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.labelMedium),
                Text(subtitle, style: AppTextStyles.captionMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timelineStep(String label, String time, bool isDone) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDone
                  ? AppColors.success
                  : AppColors.navy.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: AppTextStyles.labelMedium)),
          Text(time, style: AppTextStyles.captionMuted),
        ],
      ),
    );
  }

  Widget _docTile(String name, String meta, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.appBg,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.accentBlue, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                Text(meta, style: AppTextStyles.captionMuted),
              ],
            ),
          ),
          const Icon(Icons.download_rounded, size: 18, color: AppColors.navy),
        ],
      ),
    );
  }

  void _showLoginRequiredDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          24,
          8,
          24,
          MediaQuery.of(ctx).padding.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: AppColors.navyWithOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.auction.withValues(alpha: 0.12),
                    AppColors.auction.withValues(alpha: 0.05),
                  ],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.auction.withValues(alpha: 0.2),
                  width: 1.5,
                ),
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                color: AppColors.auction,
                size: 32,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Authentication Required',
              style: AppTextStyles.heading(
                size: 20,
                weight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Sign in to your account to bid on auctions, accept terms & conditions, and participate in live events.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.navyWithOpacity(0.55),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: AppColors.navyWithOpacity(0.4),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Your data is encrypted and securely stored',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.navyWithOpacity(0.45),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.go('/onboarding');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.auction,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                ),
                child: Text(
                  'Login / Register',
                  style: AppTextStyles.heading(
                    size: 15,
                    weight: FontWeight.w700,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.navyWithOpacity(0.6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                ),
                child: const Text(
                  'Continue Browsing',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJoinCard(Auction auction) {
    final (label, action, _) = _buyerAction(auction);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.gradientNoir,
        borderRadius: BorderRadius.circular(AppSpacing.radius2xl),
        border: Border.all(color: AppColors.auction.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.gavel_rounded, color: AppColors.auction),
            SizedBox(width: 8),
            Expanded(child: Text('Join this auction', style: TextStyle(
              color: AppColors.white, fontSize: 18, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 10),
          const Text('1. Accept the auction terms\n2. Complete required eligibility and EMD steps\n3. Enter the live room to bid when bidding opens',
            style: TextStyle(color: Color(0xFFCBD5E1), height: 1.5)),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: action,
            icon: const Icon(Icons.login_rounded),
            label: Text(label),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.auction, foregroundColor: AppColors.white),
          )),
        ],
      ),
    );
  }

  (String, VoidCallback?, Color) _buyerAction(Auction a) {
    final isLive = a.isLive;

    String ctaLabel;
    VoidCallback? onCta;
    Color buttonColor = AppColors.auction;

    if (!a.isRegistered) {
      ctaLabel = a.registrationOpen
          ? 'Register to participate'
          : 'Registration closed — view only';
      // Terms acceptance is the first server-side participation step. Once
      // accepted, the refreshed auction contract exposes the EMD action.
      onCta = a.registrationOpen
          ? () => context.push('/terms/${a.code}')
          : () {};
      buttonColor = AppColors.navy;
    } else if (!a.termsAccepted) {
      ctaLabel = 'Accept Terms & Conditions';
      onCta = () => context.push('/terms/${a.code}');
    } else if (a.inspectionRequired) {
      ctaLabel = 'Book Physical Inspection';
      onCta = () => context.push('/inspection/${a.code}');
    } else if (!a.emdPaid && a.emdAmountInr > 0) {
      ctaLabel = 'Lock EMD (${Formatters.formatINR(a.emdAmountInr)})';
      onCta = () => context.push('/emd/${a.code}');
    } else if (a.rfqRequired && a.myRfqStatus != 'approved') {
      ctaLabel = 'RFQ approval required';
      onCta = null;
    } else if (a.direction == 'rfq') {
      ctaLabel = 'Submit RFx / Technical Prequalification';
      buttonColor = AppColors.purple;
      onCta = () => context.push('/rfx/${a.code}');
    } else if (isLive) {
      ctaLabel = a.isReverse
          ? 'Enter Live Reverse Auction'
          : 'Enter Live Bidding Room';
      buttonColor = a.isReverse ? AppColors.accentBlue : AppColors.auction;
      onCta = () => context.push(
        a.isReverse ? '/live-reverse/${a.code}' : '/live/${a.code}',
      );
    } else if (a.status == AuctionStatus.published) {
      ctaLabel = 'View Auction Waiting Room';
      buttonColor = AppColors.navy;
      onCta = () => context.push('/waiting-room/${a.code}');
    } else {
      ctaLabel = 'View Auction Result';
      buttonColor = AppColors.navy;
      onCta = () => context.push('/won');
    }

    return (ctaLabel, (!a.isRegistered && !a.registrationOpen) ? null : onCta, buttonColor);
  }

  Widget _buildStickyBottomCTA(BuildContext context, Auction a) {
    final auth = ref.watch(authProvider);
    final isAuthenticated = auth.isAuthenticated;

    if (!isAuthenticated) {
      return Container(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).padding.bottom + 12,
        ),
        decoration: BoxDecoration(
          color: AppColors.white,
          border: const Border(top: BorderSide(color: AppColors.cardBorder)),
          boxShadow: AppColors.shadowLg,
        ),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () => _showLoginRequiredDialog(context),
                  icon: const Icon(Icons.login, size: 18),
                  label: Text(
                    'Login to Proceed',
                    style: AppTextStyles.heading(
                      size: 14.5,
                      weight: FontWeight.w800,
                      color: AppColors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.auction,
                    foregroundColor: AppColors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (auth.isSeller) {
      return Container(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).padding.bottom + 12,
        ),
        decoration: BoxDecoration(
          color: AppColors.white,
          border: const Border(top: BorderSide(color: AppColors.cardBorder)),
          boxShadow: AppColors.shadowLg,
        ),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Seller view: participation and bidding actions are unavailable.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: () => context.push('/seller/auctions'),
              child: const Text('My auctions'),
            ),
          ],
        ),
      );
    }

    final (ctaLabel, onCta, buttonColor) = _buyerAction(a);

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: const Border(top: BorderSide(color: AppColors.cardBorder)),
        boxShadow: AppColors.shadowLg,
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: onCta,
                style: ElevatedButton.styleFrom(
                  backgroundColor: buttonColor,
                  foregroundColor: AppColors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  ctaLabel,
                  style: AppTextStyles.heading(
                    size: 14.5,
                    weight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
