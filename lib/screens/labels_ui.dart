import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/labels.dart';
import '../data/models.dart';
import '../data/providers.dart';
import '../widgets/common.dart';

/// Print barcode stickers, optionally asking how many copies first.
Future<void> printLabelsUi(BuildContext context, WidgetRef ref, List<LabelData> labels, {int? askCopies}) async {
  final usable = labels.where((l) => l.code.isNotEmpty).toList();
  if (usable.isEmpty) return toast(context, 'مافيش كود يتطبع. اكتب كود للصنف الأول.', error: true);
  var copies = 1;
  if (askCopies != null) {
    final c = TextEditingController(text: '${askCopies < 1 ? 1 : askCopies}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('كام ملصق؟'),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'العدد'), onSubmitted: (_) => Navigator.pop(d, true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('اطبع')),
        ],
      ),
    );
    if (ok != true) return;
    copies = toNum(c.text).toInt().clamp(1, 500);
  }
  final shop = ref.read(shopProvider).valueOrNull ?? Shop();
  try {
    await LabelPrinter.printLabels(shop, usable, copies: copies);
  } catch (e) {
    if (context.mounted) toast(context, 'الطباعة ماتمتش: $e', error: true);
  }
}
