import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/formatters.dart';
import '../../providers/wallet_provider.dart';
import '../../models/order.dart';
import '../../services/order_service.dart';
import 'order_payment_sheet.dart';
import '../../models/transaction.dart';

class PaymentsDashboardScreen extends ConsumerStatefulWidget {
  const PaymentsDashboardScreen({super.key});

  @override
  ConsumerState<PaymentsDashboardScreen> createState() =>
      _PaymentsDashboardScreenState();
}

class _PaymentsDashboardScreenState
    extends ConsumerState<PaymentsDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _orders = OrderService();
  late Future<List<Order>> _orderList;

  @override
  void initState() {
    super.initState();
    _orderList = _orders.list();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openPayModal(BuildContext context, Order order) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => OrderPaymentSheet(order: order, service: _orders),
    );
    if (!mounted) return;
    setState(() => _orderList = _orders.list());
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(walletBalanceProvider).valueOrNull;
    final transactionsAsync = ref.watch(transactionsProvider);

    return Scaffold(
      backgroundColor: AppColors.appBg,
      appBar: AppBar(
        title: const Text('Payments & Financials'),
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh order payment status',
            onPressed: () => setState(() => _orderList = _orders.list()),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Summary Banner
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              gradient: AppColors.gradientNoir,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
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
                          'TOTAL EMD ESCROW DEPOSIT',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.goldSoft,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          Formatters.formatINR(wallet?.balanceInr ?? 0),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: AppColors.white,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => context.push('/wallet'),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Deposit'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.auction,
                        foregroundColor: AppColors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusLg,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _headerStat(
                        'Locked in Live',
                        Formatters.formatINR(wallet?.lockedInr ?? 0),
                      ),
                      _headerStat(
                        'Available',
                        Formatters.formatINR(wallet?.availableInr ?? 0),
                      ),
                      _headerStat('Refund Due', '₹0'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Tab Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Container(
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0).withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(999),
              ),
              child: TabBar(
                controller: _tabController,
                labelColor: AppColors.white,
                unselectedLabelColor: AppColors.navyWithOpacity(0.65),
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                indicator: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(999),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerHeight: 0,
                tabs: const [
                  Tab(text: 'Pay Balance'),
                  Tab(text: 'EMD Ledger'),
                  Tab(text: 'Invoices'),
                ],
              ),
            ),
          ),

          // Tab Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Pay Balance Invoices
                FutureBuilder<List<Order>>(
                  future: _orderList,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: TextButton(
                          onPressed: () =>
                              setState(() => _orderList = _orders.list()),
                          child: const Text('Could not load orders. Retry'),
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final orders = snapshot.data!
                        .where(
                          (order) =>
                              order.status == 'awaiting_payment' ||
                              order.paidAt != null,
                        )
                        .toList();
                    if (orders.isEmpty) {
                      return const Center(
                        child: Text('No auction payments yet.'),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 80),
                      itemCount: orders.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (ctx, i) {
                        final a = orders[i];
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radius2xl,
                            ),
                            border: Border.all(color: AppColors.cardBorder),
                            boxShadow: AppColors.shadowSm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(a.code, style: AppTextStyles.mono),
                                  Text(
                                    Formatters.formatINR(a.balanceDueInr),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.destructive,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(a.title, style: AppTextStyles.labelLarge),
                              const SizedBox(height: 4),
                              Text(
                                a.paidAt != null
                                    ? 'Payment verified'
                                    : a.paymentStatus == 'pending'
                                    ? 'Awaiting finance review'
                                    : 'Balance due',
                                style: AppTextStyles.captionMuted,
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: () => _openPayModal(context, a),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.navy,
                                    foregroundColor: AppColors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusLg,
                                      ),
                                    ),
                                  ),
                                  child: const Text(
                                    'Payment details',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),

                // EMD Ledger Tab: render only wallet transactions returned by the API.
                _transactionTab(transactionsAsync),

                // Invoice records are not exposed by the current mobile API contract.
                // Keep this state explicit instead of presenting fabricated invoices.
                _emptyTab('No invoices are available yet.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _transactionTab(AsyncValue<List<Transaction>> transactionsAsync) {
    return transactionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) =>
          Center(child: Text('Unable to load EMD ledger: $error')),
      data: (transactions) {
        final emdTransactions = transactions
            .where(
              (transaction) =>
                  transaction.type == TransactionType.emdLock ||
                  transaction.type == TransactionType.emdRelease ||
                  transaction.type == TransactionType.refund,
            )
            .toList();
        if (emdTransactions.isEmpty) {
          return _emptyTab('No EMD transactions are available yet.');
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 80),
          itemCount: emdTransactions.length,
          itemBuilder: (_, index) => _transactionTile(emdTransactions[index]),
        );
      },
    );
  }

  Widget _emptyTab(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: AppTextStyles.captionMuted,
        ),
      ),
    );
  }

  Widget _transactionTile(Transaction transaction) {
    final isRelease =
        transaction.type == TransactionType.emdRelease ||
        transaction.type == TransactionType.refund;
    final color = isRelease ? AppColors.success : AppColors.auction;
    final reference = transaction.reference ?? 'Transaction #${transaction.id}';
    final title = transaction.note ?? transaction.title;
    final date =
        '${transaction.at.day.toString().padLeft(2, '0')}/${transaction.at.month.toString().padLeft(2, '0')}/${transaction.at.year}';
    return _ledgerTile(
      reference,
      '$title • $date',
      transaction.amountInr.abs(),
      transaction.status.toUpperCase(),
      color,
    );
  }

  Widget _headerStat(String label, String val) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppColors.white.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          val,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.goldSoft,
          ),
        ),
      ],
    );
  }

  Widget _ledgerTile(
    String code,
    String title,
    double amount,
    String status,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(code, style: AppTextStyles.mono),
              const SizedBox(height: 2),
              Text(title, style: AppTextStyles.labelMedium),
              const SizedBox(height: 2),
              Text(
                status,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
          Text(Formatters.formatINR(amount), style: AppTextStyles.labelLarge),
        ],
      ),
    );
  }
}
