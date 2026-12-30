import 'package:flutter/material.dart';
import 'core.dart';
import 'fb.dart';

const _order = [1, 2, 3, 4, 5, 6, 0];

String _pl(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

Future<Map<String, dynamic>> _cfgDoc() async {
  final s = await fs.doc('site/config').get();
  return s.data() ?? <String, dynamic>{};
}

// ------------------------------------------------------------------ godziny i zamknięte dni

class HoursAdminPage extends StatefulWidget {
  const HoursAdminPage({super.key});
  @override
  State<HoursAdminPage> createState() => _HoursAdminPageState();
}

class _HoursAdminPageState extends State<HoursAdminPage> {
  bool loading = true, saving = false;
  String err = '';
  List<List<int>?> days = List.filled(7, null);
  List<Map<String, String>> off = [];
  Set<String> hol = {...allHol};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final cfg = await _cfgDoc();
      final info = await fetchJson('info.json');
      final shop = Shop.from(cfg, info);
      final today = isoDate(DateTime.now());
      final o = shop.off.where((e) => e['t']!.compareTo(today) >= 0).toList();
      for (final c in shop.closed) {
        if (c.compareTo(today) >= 0) o.add({'f': c, 't': c, 'n': ''});
      }
      o.sort((a, b) => a['f']!.compareTo(b['f']!));
      setState(() {
        days = shop.days.map((e) => e == null ? null : [e[0], e[1]]).toList();
        off = o;
        hol = {...shop.hol};
        loading = false;
      });
    } catch (e) {
      setState(() {
        err = authError(e);
        loading = false;
      });
    }
  }

  Future<void> pick(int d, int idx) async {
    final cur = days[d]![idx];
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (t != null) setState(() => days[d]![idx] = t.hour * 60 + t.minute);
  }

  Future<void> addOff() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Zamknięte od – do (jeden dzień: kliknij ten sam dwa razy)',
      saveText: 'Dalej',
    );
    if (r == null || !mounted) return;
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${shortDate(isoDate(r.start))} – ${shortDate(isoDate(r.end))}'),
        content: TextField(controller: ctl, maxLength: 60, decoration: const InputDecoration(labelText: 'Powód (np. Urlop)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Anuluj')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Dodaj')),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        off.add({'f': isoDate(r.start), 't': isoDate(r.end), 'n': ctl.text.trim()});
        off.sort((a, b) => a['f']!.compareTo(b['f']!));
      });
    }
  }

  Future<void> save() async {
    for (final i in _order) {
      final d = days[i];
      if (d != null && d[0] >= d[1]) {
        toast(context, '${_pl(dayNames[i])}: otwarcie musi być wcześniej niż zamknięcie.');
        return;
      }
    }
    setState(() => saving = true);
    try {
      await fs.doc('site/config').update({
        'hours': {
          'days': days.map((e) => e == null ? null : {'o': e[0], 'c': e[1]}).toList(),
          'closed': <String>[],
          'off': off,
          'hol': hol.toList(),
        }
      });
      if (mounted) toast(context, 'Zapisano. Strona i aplikacja klienta pokażą to od razu.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (err.isNotEmpty) return Center(child: Text(err));
    return ListView(padding: const EdgeInsets.all(10), children: [
      const Text('Godziny otwarcia', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      for (final i in _order)
        Row(children: [
          Expanded(
            child: SwitchListTile(
              dense: true,
              title: Text(_pl(dayNames[i])),
              value: days[i] != null,
              onChanged: (v) => setState(() => days[i] = v ? [12 * 60, 20 * 60] : null),
            ),
          ),
          if (days[i] != null) ...[
            TextButton(onPressed: () => pick(i, 0), child: Text(hhmm(days[i]![0]))),
            const Text('–'),
            TextButton(onPressed: () => pick(i, 1), child: Text(hhmm(days[i]![1]))),
          ] else
            const Padding(padding: EdgeInsets.only(right: 24), child: Text('zamknięte')),
        ]),
      const Divider(height: 28),
      Row(children: [
        const Expanded(child: Text('🚫 Zamknięte dni', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        FilledButton.icon(onPressed: addOff, icon: const Icon(Icons.add), label: const Text('Dodaj')),
      ]),
      if (off.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Brak zaplanowanych zamknięć.')),
      for (var k = 0; k < off.length; k++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(off[k]['f'] == off[k]['t'] ? shortDate(off[k]['f']!) : '${shortDate(off[k]['f']!)} – ${shortDate(off[k]['t']!)}'),
          subtitle: Text(off[k]['n']!.isEmpty ? 'bez opisu' : off[k]['n']!),
          trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => off.removeAt(k))),
        ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Święta, w które jesteśmy zamknięci'),
        children: [
          Row(children: [
            TextButton(onPressed: () => setState(() => hol = {...allHol}), child: const Text('Zaznacz wszystkie')),
            TextButton(onPressed: () => setState(() => hol = {}), child: const Text('Odznacz wszystkie')),
          ]),
          for (final k in allHol)
            CheckboxListTile(
              dense: true,
              title: Text(holLabels[k] ?? k),
              value: hol.contains(k),
              onChanged: (v) => setState(() => v == true ? hol.add(k) : hol.remove(k)),
            ),
        ],
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: saving ? null : save,
        icon: const Icon(Icons.save),
        label: Text(saving ? 'Zapisuję…' : 'Zapisz'),
      ),
      const SizedBox(height: 30),
    ]);
  }
}

// ------------------------------------------------------------------ ceny, dostępność, komunikat

class _Row {
  final String key, name, orig;
  final bool custom;
  final TextEditingController price;
  bool unav;
  _Row(this.key, this.name, this.orig, this.custom, String price, this.unav) : price = TextEditingController(text: price);
}

class SiteAdminPage extends StatefulWidget {
  const SiteAdminPage({super.key});
  @override
  State<SiteAdminPage> createState() => _SiteAdminPageState();
}

class _SiteAdminPageState extends State<SiteAdminPage> {
  bool loading = true, saving = false;
  String err = '';
  Map<String, dynamic> cfg = {};
  final rows = <_Row>[];
  final noticeText = TextEditingController();
  String noticeType = 'info';
  bool noticeOn = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      cfg = await _cfgDoc();
      final menu = await fetchJson('menu.json');
      final prices = cfg['prices'] is Map ? Map<String, dynamic>.from(cfg['prices'] as Map) : <String, dynamic>{};
      final unav = cfg['unavailable'] is Map ? Map<String, dynamic>.from(cfg['unavailable'] as Map) : <String, dynamic>{};
      rows.clear();
      for (final it in (menu['items'] as List? ?? const [])) {
        final m = it as Map;
        final k = '${m['key']}';
        rows.add(_Row(k, cleanName('${m['name']}'), '${m['priceText']}', false, '${prices[k] ?? m['priceText']}', unav[k] == true));
      }
      for (final p in (cfg['products'] is List ? cfg['products'] as List : const [])) {
        if (p is! Map) continue;
        rows.add(_Row('${p['name']}'.toLowerCase(), cleanName('${p['name']}'), '${p['price']}', true, '${p['price']}', p['unavail'] == true));
      }
      final n = cfg['notice'];
      if (n is Map) {
        noticeText.text = '${n['text'] ?? ''}';
        noticeType = ['info', 'promo', 'warn'].contains('${n['type']}') ? '${n['type']}' : 'info';
        noticeOn = n['active'] == true;
      }
      setState(() => loading = false);
    } catch (e) {
      setState(() {
        err = authError(e);
        loading = false;
      });
    }
  }

  String? normPrice(String v) {
    var s = v.replaceAll('\u00a0', ' ').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (RegExp(r'^\d+([.,]\d{1,2})?$').hasMatch(s)) s = '$s zł';
    s = s.replaceFirst(RegExp(r'\s?zł$', caseSensitive: false), ' zł');
    return RegExp(r'^\d+([.,]\d{1,2})? zł$').hasMatch(s) ? s : null;
  }

  Future<void> save() async {
    final prices = cfg['prices'] is Map ? Map<String, dynamic>.from(cfg['prices'] as Map) : <String, dynamic>{};
    final unav = cfg['unavailable'] is Map ? Map<String, dynamic>.from(cfg['unavailable'] as Map) : <String, dynamic>{};
    final products = cfg['products'] is List ? (cfg['products'] as List).map((e) => e is Map ? Map<String, dynamic>.from(e) : e).toList() : [];
    for (final r in rows) {
      final p = normPrice(r.price.text);
      if (p == null) {
        toast(context, 'Popraw cenę przy: ${r.name} (np. 36 zł).');
        return;
      }
      if (r.custom) {
        for (final e in products) {
          if (e is Map && '${e['name']}'.toLowerCase() == r.key) {
            e['price'] = p;
            e['unavail'] = r.unav;
          }
        }
      } else {
        if (p == r.orig) {
          prices.remove(r.key);
        } else {
          prices[r.key] = p;
        }
        if (r.unav) {
          unav[r.key] = true;
        } else {
          unav.remove(r.key);
        }
      }
    }
    final text = noticeText.text.trim();
    setState(() => saving = true);
    try {
      await fs.doc('site/config').update({
        'prices': prices,
        'unavailable': unav,
        'products': products,
        'notice.text': text,
        'notice.type': noticeType,
        'notice.active': noticeOn && text.isNotEmpty,
      });
      if (mounted) toast(context, 'Zapisano. Strona i aplikacja klienta pokażą to od razu.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (err.isNotEmpty) return Center(child: Text(err));
    return ListView(padding: const EdgeInsets.all(10), children: [
      const Text('Komunikat na górze strony', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      TextField(
        controller: noticeText,
        maxLines: 2,
        decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Treść komunikatu'),
      ),
      Row(children: [
        Expanded(
          child: DropdownButton<String>(
            value: noticeType,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: 'info', child: Text('Informacja (zielony)')),
              DropdownMenuItem(value: 'promo', child: Text('Promocja (złoty)')),
              DropdownMenuItem(value: 'warn', child: Text('Uwaga (czerwony)')),
            ],
            onChanged: (v) => setState(() => noticeType = v ?? 'info'),
          ),
        ),
        Switch(value: noticeOn, onChanged: (v) => setState(() => noticeOn = v)),
        const Text('włączony'),
      ]),
      const Divider(height: 28),
      const Text('Ceny i dostępność', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const Text('Przełącznik wyłączony = „Niedostępne dziś".', style: TextStyle(fontSize: 12, color: Colors.black54)),
      for (final r in rows)
        Row(children: [
          Expanded(flex: 5, child: Text(r.name + (r.custom ? ' ★' : ''), style: const TextStyle(fontWeight: FontWeight.w600))),
          SizedBox(
            width: 90,
            child: TextField(
              controller: r.price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
            ),
          ),
          Switch(value: !r.unav, onChanged: (v) => setState(() => r.unav = !v)),
        ]),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: saving ? null : save,
        icon: const Icon(Icons.save),
        label: Text(saving ? 'Zapisuję…' : 'Zapisz'),
      ),
      const SizedBox(height: 8),
      const Text('Dodawanie nowych produktów, alergeny, plakietki, zdjęcia, rangi, kody i reszta: zakładka „Pełny panel".',
          style: TextStyle(fontSize: 12, color: Colors.black54)),
      const SizedBox(height: 30),
    ]);
  }
}
