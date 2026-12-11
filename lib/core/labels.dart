import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import 'format.dart';

/// One sticker: a line of text, a smaller line, the barcode and the price.
class LabelData {
  const LabelData({required this.title, this.sub = '', required this.code, this.price = 0});
  final String title, sub, code;
  final double price;

  factory LabelData.unit(Unit u) => LabelData(title: u.title, sub: u.specs, code: u.imei, price: u.retail);
  factory LabelData.item(Item it) => LabelData(title: it.name, sub: it.cat, code: it.code, price: it.retail);
}

/// Barcode stickers for the label printer (Xprinter and the like). Each sticker is
/// one PDF page the size of the label, sent to the printer's own Windows driver.
class LabelPrinter {
  static pw.Font? _ar, _arBold, _latin;

  static Future<void> _loadFonts() async {
    _ar ??= pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'));
    _arBold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'));
    _latin ??= pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
  }

  // ---- settings saved on this device
  static const sizes = <(int, int)>[(50, 25), (40, 30), (40, 25), (58, 40)];

  static Future<(int, int)> size() async {
    final p = await SharedPreferences.getInstance();
    return (p.getInt('labelW') ?? 50, p.getInt('labelH') ?? 25);
  }

  static Future<void> setSize(int w, int h) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('labelW', w);
    await p.setInt('labelH', h);
  }

  static Future<bool> showPrice() async => (await SharedPreferences.getInstance()).getBool('labelPrice') ?? true;
  static Future<void> setShowPrice(bool v) async => (await SharedPreferences.getInstance()).setBool('labelPrice', v);
  static Future<bool> showShop() async => (await SharedPreferences.getInstance()).getBool('labelShop') ?? true;
  static Future<void> setShowShop(bool v) async => (await SharedPreferences.getInstance()).setBool('labelShop', v);

  static Future<String?> printerUrl() async => (await SharedPreferences.getInstance()).getString('labelPrinter');
  static Future<void> setPrinterUrl(String? url) async {
    final p = await SharedPreferences.getInstance();
    url == null ? await p.remove('labelPrinter') : await p.setString('labelPrinter', url);
  }

  /// Print [labels], each repeated [copies] times. Straight to the saved label
  /// printer when there is one, otherwise the print dialog opens.
  static Future<void> printLabels(Shop shop, List<LabelData> labels, {int copies = 1}) async {
    final todo = [for (final l in labels) if (l.code.isNotEmpty) for (var i = 0; i < copies; i++) l];
    if (todo.isEmpty) return;
    final (w, h) = await size();
    final bytes = await labelsPdf(shop, todo, w: w, h: h, price: await showPrice(), shopName: await showShop());
    final url = await printerUrl();
    final page = PdfPageFormat(w * PdfPageFormat.mm, h * PdfPageFormat.mm);
    if (url != null && (await Printing.info()).canListPrinters) {
      for (final p in await Printing.listPrinters()) {
        if (p.url == url) {
          await Printing.directPrintPdf(printer: p, onLayout: (_) async => bytes, name: 'ملصقات', format: page);
          return;
        }
      }
    }
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'ملصقات', format: page);
  }

  static Future<Uint8List> labelsPdf(Shop shop, List<LabelData> labels,
      {int w = 50, int h = 25, bool price = true, bool shopName = true}) async {
    await _loadFonts();
    final k = (h / 25).clamp(.8, 1.6);      // scale text with the label height
    pw.TextStyle st(double s, {bool bold = false}) =>
        pw.TextStyle(fontSize: s * k, fontWeight: bold ? pw.FontWeight.bold : null, lineSpacing: 0);
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: _ar!, bold: _arBold!, fontFallback: [_latin!]));
    final fmtPage = PdfPageFormat(w * PdfPageFormat.mm, h * PdfPageFormat.mm, marginAll: 1.5 * PdfPageFormat.mm);
    for (final l in labels) {
      doc.addPage(pw.Page(
        pageFormat: fmtPage,
        textDirection: pw.TextDirection.rtl,
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(children: [
            pw.Expanded(child: pw.Text(l.title, maxLines: 1, overflow: pw.TextOverflow.clip, style: st(7.5, bold: true))),
            if (shopName && shop.title.isNotEmpty) pw.Text(shop.title, maxLines: 1, style: st(5.5)),
          ]),
          if (l.sub.isNotEmpty) pw.Text(l.sub, maxLines: 1, overflow: pw.TextOverflow.clip, style: st(6)),
          pw.SizedBox(height: .8 * PdfPageFormat.mm),
          pw.Expanded(
            child: pw.BarcodeWidget(
              barcode: pw.Barcode.code128(),
              data: l.code,
              drawText: true,
              textStyle: pw.TextStyle(font: _latin, fontSize: 6 * k),
            ),
          ),
          if (price && l.price > 0) ...[
            pw.SizedBox(height: .5 * PdfPageFormat.mm),
            pw.Text('${fmt(l.price)} ج.م', textAlign: pw.TextAlign.center, style: st(8.5, bold: true)),
          ],
        ]),
      ));
    }
    return doc.save();
  }
}
