import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../providers/language_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../config/country_config.dart';
import 'package:http/http.dart' as http;


class InvoiceViewScreen extends StatelessWidget {
  final String invoiceId;
  final String invoiceNumber;
  final Map<String, dynamic> invoiceData;
  final Map<String, dynamic> customer;
  final Map<String, dynamic> vehicle;

  const InvoiceViewScreen({
    super.key,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.invoiceData,
    required this.customer,
    required this.vehicle,
  });

  // ── Helpers ───────────────────────────────────────────────────────────────
  String _fmt(dynamic value) {
    final d = (value is num)
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0.0;
    return d.toStringAsFixed(2);
  }

  double _toDouble(dynamic value, [double fallback = 0.0]) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? fallback;
  }

  String _getServiceDetailText(Map<String, dynamic> svc, String currencySymbol) {
    final detail = svc['service_detail'] as Map<String, dynamic>?;
    if (detail == null) return '';

    final cat = detail['service_category']?.toString() ?? '';
    if (cat == 'oil_change') {
      final parts = <String>[];
      
      final prod = detail['oil_product'] as Map<String, dynamic>?;
      if (prod != null && prod.isNotEmpty) {
        final brand = prod['brand']?.toString() ?? prod['oil_brand']?['name']?.toString() ?? '';
        final name = prod['name']?.toString() ?? '';
        final grade = prod['grade']?.toString() ?? prod['oil_grade']?['name']?.toString() ?? '';
        final prodStr = [if (brand.isNotEmpty) brand, if (name.isNotEmpty) name, if (grade.isNotEmpty) '($grade)'].join(' ');
        if (prodStr.isNotEmpty) parts.add('Oil: $prodStr');
      }
      
      final litres = detail['oil_litres_used']?.toString();
      if (litres != null && litres.isNotEmpty && litres != '0') {
        parts.add('Litres: ${litres}L');
      }

      final filterChanged = detail['oil_filter_changed'] == true || detail['oil_filter_id'] != null || detail['oil_filter'] != null;
      if (filterChanged) {
        final filter = detail['oil_filter'] as Map<String, dynamic>?;
        final fBrand = filter?['brand_name']?.toString() ?? filter?['brand']?['name']?.toString() ?? '';
        final fName = filter?['name']?.toString() ?? '';
        final fPriceVal = detail['oil_filter_price'] ?? filter?['price'];
        final fPriceDouble = (fPriceVal is num) ? fPriceVal.toDouble() : double.tryParse(fPriceVal?.toString() ?? '0') ?? 0.0;
        final priceStr = fPriceDouble > 0 ? '$currencySymbol${fPriceDouble.toStringAsFixed(2)}' : '';
        final fLabel = [if (fBrand.isNotEmpty) fBrand, if (fName.isNotEmpty) fName].join(' ');
        final filterText = fLabel.isNotEmpty ? fLabel : 'Oil Filter';
        parts.add('Filter: $filterText${priceStr.isNotEmpty ? " ($priceStr)" : ""}');
      }

      return parts.join(' | ');
    } else if (cat == 'tyre_change') {
      final parts = <String>[];
      final items = detail['tyre_items'] as List<dynamic>?;
      if (items != null && items.isNotEmpty) {
        for (final item in items) {
          final brand = item['brand']?.toString() ?? '';
          final tSize = item['size']?.toString() ?? '';
          final qty = item['quantity']?.toString() ?? '1';
          final lineTot = item['line_total'];
          final lineTotVal = (lineTot is num) ? lineTot.toDouble() : double.tryParse(lineTot?.toString() ?? '0') ?? 0.0;
          final priceStr = lineTotVal > 0 ? ' ($currencySymbol${lineTotVal.toStringAsFixed(0)})' : '';
          final labelParts = [if (brand.isNotEmpty) brand, if (tSize.isNotEmpty) tSize].join(' ');
          parts.add('Tyre: $labelParts x$qty$priceStr');
        }
      }
      return parts.join(' | ');
    } else if (cat == 'wheel_alignment') {
      final parts = <String>[];
      final notes = detail['alignment_notes']?.toString();
      if (notes != null && notes.isNotEmpty) parts.add('Notes: $notes');
      return parts.join(' | ');
    } else if (cat == 'car_detailing' || cat == 'detailing') {
      return '';
    }
    return '';
  }

  Map<String, dynamic> _getInvoiceMap() {
    final inv = Map<String, dynamic>.from(invoiceData);
    if (!inv.containsKey('id') || inv['id'] == null || inv['id'].toString().isEmpty) {
      inv['id'] = invoiceId;
    }
    if (!inv.containsKey('customer') || inv['customer'] == null) {
      inv['customer'] = customer;
    }
    if (!inv.containsKey('vehicle') || inv['vehicle'] == null) {
      inv['vehicle'] = vehicle;
    }
    if (!inv.containsKey('invoice_number') || inv['invoice_number'] == null) {
      inv['invoice_number'] = invoiceNumber;
    }
    return inv;
  }

  // ── PDF fetching (Server PDF only, with loading indicator) ─────────────────
  Future<Uint8List> _getInvoicePdfBytes(BuildContext context) async {
    final inv = _getInvoiceMap();
    final invNo = (inv['invoice_number'] ?? invoiceNumber).toString();
    final cleanInvoiceNo = invNo.replaceAll('/', '_');
    final baseUrl = ApiService.baseUrl.replaceAll('/api', '');
    final invId = (inv['id'] ?? invoiceId).toString();
    final errorMsg = context.tr(
      'Unable to load invoice PDF from server. Please try again.',
    );

    bool dialogOpen = false;
    if (context.mounted) {
      dialogOpen = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF000080)),
                  const SizedBox(height: 14),
                  Text(
                    context.tr('Loading PDF...'),
                    style: GoogleFonts.inter(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF000080),
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    try {
      final pdfUrl =
          "$baseUrl/media/invoices/invoice-$cleanInvoiceNo.pdf?t=${DateTime.now().millisecondsSinceEpoch}";
      try {
        final response = await http.get(
          Uri.parse(pdfUrl),
          headers: {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
        ).timeout(const Duration(seconds: 15));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
      } catch (_) {}

      if (invId.isNotEmpty) {
        final directUrl =
            "$baseUrl/invoices/$invId/pdf/?t=${DateTime.now().millisecondsSinceEpoch}";
        final response = await http.get(
          Uri.parse(directUrl),
          headers: {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
        ).timeout(const Duration(seconds: 20));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
      }

      throw Exception(errorMsg);
    } finally {
      if (dialogOpen && context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  String _getCleanedWhatsAppNumber(Map<String, dynamic> customer) {
    String phone = (customer['whatsapp_number']?.toString().isNotEmpty == true)
        ? customer['whatsapp_number'].toString()
        : (customer['phone']?.toString() ?? '');
    
    return CountryConfig.formatPhoneForWhatsapp(phone);
  }


  // ── Share Invoice ────────────────────────────────────────────────────────
  void _shareInvoice(BuildContext context) {
    _showShareOptions(context);
  }

  Future<void> _shareViaWhatsApp(BuildContext context) async {
    try {
      final token = context.read<AuthProvider>().token;
      if (token != null && invoiceId.isNotEmpty) {
        // Show loading progress
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF000080)),
            ),
          ),
        );

        try {
          final res = await ApiService.sendInvoiceWhatsApp(invoiceId, token);
          if (Navigator.canPop(context)) {
            Navigator.pop(context); // Dismiss loading dialog
          }

          if (res['success'] == true && res['action'] == 'auto') {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(context.tr('Invoice sent automatically via WhatsApp API')),
                backgroundColor: Colors.green,
              ),
            );
            return; // Finished!
          }
        } catch (_) {
          if (Navigator.canPop(context)) {
            Navigator.pop(context); // Dismiss loading dialog
          }
        }
      }

      final currencySymbol = context.read<AuthProvider>().currencySymbol;
      final services     = invoiceData['services']      as List<dynamic>? ?? [];
      final tradingItems = invoiceData['trading_items']  as List<dynamic>? ?? [];
      final total        = invoiceData['total']         ?? '0.00';
      final collected    = invoiceData['amount_collected'] ?? '0.00';

      final itemLines = <String>[];
      for (final s in services) {
        final qty = _toDouble(s['qty'], 1.0);
        final qtyStr = qty > 1 ? ' (x${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)})' : '';
        itemLines.add("- ${s['name']}$qtyStr: $currencySymbol${_fmt(s['rate'])}");
      }
      for (final t in tradingItems) {
        if (t['is_operational'] != true) {
          final qty = _toDouble(t['qty'], 1.0);
          final qtyStr = qty > 1 ? ' (x${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)})' : '';
          itemLines.add("- ${t['item_name']}$qtyStr: $currencySymbol${_fmt(t['net_taxable'] ?? t['rate'])}");
        }
      }
      final servicesStr = itemLines.join("\n");

      final branchName = invoiceData['branch']?.toString() ?? context.read<AuthProvider>().branchName ?? 'our branch';
      final companyName = context.read<AuthProvider>().companyName ?? 'Mobiz Autocare Pro';

      final doubleTot = double.tryParse(total.toString()) ?? 0.0;
      final doubleColl = double.tryParse(collected.toString()) ?? 0.0;
      final balanceVal = doubleTot - doubleColl;

      final bool hasTax = (double.tryParse(invoiceData['tax_amount']?.toString() ?? '0') ?? 0.0) > 0 ||
          (invoiceData['taxes'] is List && (invoiceData['taxes'] as List).isNotEmpty);
      final invTypeLower = hasTax ? context.tr('tax invoice') : context.tr('proforma invoice');
      final invTypeTitle = hasTax ? context.tr('Tax Invoice Details') : context.tr('Proforma Invoice Details');

      final messageText =
          "${context.tr('Dear')} ${customer['name']},\n\n"
          "${context.tr('Your')} $invTypeLower *$invoiceNumber* ${context.tr('has been generated successfully at')} $companyName.\n\n"
          "*$invTypeTitle:*\n"
          "${context.tr('Vehicle')}: ${vehicle['no'] ?? vehicle['number'] ?? ''}\n"
          "${context.tr('Services')}:\n$servicesStr\n"
          "${context.tr('Total')}: $currencySymbol$total\n"
          "${context.tr('Paid')}: $currencySymbol$collected\n"
          "${context.tr('Balance')}: $currencySymbol${_fmt(balanceVal)}\n\n"
          "${context.tr('Thank you for choosing')} $branchName!\n"
          "${context.tr('Powered by')} Mobiz Technologies";

      final cleanedPhone = _getCleanedWhatsAppNumber(customer);
      if (cleanedPhone.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('No phone number available for this customer')),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final whatsappUrl = Uri.parse(
        "https://wa.me/$cleanedPhone?text=${Uri.encodeComponent(messageText)}"
      );

      await launchUrl(whatsappUrl, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Error launching WhatsApp: $e'))),
        );
      }
    }
  }

  Future<void> _sharePdfFile(BuildContext context) async {
    try {
      final currencySymbol = context.read<AuthProvider>().currencySymbol;
      final services     = invoiceData['services']      as List<dynamic>? ?? [];
      final tradingItems = invoiceData['trading_items']  as List<dynamic>? ?? [];
      final total        = invoiceData['total']         ?? '0.00';
      final collected    = invoiceData['amount_collected'] ?? '0.00';

      final itemLines = <String>[];
      for (final s in services) {
        final qty = _toDouble(s['qty'], 1.0);
        final qtyStr = qty > 1 ? ' (x${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)})' : '';
        itemLines.add("- ${s['name']}$qtyStr: $currencySymbol${_fmt(s['rate'])}");
      }
      for (final t in tradingItems) {
        if (t['is_operational'] != true) {
          final qty = _toDouble(t['qty'], 1.0);
          final qtyStr = qty > 1 ? ' (x${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)})' : '';
          itemLines.add("- ${t['item_name']}$qtyStr: $currencySymbol${_fmt(t['net_taxable'] ?? t['rate'])}");
        }
      }
      final servicesStr = itemLines.join("\n");
      final cleanInvoiceNo = invoiceNumber.replaceAll('/', '_');

      final branchName = invoiceData['branch']?.toString() ?? context.read<AuthProvider>().branchName ?? 'our branch';
      final companyName = context.read<AuthProvider>().companyName ?? 'Mobiz Autocare Pro';

      final doubleTot = double.tryParse(total.toString()) ?? 0.0;
      final doubleColl = double.tryParse(collected.toString()) ?? 0.0;
      final balanceVal = doubleTot - doubleColl;

      final messageText = 
          "${context.tr('Dear')} ${customer['name']},\n\n"
          "${context.tr('Your proforma invoice')} *$invoiceNumber* ${context.tr('has been generated successfully at')} $companyName.\n\n"
          "*${context.tr('Proforma Invoice Details')}:*\n"
          "${context.tr('Vehicle')}: ${vehicle['no'] ?? vehicle['number'] ?? ''}\n"
          "${context.tr('Services')}:\n$servicesStr\n"
          "${context.tr('Total')}: $currencySymbol$total\n"
          "${context.tr('Paid')}: $currencySymbol$collected\n"
          "${context.tr('Balance')}: $currencySymbol${_fmt(balanceVal)}\n\n"
          "${context.tr('Thank you for choosing')} $branchName!\n"
          "${context.tr('Powered by')} Mobiz Technologies";

      final pdfBytes = await _getInvoicePdfBytes(context);
      final output = await getTemporaryDirectory();
      final file = File('${output.path}/$cleanInvoiceNo.pdf');
      await file.writeAsBytes(pdfBytes);
      final xFile = XFile(file.path);
      await Share.shareXFiles([xFile], text: messageText);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Error generating PDF: $e'))),
        );
      }
    }
  }

  void _showShareOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext bc) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0),
            child: Wrap(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Text(
                    context.tr('Share Invoice'),
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.bold,
                      fontSize: 18.sp,
                      color: Color(0xFF000080),
                    ),
                  ),
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.green.shade50,
                    child: const Icon(Icons.chat_bubble_outline, color: Colors.green),
                  ),
                  title: Text(
                    context.tr('Share via WhatsApp (Direct Chat)'),
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    context.tr('Opens chat with pre-filled summary'),
                    style: GoogleFonts.inter(fontSize: 12.sp),
                  ),
                  onTap: () {
                    Navigator.pop(bc);
                    _shareViaWhatsApp(context);
                  },
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.red.shade50,
                    child: Icon(Icons.picture_as_pdf_outlined, color: Colors.red),
                  ),
                  title: Text(
                    context.tr('Share PDF Document'),
                    style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    context.tr('Generates PDF and opens sharing menu'),
                    style: GoogleFonts.inter(fontSize: 12.sp),
                  ),
                  onTap: () {
                    Navigator.pop(bc);
                    _sharePdfFile(context);
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }



  // ── Screen UI ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final taxes          = invoiceData['taxes']          as List<dynamic>? ?? [];
    final services       = invoiceData['services']       as List<dynamic>? ?? [];
    final tradingItems   = invoiceData['trading_items']  as List<dynamic>? ?? [];
    final currencySymbol = context.watch<AuthProvider>().currencySymbol;

    final allItems = <Map<String, dynamic>>[];
    for (final s in services) {
      final qty = _toDouble(s['qty'], 1.0);
      final qtyStr = qty > 1 ? ' (x${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)})' : '';
      allItems.add({
        'name': '${s['name'] ?? ''}$qtyStr',
        'rate': _toDouble(s['rate']),
        'discount': _toDouble(s['discount']),
        'raw_service': s,
        'is_operational': false,
      });
    }
    for (final t in tradingItems) {
      final isOp = t['is_operational'] == true;
      final qty = _toDouble(t['qty'], 1.0);
      final qtyStr = qty > 1 ? ' (x${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)})' : '';
      final name = isOp ? '${t['item_name'] ?? 'Stock Item'}$qtyStr' : '${t['item_name'] ?? 'Stock Item'}$qtyStr';
      allItems.add({
        'name': name,
        'rate': isOp ? 0.0 : _toDouble(t['rate']),
        'discount': isOp ? 0.0 : _toDouble(t['discount']),
        'is_operational': isOp,
      });
    }

    // Sort services & items by price high to low
    allItems.sort((a, b) {
      final rateA = _toDouble(a['rate']);
      final rateB = _toDouble(b['rate']);
      return rateB.compareTo(rateA);
    });

    final bool hasAnyDiscount =
        allItems.any((s) => _toDouble(s['discount']) > 0);

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(context.tr('Invoice Details'),
            style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        backgroundColor: Color(0xFF000080),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.share),
            onPressed: () => _shareInvoice(context),
            tooltip: context.tr('Share Invoice'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
          padding: EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Invoice header ───────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(context.tr('INVOICE'),
                      style: GoogleFonts.inter(
                          fontSize: 24.sp,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF000080),
                          letterSpacing: 1)),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Text(context.tr('PAID'),
                        style: GoogleFonts.inter(
                            color: Colors.green.shade700,
                            fontWeight: FontWeight.bold,
                            fontSize: 12.sp)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(invoiceNumber,
                  style: GoogleFonts.inter(
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w600)),
              Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Divider()),

              // ── Customer & Vehicle ───────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr('BILLED TO'),
                            style: GoogleFonts.inter(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey.shade500,
                                letterSpacing: 0.5)),
                        SizedBox(height: 6),
                        Text(customer['name'] ?? '',
                            style: GoogleFonts.inter(
                                fontWeight: FontWeight.w700, fontSize: 15.sp)),
                        if ((customer['phone'] ?? '').toString().isNotEmpty) ...[
                          SizedBox(height: 2),
                          Text(customer['phone'].toString(),
                              style: GoogleFonts.inter(
                                  color: Colors.grey.shade600, fontSize: 13.sp)),
                        ],
                        if ((customer['address'] ?? '').toString().isNotEmpty) ...[
                          SizedBox(height: 2),
                          Text(customer['address'].toString(),
                              style: GoogleFonts.inter(
                                  color: Colors.grey.shade600, fontSize: 12.sp)),
                        ],
                        if ((customer['tax_number'] ?? '').toString().isNotEmpty) ...[
                          SizedBox(height: 2),
                          Text("Tax/TRN: ${customer['tax_number']}",
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700,
                                  fontSize: 12.sp)),
                        ],
                        if ((customer['tin_number'] ?? '').toString().isNotEmpty) ...[
                          SizedBox(height: 2),
                          Text("TIN: ${customer['tin_number']}",
                              style: GoogleFonts.inter(
                                  color: Colors.grey.shade600, fontSize: 12.sp)),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(context.tr('VEHICLE'),
                          style: GoogleFonts.inter(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade500,
                              letterSpacing: 0.5)),
                      SizedBox(height: 6),
                       Text(vehicle['no'] ?? vehicle['number'] ?? '',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w700, fontSize: 15.sp)),
                      SizedBox(height: 2),
                      Text(
                          (vehicle['vehicle_type'] != null && vehicle['vehicle_type'].toString().isNotEmpty)
                              ? "${vehicle['vehicle_type']} - ${vehicle['type']}"
                              : (vehicle['type'] ?? ''),
                          style: GoogleFonts.inter(
                              color: Colors.grey.shade600, fontSize: 13.sp)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // ── Services ─────────────────────────────────────────────────
              Text(context.tr('SERVICES'),
                  style: GoogleFonts.inter(
                      fontSize: 10.sp,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade500,
                      letterSpacing: 0.5)),
              const SizedBox(height: 10),

              // Column headers when discounts exist
              if (hasAnyDiscount)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(
                        child: Text(context.tr('Service'),
                            style: GoogleFonts.inter(
                                fontSize: 11.sp,
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w600))),
                    SizedBox(
                        width: 68,
                        child: Text(context.tr('Rate'),
                            textAlign: TextAlign.right,
                            style: GoogleFonts.inter(
                                fontSize: 11.sp,
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w600))),
                    SizedBox(
                        width: 68,
                        child: Text(context.tr('Disc.'),
                            textAlign: TextAlign.right,
                            style: GoogleFonts.inter(
                                fontSize: 11.sp,
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w600))),
                    SizedBox(
                        width: 76,
                        child: Text(context.tr('Net'),
                            textAlign: TextAlign.right,
                            style: GoogleFonts.inter(
                                fontSize: 11.sp,
                                color: Colors.grey.shade500,
                                fontWeight: FontWeight.w600))),
                  ]),
                ),

              // Items rows
              for (int i = 0; i < allItems.length; i++) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                      vertical: 10, horizontal: 8),
                  decoration: BoxDecoration(
                    color: i.isEven
                        ? Colors.grey.shade50
                        : Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      hasAnyDiscount
                          ? Row(children: [
                              Expanded(
                                child: Text(allItems[i]['name'] ?? '',
                                    style: GoogleFonts.inter(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.sp,
                                        color: Color(0xFF1e293b))),
                              ),
                              SizedBox(
                                width: 68,
                                child: Text(
                                  context.tr('$currencySymbol${_fmt(allItems[i]['rate'])}'),
                                  textAlign: TextAlign.right,
                                  style: GoogleFonts.inter(
                                      fontSize: 13.sp,
                                      color: Colors.grey.shade700),
                                ),
                              ),
                              SizedBox(
                                width: 68,
                                child: Text(
                                  _toDouble(allItems[i]['discount']) > 0
                                      ? '-$currencySymbol${_fmt(allItems[i]['discount'])}'
                                      : '—',
                                  textAlign: TextAlign.right,
                                  style: GoogleFonts.inter(
                                    fontSize: 13.sp,
                                    color: _toDouble(allItems[i]['discount']) > 0
                                        ? Colors.green.shade600
                                        : Colors.grey.shade400,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 76,
                                child: Text(
                                  context.tr('$currencySymbol${_fmt(
                                    _toDouble(allItems[i]['rate']) -
                                        _toDouble(allItems[i]['discount']),
                                  )}'),
                                  textAlign: TextAlign.right,
                                  style: GoogleFonts.inter(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.sp,
                                      color: Color(0xFF000080)),
                                ),
                              ),
                            ])
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(allItems[i]['name'] ?? '',
                                      style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14.sp,
                                          color: Color(0xFF1e293b))),
                                ),
                                if (allItems[i]['is_operational'] == true)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.shade100,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      context.tr('Operational'),
                                      style: GoogleFonts.inter(fontSize: 10.sp, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                    ),
                                  )
                                else
                                  Text(
                                    context.tr('$currencySymbol${_fmt(allItems[i]['rate'])}'),
                                    style: GoogleFonts.inter(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.sp,
                                        color: Color(0xFF000080)),
                                  ),
                              ],
                            ),
                      if (allItems[i]['raw_service'] != null && _getServiceDetailText(allItems[i]['raw_service'], currencySymbol).isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          _getServiceDetailText(allItems[i]['raw_service'], currencySymbol),
                          style: GoogleFonts.inter(
                            fontSize: 11.sp,
                            color: Colors.blue.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider()),

              // ── Totals summary ────────────────────────────────────────────
              _summaryRow('Subtotal',
                  '$currencySymbol${_fmt(invoiceData['subtotal'])}'),
              if ((double.tryParse(
                          invoiceData['discount']?.toString() ?? '0') ??
                      0) >
                  0) ...[
                const SizedBox(height: 8),
                _summaryRow(
                  'Total Discount',
                  '-$currencySymbol${_fmt(invoiceData['discount'])}',
                  valueColor: Colors.green.shade600,
                ),
              ],
              if (taxes.isNotEmpty)
                for (final tax in taxes) ...[
                  const SizedBox(height: 8),
                  _summaryRow(
                    tax['name']?.toString() ?? 'Tax',
                    '$currencySymbol${_fmt(tax['amount'])}',
                  ),
                ]
              else if ((double.tryParse(
                          invoiceData['tax_amount']?.toString() ?? '0') ??
                      0) >
                  0) ...[
                const SizedBox(height: 8),
                _summaryRow(
                    'Tax', '$currencySymbol${_fmt(invoiceData['tax_amount'])}'),
              ],
              const SizedBox(height: 16),
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Color(0xFF000080).withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(context.tr('Total'),
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w800, fontSize: 17.sp)),
                    Text(context.tr('$currencySymbol${_fmt(invoiceData['total'])}'),
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.w900,
                            fontSize: 20.sp,
                            color: Color(0xFF000080))),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // ── Buttons ───────────────────────────────────────────────────
              ElevatedButton.icon(
                onPressed: () => _shareInvoice(context),
                icon: const Icon(Icons.share),
                label: Text(context.tr('Share Invoice'),
                    style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Color(0xFF000080),
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () =>
                    Navigator.popUntil(context, (route) => route.isFirst),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.grey.shade700,
                  side: BorderSide(color: Colors.grey.shade300),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(context.tr('Back to Dashboard'),
                    style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: GoogleFonts.inter(
                color: Colors.grey.shade600, fontSize: 13.sp)),
        Text(value,
            style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                fontSize: 13.sp,
                color: valueColor ?? Color(0xFF1e293b))),
      ],
    );
  }
}
