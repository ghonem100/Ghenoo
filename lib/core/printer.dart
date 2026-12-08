import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import 'brand.dart';
import 'format.dart';

/// Receipts as a small PDF sent to the printer's own driver. That way the thermal
/// receipt printer on the shop computer, a normal printer, or the phone's share
/// sheet all work, and Arabic comes out shaped correctly.
class ReceiptPrinter {
  static pw.Font? _ar, _arBold, _latin;

  static Future<void> _loadFonts() async {
    _ar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'));
    _arBold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'));
    _latin ??= pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
  }

  // ---- settings saved on this device (each computer has its own printer)
  static Future<int> paperMm() async => (await SharedPreferences.getInstance()).getInt('paperMm') ?? 80;
  static Future<void> setPaperMm(int mm) async => (await SharedPreferences.getInstance()).setInt('paperMm', mm);
  static Future<String?> printerUrl() async => (await SharedPreferences.getInstance()).getString('receiptPrinter');
  static Future<void> setPrinterUrl(String? url) async {
    final p = await SharedPreferences.getInstance();
    url == null ? await p.remove('receiptPrinter') : await p.setString('receiptPrinter', url);
  }

  static Future<bool> canChoosePrinter() async => (await Printing.info()).canListPrinters;
  static Future<List<Printer>> printers() => Printing.listPrinters();

  /// Print straight to the saved receipt printer when there is one; otherwise open the print dialog.
  static Future<void> printInvoice(Shop shop, Invoice inv) async {
    final mm = await paperMm();
    final bytes = await invoicePdf(shop, inv, mm: mm);
    final url = await printerUrl();
    if (url != null && await canChoosePrinter()) {
      for (final p in await printers()) {
        if (p.url == url) {
          await Printing.directPrintPdf(printer: p, onLayout: (_) async => bytes, name: 'فاتورة ${inv.no}');
          return;
        }
      }
    }
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'فاتورة ${inv.no}', format: _format(mm));
  }

  static PdfPageFormat _format(int mm) =>
      PdfPageFormat(mm * PdfPageFormat.mm, double.infinity, marginAll: (mm >= 80 ? 4 : 2) * PdfPageFormat.mm);

  static Future<Uint8List> invoicePdf(Shop shop, Invoice inv, {int mm = 80}) async {
    await _loadFonts();
    final small = mm < 80;
    double sz(double s) => small ? s - 1.5 : s;
    pw.TextStyle st(double s, {bool bold = false}) => pw.TextStyle(fontSize: sz(s), fontWeight: bold ? pw.FontWeight.bold : null);
    final dash = pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: .8, height: 10);
    pw.Widget row(String a, String b, {bool bold = false, double size = 10}) => pw.Row(children: [
          pw.Expanded(child: pw.Text(a, style: st(size, bold: bold))),
          pw.Text(b, style: st(size, bold: bold)),
        ]);

    final returned = inv.returned.toSet();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: _ar!, bold: _arBold!, fontFallback: [_latin!]));
    doc.addPage(pw.Page(
      pageFormat: _format(mm),
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Text(shop.title, textAlign: pw.TextAlign.center, style: st(16, bold: true)),
        if (shop.addr.isNotEmpty) pw.Text(shop.addr, textAlign: pw.TextAlign.center, style: st(9)),
        if (shop.phone.isNotEmpty)
          pw.Text(shop.phone, textAlign: pw.TextAlign.center, style: st(9), textDirection: pw.TextDirection.ltr),
        dash,
        row(inv.kind == 'sale' ? 'فاتورة بيع' : 'فاتورة', inv.no, bold: true, size: 11),
        pw.Text(fmtTime(inv.createdAt), style: st(9)),
        if (inv.partyName.isNotEmpty) pw.Text('العميل: ${inv.partyName}', style: st(10)),
        if (inv.staffName.isNotEmpty) pw.Text('البايع: ${inv.staffName}', style: st(9)),
        dash,
        for (var i = 0; i < inv.lines.length; i++) ...[
          pw.Text(inv.lines[i].name + (returned.contains(i) ? '  (مرتجع)' : ''), style: st(10.5, bold: true)),
          if (inv.lines[i].imei.isNotEmpty)
            pw.Text('IMEI ${inv.lines[i].imei}', style: st(9), textDirection: pw.TextDirection.ltr, textAlign: pw.TextAlign.right),
          row(inv.lines[i].qty > 1 ? '${fmt(inv.lines[i].qty)} × ${fmt(inv.lines[i].price)}' : '', fmt(inv.lines[i].total)),
          if (inv.lines[i].warrantyDays > 0)
            pw.Text('ضمان ${fmt(inv.lines[i].warrantyDays)} يوم — لحد ${fmtDate(inv.createdAt.add(Duration(days: inv.lines[i].warrantyDays)))}',
                style: st(8.5)),
          pw.SizedBox(height: 4),
        ],
        dash,
        if (inv.discount > 0) ...[row('المجموع', money(inv.subtotal)), row('خصم', money(inv.discount))],
        row('الإجمالي', money(inv.total), bold: true, size: 13),
        if (inv.due > 0.5) ...[row('المدفوع', money(inv.paid)), row('الباقي', money(inv.due), bold: true, size: 12)],
        if (inv.returnedValue > 0) row('مرتجع', money(inv.returnedValue)),
        if (shop.terms.isNotEmpty) ...[dash, pw.Text(shop.terms, style: st(8.5))],
        pw.SizedBox(height: 8),
        pw.Text('$appName · $appTagline', textAlign: pw.TextAlign.center, style: st(7.5)),
        pw.SizedBox(height: 10),   // room for the cutter
      ]),
    ));
    return doc.save();
  }
}
