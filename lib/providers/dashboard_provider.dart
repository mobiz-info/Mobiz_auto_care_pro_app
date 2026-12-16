import 'package:flutter/foundation.dart';
import '../services/api_service.dart';

class DashboardProvider extends ChangeNotifier {
  bool _isLoading = false;
  bool _hasLoaded = false;
  int _totalJobs = 0;
  String _todayRevenue = '0';
  String _todayCollected = '0';
  Map<String, dynamic> _collectedBreakdown = {};
  String _todayExpense = '0';
  String _todayNetProfit = '0';
  String _cashInHand = '0';
  String _totalOutstanding = '0';
  int _outstandingCount = 0;
  int _totalCustomers = 0;
  List<Map<String, dynamic>> _recentInvoices = [];

  List<Map<String, dynamic>> _branches = [];
  String? _selectedBranchId;

  bool _hasWhatsappSetting = false;
  bool _isWhatsappBalanceLoading = false;
  String? _whatsappBalance;
  String _whatsappUsername = '';
  String _whatsappValidity = '';
  String? _whatsappBalanceError;

  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  int get totalJobs => _totalJobs;
  String get todayRevenue => _todayRevenue;
  String get todayCollected => _todayCollected;
  Map<String, dynamic> get collectedBreakdown => _collectedBreakdown;
  String get todayExpense => _todayExpense;
  String get todayNetProfit => _todayNetProfit;
  String get cashInHand => _cashInHand;
  String get totalOutstanding => _totalOutstanding;
  int get outstandingCount => _outstandingCount;
  int get totalCustomers => _totalCustomers;
  List<Map<String, dynamic>> get recentInvoices => _recentInvoices;

  List<Map<String, dynamic>> get branches => _branches;
  String? get selectedBranchId => _selectedBranchId;

  bool get hasWhatsappSetting => _hasWhatsappSetting;
  bool get isWhatsappBalanceLoading => _isWhatsappBalanceLoading;
  String? get whatsappBalance => _whatsappBalance;
  String get whatsappUsername => _whatsappUsername;
  String get whatsappValidity => _whatsappValidity;
  String? get whatsappBalanceError => _whatsappBalanceError;

  Future<void> fetchBranches(String token) async {
    try {
      final res = await ApiService.getCompanyBranches(token);
      if (res['success'] == true) {
        _branches = List<Map<String, dynamic>>.from(res['branches'] ?? []);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error fetching company branches: $e');
    }
  }

  void setSelectedBranchId(String? branchId, String token) {
    _selectedBranchId = branchId;
    notifyListeners();
    loadStats(token);
  }

  Future<Map<String, dynamic>?> loadStats(String token) async {
    _isLoading = true;
    notifyListeners();

    try {
      final res = await ApiService.getDashboardStats(
        token,
        branchId: _selectedBranchId,
      );
      if (res['success'] == true) {
        _totalJobs = res['today_jobs'] ?? 0;
        _todayRevenue = res['today_revenue'] ?? '0';
        _todayCollected = res['today_collected'] ?? '0';
        _collectedBreakdown = res['collected_breakdown'] is Map
            ? Map<String, dynamic>.from(res['collected_breakdown'])
            : {};
        _todayExpense = res['today_expense'] ?? '0';
        _todayNetProfit = res['today_net_profit'] ?? '0';
        _cashInHand = res['cash_in_hand'] ?? '0';
        _totalOutstanding = res['total_outstanding'] ?? '0';
        _outstandingCount = res['outstanding_count'] ?? 0;
        _totalCustomers = res['total_customers'] ?? 0;
        _recentInvoices = List<Map<String, dynamic>>.from(
          res['recent_invoices'] ?? [],
        ).take(3).toList();
        _hasWhatsappSetting = res['has_whatsapp_setting'] == true;
        _whatsappUsername = (res['wawy_username'] ?? '').toString();
        if (_hasWhatsappSetting && _whatsappBalance == null && !_isWhatsappBalanceLoading) {
          loadWhatsappCredit(token);
        } else if (!_hasWhatsappSetting) {
          _whatsappBalance = null;
          _whatsappBalanceError = null;
        }
        _hasLoaded = true;
        return res;
      }
    } catch (e) {
      debugPrint('DashboardProvider error: $e');
    } finally {
      _isLoading = false;
      _hasLoaded = true;
      notifyListeners();
    }
    return null;
  }

  Future<void> loadWhatsappCredit(String token, {bool refresh = false}) async {
    _isWhatsappBalanceLoading = true;
    _whatsappBalanceError = null;
    notifyListeners();
    try {
      final res = await ApiService.getDashboardWhatsappCredit(
        token,
        refresh: refresh,
      );
      if (res['configured'] == false) {
        _hasWhatsappSetting = false;
        _whatsappBalance = null;
      } else if (res['success'] == true) {
        _hasWhatsappSetting = true;
        _whatsappBalance = (res['whatsapp_balance'] ?? '').toString();
        _whatsappUsername = (res['username'] ?? _whatsappUsername).toString();
        _whatsappValidity = (res['validity'] ?? '').toString();
      } else {
        _whatsappBalanceError = (res['message'] ?? 'Unable to load balance').toString();
      }
    } catch (e) {
      _whatsappBalanceError = 'Unable to reach server';
      debugPrint('WhatsApp credit load error: $e');
    } finally {
      _isWhatsappBalanceLoading = false;
      notifyListeners();
    }
  }
}
