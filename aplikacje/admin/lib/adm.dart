// Wspólne pomocnicze funkcje panelu administratora (zapis do site/config i formularze).
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'core.dart';
import 'fb.dart';

Future<Map<String, dynamic>> cfgDoc() async {
  final s = await fs.doc('site/config').get();
  return s.data() ?? <String, dynamic>{};
}

/// Zapisuje tylko podane pola ustawień strony (reszta zostaje jak była).
Future<void> saveCfg(Map<String, Object?> fields) => fs.doc('site/config').update(fields);

String randId() {
  const a = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return List.generate(10, (_) => a[r.nextInt(a.length)]).join();
}

String genCode([String prefix = '']) {
  const a = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  final body = List.generate(6, (_) => a[r.nextInt(a.length)]).join();
  return prefix.isEmpty ? body : '$prefix-$body';
}

/// Kwota jak na stronie: pusto = null, błąd = NaN.
double? parseZl(String v) {
  final s = v.trim().replaceAll(',', '.');
  if (s.isEmpty) return null;
  if (!RegExp(r'^\d{1,4}(\.\d{1,2})?$').hasMatch(s)) return double.nan;
  return double.parse(s);
}

String? normPrice(String v) {
  var s = v.replaceAll('\u00a0', ' ').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(s)) s = '$s zł';
  s = s.replaceFirst(RegExp(r'\s?zł$', caseSensitive: false), ' zł');
  return RegExp(r'^\d+([.,]\d{1,2})? zł$').hasMatch(s) ? s : null;
}

/// Pasek stanu: ładowanie / błąd / zawartość.
class Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload) builder;
  const Loader({super.key, required this.load, required this.builder});
  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? data;
  String err = '';
  bool busy = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      busy = data == null;
      err = '';
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => err = authError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (busy) return const Center(child: CircularProgressIndicator());
    if (data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(err.isEmpty ? 'Brak danych.' : err, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            FilledButton(onPressed: reload, child: const Text('Spróbuj ponownie')),
          ]),
        ),
      );
    }
    return widget.builder(context, data as T, reload);
  }
}

Widget saveBar(bool saving, VoidCallback onSave) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: FilledButton.icon(
        onPressed: saving ? null : onSave,
        icon: const Icon(Icons.save),
        label: Text(saving ? 'Zapisuję…' : 'Zapisz'),
      ),
    );

Future<bool> confirmDlg(BuildContext c, String text) async =>
    (await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Nie')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Tak')),
        ],
      ),
    )) ==
    true;

Timestamp? tsOrNull(dynamic v) => v is Timestamp ? v : null;
