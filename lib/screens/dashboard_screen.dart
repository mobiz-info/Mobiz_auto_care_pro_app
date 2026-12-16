import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../providers/auth_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/language_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'bills_screen.dart';
import 'collection_screen.dart';
import 'customers_screen.dart';
import 'expense_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dashProvider = context.watch<DashboardProvider>();
    final auth = context.watch<AuthProvider>();

    // Load stats on first build if not yet loaded
    if (!dashProvider.isLoading && !dashProvider.hasLoaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final token = context.read<AuthProvider>().token;
        if (token != null) {
          if (context.read<AuthProvider>().isCompanyAdmin) {
            context.read<DashboardProvider>().fetchBranches(token);
          }
          context.read<DashboardProvider>().loadStats(token).then((res) {
            if (res != null && context.mounted) {
              context.read<AuthProvider>().updateSubscriptionStatus(
                active: res['subscription_active'] ?? true,
                daysLeft: res['subscription_days_left'] ?? 999,
                endDate: res['subscription_end_date'],
              );
            }
          });
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.tr('Dashboard'),
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18.sp),
        ),
        leading: IconButton(icon: Icon(Icons.menu), onPressed: () {}),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () {
              final token = context.read<AuthProvider>().token;
              if (token != null) {
                if (context.read<AuthProvider>().isCompanyAdmin) {
                  context.read<DashboardProvider>().fetchBranches(token);
                }
                if (context.read<DashboardProvider>().hasWhatsappSetting) {
                  context.read<DashboardProvider>().loadWhatsappCredit(
                    token,
                    refresh: true,
                  );
                }
                context.read<DashboardProvider>().loadStats(token).then((res) {
                  if (res != null && context.mounted) {
                    context.read<AuthProvider>().updateSubscriptionStatus(
                      active: res['subscription_active'] ?? true,
                      daysLeft: res['subscription_days_left'] ?? 999,
                      endDate: res['subscription_end_date'],
                    );
                  }
                });
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: REdgeInsets.symmetric(vertical: 20, horizontal: 20),
        child: Column(
          children: [
            if (auth.subscriptionActive && auth.subscriptionDaysLeft <= 5)
              Container(
                margin: EdgeInsets.only(bottom: 16.h),
                padding: REdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  border: Border.all(color: Colors.amber.shade300),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.amber.shade800,
                      size: 20.r,
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Text(
                        auth.subscriptionDaysLeft == 0
                            ? context.tr(
                                'Subscription ends today. Please renew to avoid service disruption.',
                              )
                            : auth.subscriptionDaysLeft == 1
                            ? context.tr(
                                'Subscription ends tomorrow. Please renew to avoid service disruption.',
                              )
                            : context.tr(
                                'Subscription ending in ${auth.subscriptionDaysLeft} days. Please renew to avoid service disruption.',
                              ),
                        style: GoogleFonts.inter(
                          color: Colors.amber.shade900,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.sp,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // ── Branch Filter for Company Admin ──────────────────────
            if (auth.isCompanyAdmin) ...[
              _buildBranchDropdown(dashProvider, auth, context),
              SizedBox(height: 16.h),
            ],

            // ── Today's Stats ───────────────────────────────────────────
            buildSectionTitle(
              context.tr("Today's Summary"),
              Icons.today_outlined,
            ),
            SizedBox(height: 10.h),
            _buildTodayStats(dashProvider, context),
            SizedBox(height: 20.h),

            // ── Totals Row ──────────────────────────────────────────────
            buildSectionTitle(context.tr('Overview'), Icons.analytics_outlined),
            SizedBox(height: 10.h),
            _buildOverviewRow(dashProvider, context),
            if (dashProvider.hasWhatsappSetting) ...[
              SizedBox(height: 16.h),
              _buildWhatsappCreditCard(dashProvider, auth, context),
            ],
            SizedBox(height: 20.h),
          ],
        ),
      ),
    );
  }

  void _showCollectedBreakdownSheet(BuildContext context, DashboardProvider p) {
    final currency = context.read<AuthProvider>().currencySymbol;
    final breakdown = p.collectedBreakdown;
    String fmt(dynamic v) {
      final d = double.tryParse(v?.toString() ?? '0') ?? 0.0;
      return d.toStringAsFixed(2);
    }

    final cashAmt = fmt(breakdown['cash']);
    final digitalAmt = fmt(breakdown['digital_payments']);
    final cardAmt = fmt(breakdown['card']);
    final todayBillsAmt = fmt(breakdown['today_bills']);
    final oldOutAmt = fmt(breakdown['old_outstanding']);
    final totalAmt = fmt(breakdown['total'] ?? p.todayCollected);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        const navyBlue = Color(0xFF000080);
        Widget modeRow({
          required IconData icon,
          required String label,
          required String value,
        }) {
          return Container(
            margin: EdgeInsets.only(bottom: 10.h),
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: navyBlue.withValues(alpha: 0.16)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: navyBlue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: navyBlue, size: 20),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Text(
                    context.tr(label),
                    style: GoogleFonts.inter(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
                Text(
                  '$currency$value',
                  style: GoogleFonts.inter(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w800,
                    color: navyBlue,
                  ),
                ),
              ],
            ),
          );
        }

        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 24.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: navyBlue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: navyBlue,
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr("Today's Collected"),
                            style: GoogleFonts.inter(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                              color: navyBlue,
                            ),
                          ),
                          Text(
                            context.tr('Payment Mode Breakdown'),
                            style: GoogleFonts.inter(
                              fontSize: 11.5.sp,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '$currency$totalAmt',
                      style: GoogleFonts.inter(
                        fontSize: 17.sp,
                        fontWeight: FontWeight.w800,
                        color: navyBlue,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 16.h),
                modeRow(
                  icon: Icons.payments_outlined,
                  label: 'Cash',
                  value: cashAmt,
                ),
                modeRow(
                  icon: Icons.qr_code_scanner,
                  label: 'Digital Payment',
                  value: digitalAmt,
                ),
                modeRow(
                  icon: Icons.credit_card,
                  label: 'Card',
                  value: cardAmt,
                ),
                Divider(height: 20.h, color: Colors.grey.shade200),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.tr("Today's Bills"),
                      style: GoogleFonts.inter(
                        fontSize: 12.5.sp,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '$currency$todayBillsAmt',
                      style: GoogleFonts.inter(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: navyBlue,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.tr('Old Outstanding Collections'),
                      style: GoogleFonts.inter(
                        fontSize: 12.5.sp,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '$currency$oldOutAmt',
                      style: GoogleFonts.inter(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: navyBlue,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── Today Stats ────────────────────────────────────────────────────────
  Widget _buildTodayStats(DashboardProvider p, BuildContext context) {
    final loading = p.isLoading;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _statCard(
                context,
                'Revenue',
                loading ? '...' : p.todayRevenue,
                Icons.trending_up,
                const Color(0xFF3B82F6),
                Color(0xFFEFF6FF),
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: _statCard(
                context,
                'Collected',
                loading ? '...' : p.todayCollected,
                Icons.check_circle_outline,
                const Color(0xFF22C55E),
                const Color(0xFFF0FDF4),
                onTap: loading ? null : () => _showCollectedBreakdownSheet(context, p),
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
        Row(
          children: [
            Expanded(
              child: _statCard(
                context,
                'Expense',
                loading ? '...' : p.todayExpense,
                Icons.trending_down,
                const Color(0xFFEF4444),
                const Color(0xFFFFF1F2),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ExpenseScreen()),
                  );
                },
              ),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: _statCard(
                context,
                'Cash in Hand',
                loading
                    ? '...'
                    : '${p.cashInHand}',
                Icons.account_balance_wallet_outlined,
                const Color(0xFF0F766E),
                const Color(0xFFE6F4F1),
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
        Row(
          children: [
            Expanded(
              child: _statCard(
                context,
                'Net Profit',
                loading ? '...' : p.todayNetProfit,
                Icons.account_balance,
                const Color(0xFF0F766E),
                Color(0xFFE6F4F1),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _statCard(
                context,
                'Jobs',
                loading ? '...' : '${p.totalJobs}',
                Icons.work_outline,
                Color(0xFF8B5CF6),
                Color(0xFFF5F3FF),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => BillsScreen()),
                  );
                },
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
      ],
    );
  }

  // ─── Overview Row (outstanding + customers) ──────────────────────────────
  Widget _buildOverviewRow(DashboardProvider p, BuildContext context) {
    final loading = p.isLoading;
    return Row(
      children: [
        Expanded(
          child: _statCard(
            context,
            'Outstanding',
            loading ? '...' : p.totalOutstanding,
            Icons.warning_amber_outlined,
            Color(0xFFEF4444),
            Color(0xFFFFF1F2),
            subtitle: loading
                ? ''
                : '${p.outstandingCount} ${context.tr('invoices')}',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CollectionScreen()),
              );
            },
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: _statCard(
            context,
            'Customers',
            loading ? '...' : '${p.totalCustomers}',
            Icons.people_outline,
            const Color(0xFFF59E0B),
            const Color(0xFFFFFBEB),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CustomersScreen()),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentInvoices(
    BuildContext context,
    List<dynamic> recentInvoices,
  ) {
    final currencySymbol = context.read<AuthProvider>().currencySymbol;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8.r,
            offset: Offset(0, 2.h),
          ),
        ],
      ),
      child: Column(
        children: recentInvoices.asMap().entries.map((e) {
          final inv = e.value;
          final isLast = e.key == recentInvoices.length - 1;
          final total = inv['total'] ?? '0';
          final collected = inv['collected'] ?? '0';
          final outstanding =
              (double.tryParse(total) ?? 0) - (double.tryParse(collected) ?? 0);

          return Column(
            children: [
              ListTile(
                contentPadding: REdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Container(
                  width: 40.w,
                  height: 40.h,
                  decoration: BoxDecoration(
                    color: Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  child: Icon(
                    Icons.receipt_outlined,
                    color: Color(0xFF3B82F6),
                    size: 20.r,
                  ),
                ),
                title: Text(
                  inv['customer'] ?? '',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.sp,
                    color: Color(0xFF1e293b),
                  ),
                ),
                subtitle: Text(
                  context.tr(
                    '${inv['invoice_number'] ?? ''} · ${inv['vehicle'] ?? ''}',
                  ),
                  style: GoogleFonts.inter(
                    fontSize: 11.sp,
                    color: Color(0xFF94A3B8),
                  ),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      context.tr('$currencySymbol$total'),
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.sp,
                        color: Color(0xFF1e293b),
                      ),
                    ),
                    if (outstanding > 0)
                      Text(
                        context.tr(
                          'Due $currencySymbol${outstanding.toStringAsFixed(0)}',
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 10.sp,
                          color: Colors.red.shade400,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      Text(
                        context.tr('Paid'),
                        style: GoogleFonts.inter(
                          fontSize: 10.sp,
                          color: Colors.green.shade500,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              if (!isLast) Divider(height: 1.h, indent: 72.w),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildWhatsappCreditCard(
    DashboardProvider p,
    AuthProvider auth,
    BuildContext context,
  ) {
    const waGreen = Color(0xFF16A34A);
    final token = auth.token;
    final String displayBalance;
    if (p.isWhatsappBalanceLoading && (p.whatsappBalance == null || p.whatsappBalance!.isEmpty)) {
      displayBalance = context.tr('Loading...');
    } else if (p.whatsappBalance != null && p.whatsappBalance!.isNotEmpty) {
      displayBalance = p.whatsappBalance!;
    } else if (p.whatsappBalanceError != null && p.whatsappBalanceError!.isNotEmpty) {
      displayBalance = context.tr('Unavailable');
    } else {
      displayBalance = '-';
    }

    final subtitleParts = <String>[
      if (p.whatsappUsername.isNotEmpty) 'Account: ${p.whatsappUsername}',
      if (p.whatsappValidity.isNotEmpty) 'Validity: ${p.whatsappValidity}',
    ];

    return Container(
      padding: REdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: waGreen.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8.r,
            offset: Offset(0, 2.h),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: REdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF25D366).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              color: waGreen,
              size: 22.r,
            ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('WhatsApp Credit'),
                  style: GoogleFonts.inter(
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  displayBalance,
                  style: GoogleFonts.inter(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                if (subtitleParts.isNotEmpty || (p.whatsappBalanceError ?? '').isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: 2.h),
                    child: Text(
                      p.whatsappBalanceError ?? subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 10.5.sp,
                        fontWeight: FontWeight.w600,
                        color: p.whatsappBalanceError != null
                            ? Colors.red.shade600
                            : waGreen,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: context.tr('Refresh'),
            onPressed: (token == null || p.isWhatsappBalanceLoading)
                ? null
                : () => p.loadWhatsappCredit(token, refresh: true),
            icon: p.isWhatsappBalanceLoading
                ? SizedBox(
                    width: 18.r,
                    height: 18.r,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      color: waGreen,
                    ),
                  )
                : Icon(
                    Icons.refresh_rounded,
                    color: waGreen,
                    size: 22.r,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(
    BuildContext context,
    String label,
    String value,
    IconData icon,
    Color color,
    Color bg, {
    String? subtitle,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16.r),
      child: Container(
        padding: REdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8.r,
              offset: Offset(0, 2.h),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: REdgeInsets.all(8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Icon(icon, color: color, size: 18.r),
            ),
            SizedBox(height: 10.h),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF1e293b),
                ),
              ),
            ),
            SizedBox(height: 2.h),
            Text(
              context.tr(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11.sp,
                fontWeight: FontWeight.w600,
                color: Color(0xFF94A3B8),
              ),
            ),
            if (subtitle != null && subtitle.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: 2.h),
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 10.sp,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBranchDropdown(
    DashboardProvider p,
    AuthProvider auth,
    BuildContext context,
  ) {
    final token = auth.token;
    return Container(
      padding: REdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6.r,
            offset: Offset(0, 2.h),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          isExpanded: true,
          value: p.selectedBranchId,
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Color(0xFF000080),
            size: 22.r,
          ),
          hint: Row(
            children: [
              Icon(
                Icons.storefront_outlined,
                size: 18.r,
                color: Color(0xFF000080),
              ),
              SizedBox(width: 10.w),
              Text(
                context.tr('All Branches'),
                style: GoogleFonts.inter(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Row(
                children: [
                  Icon(
                    Icons.storefront_outlined,
                    size: 18.r,
                    color: Color(0xFF000080),
                  ),
                  SizedBox(width: 10.w),
                  Text(
                    context.tr('All Branches'),
                    style: GoogleFonts.inter(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ],
              ),
            ),
            ...p.branches.map((b) {
              return DropdownMenuItem<String?>(
                value: b['id']?.toString(),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 18.r,
                      color: Color(0xFF3B82F6),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        b['name'] ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
          onChanged: (val) {
            if (token != null) {
              p.setSelectedBranchId(val, token);
            }
          },
        ),
      ),
    );
  }
}

Widget buildSectionTitle(String title, IconData icon) {
  return Row(
    children: [
      Icon(icon, size: 18.r, color: Color(0xFF000080)),
      SizedBox(width: 8.w),
      Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 15.sp,
          fontWeight: FontWeight.w800,
          color: Color(0xFF1e293b),
        ),
      ),
    ],
  );
}
