import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';

bool get hasCamera =>
    kIsWeb || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
      backgroundColor: error ? AppColors.danger : null,
      behavior: SnackBarBehavior.floating,
    ));
}

Future<bool> confirm(BuildContext context, String msg, {String yes = 'أيوه، كمّل'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(msg, style: const TextStyle(fontSize: 15, height: 1.5)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لأ')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return r == true;
}

/// Camera on phones; on the shop computer a USB scanner just types into the box.
Future<String?> scanCode(BuildContext context, {String title = 'امسح الباركود أو الـ IMEI'}) {
  if (!hasCamera) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c, autofocus: true, textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'امسح بالقارئ أو اكتب الرقم'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('تمام'))],
      ),
    );
  }
  return Navigator.push<String>(context, MaterialPageRoute(builder: (_) => _ScannerPage(title: title)));
}

class _ScannerPage extends StatefulWidget {
  const _ScannerPage({required this.title});
  final String title;
  @override
  State<_ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<_ScannerPage> {
  final _ctrl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool _done = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.title),
        actions: [IconButton(icon: const Icon(Icons.flash_on), onPressed: () => _ctrl.toggleTorch())],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: _ctrl,
          onDetect: (cap) {
            if (_done) return;
            final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
            if (v.isEmpty) return;
            _done = true;
            Navigator.pop(context, v.trim());
          },
        ),
        Center(
          child: Container(
            width: 280, height: 140,
            decoration: BoxDecoration(border: Border.all(color: AppColors.goldBright, width: 3), borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const Positioned(
          bottom: 40, left: 0, right: 0,
          child: Text('وجّه الكاميرا على باركود الـ IMEI اللي على العلبة أو اطلب *#06#',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 14)),
        ),
      ]),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, this.color, this.onTap, this.icon});
  final String value, label;
  final Color? color;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Material(
      color: t.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: t.dividerColor.withOpacity(.25))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              if (icon != null) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Icon(icon, size: 18, color: color ?? t.colorScheme.primary)),
              Expanded(child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color))),
            ]),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 12.5, color: t.hintColor)),
          ]),
        ),
      ),
    );
  }
}

/// Tiles in a responsive grid: 2 across on a phone, more on the shop computer.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, box) {
        final cols = box.maxWidth > 900 ? 4 : box.maxWidth > 560 ? 3 : 2;
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          if (trailing != null) trailing!,
        ]),
      );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.danger = false});
  final String text;
  final bool danger;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsetsDirectional.only(end: 6, top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: danger ? AppColors.dangerSoft : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: danger ? AppColors.danger : null)),
      );
}

/// A labelled dropdown of strings.
class Pick extends StatelessWidget {
  const Pick({super.key, required this.label, required this.value, required this.items, required this.onChanged});
  final String label, value;
  final List<String> items;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        value: items.contains(value) ? value : items.first,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))],
        onChanged: (v) => onChanged(v ?? items.first),
      );
}

/// Two fields side by side on wide screens, stacked on narrow ones.
class Pair extends StatelessWidget {
  const Pair(this.a, this.b, {super.key});
  final Widget a, b;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: 10),
          Expanded(child: b),
        ]),
      );
}

class Gap extends StatelessWidget {
  const Gap([this.h = 12, Key? key]) : super(key: key);
  final double h;
  @override
  Widget build(BuildContext context) => SizedBox(height: h);
}

/// A centered, width-limited page body so the shop computer doesn't stretch forms across the screen.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.max = 900});
  final List<Widget> children;
  final double max;
  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: max),
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 96), children: children),
        ),
      );
}
