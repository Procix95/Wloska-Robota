import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'adm.dart';
import 'core.dart';
import 'fb.dart';
import 'ustawienia.dart';

const alNames = {
  1: 'Gluten', 2: 'Skorupiaki', 3: 'Jaja', 4: 'Ryby', 5: 'Orzeszki ziemne', 6: 'Soja', 7: 'Laktoza',
  8: 'Orzechy', 9: 'Seler', 10: 'Gorczyca', 11: 'Sezam', 12: 'Dwutlenek siarki', 13: 'Łubin', 14: 'Mięczaki',
};
const prodCats = [
  ['klasyczne', 'Klasyczne'], ['miesne', 'Mięsne'], ['vege', 'Wege'], ['swojskie', 'Pizze swojskie'],
  ['sosy', 'Sosy'], ['makarony', 'Makarony'], ['dodatki', 'Dodatki'],
];
const badgeNames = {'hit': '🔥 Hit', 'ostra': '🌶 Ostra', 'wege': '🌱 Wege', 'nowosc': '⭐ Nowość', 'polecamy': '👍 Polecamy'};

/// Zakładka „Strona": lista działów, każdy otwiera się w osobnym ekranie.
class SiteMenuPage extends StatelessWidget {
  const SiteMenuPage({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, Widget)>[
      ('📢', 'Komunikat, ceny i dostępność', const SiteAdminPage()),
      ('🍕', 'Pizza dnia', const DishAdminPage()),
      ('🎯', 'Akcje i specjalne dni', const CampaignsPage()),
      ('➕', 'Własne produkty', const ProductsPage()),
      ('🚚', 'Dowóz', const DeliveryAdminPage()),
      ('🕐', 'Godziny otwarcia i zamknięte dni', const HoursAdminPage()),
      ('⭐', 'Opinie i linki Google', const ReviewsPage()),
    ];
    return ListView(padding: const EdgeInsets.all(10), children: [
      for (final it in items)
        Card(
          child: ListTile(
            leading: Text(it.$1, style: const TextStyle(fontSize: 26)),
            title: Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SubPage(it.$2, it.$3))),
          ),
        ),
    ]);
  }
}

class SubPage extends StatelessWidget {
  final String title;
  final Widget body;
  const SubPage(this.title, this.body, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title, style: const TextStyle(fontSize: 17))), body: body);
}

// ------------------------------------------------------------------ pizza dnia

class DishAdminPage extends StatefulWidget {
  const DishAdminPage({super.key});
  @override
  State<DishAdminPage> createState() => _DishAdminPageState();
}

class _DishAdminPageState extends State<DishAdminPage> {
  Map<String, dynamic> cfg = {};
  List<List<String>> names = []; // [key, name]
  String key = '';
  bool on = false, loading = true, saving = false;
  final text = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      cfg = await cfgDoc();
      final menu = await fetchJson('menu.json');
      names = [for (final it in (menu['items'] as List? ?? const [])) ['${(it as Map)['key']}', cleanName('${it['name']}')]];
      for (final p in (cfg['products'] is List ? cfg['products'] as List : const [])) {
        if (p is Map) names.add(['${p['name']}'.toLowerCase(), cleanName('${p['name']}')]);
      }
      final d = cfg['dish'];
      if (d is Map) {
        key = '${d['key'] ?? ''}';
        text.text = '${d['text'] ?? ''}';
        on = d['active'] == true;
      }
      if (!names.any((n) => n[0] == key)) key = '';
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    setState(() => saving = true);
    try {
      await saveCfg({'dish': {'key': key, 'text': text.text.trim(), 'active': on && key.isNotEmpty}});
      if (mounted) toast(context, 'Zapisano. Zmiany są już na stronie.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text('Wybierz pozycję, którą wyróżnimy jako „Pizza dnia".', style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        initialValue: key.isEmpty ? null : key,
        isExpanded: true,
        decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Pozycja'),
        items: [for (final n in names) DropdownMenuItem(value: n[0], child: Text(n[1]))],
        onChanged: (v) => setState(() => key = v ?? ''),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: text,
        maxLines: 2,
        maxLength: 160,
        decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Krótki opis (opcjonalnie)'),
      ),
      SwitchListTile(title: const Text('Pokazuj pizzę dnia na stronie'), value: on, onChanged: (v) => setState(() => on = v)),
      saveBar(saving, save),
    ]);
  }
}

// ------------------------------------------------------------------ akcje i specjalne dni

class _Camp {
  final String id;
  final TextEditingController text;
  String type;
  bool active;
  DateTime? from, until;
  String hFrom, hTo;
  _Camp(this.id, String t, this.type, this.active, this.from, this.until, this.hFrom, this.hTo) : text = TextEditingController(text: t);
}

class CampaignsPage extends StatefulWidget {
  const CampaignsPage({super.key});
  @override
  State<CampaignsPage> createState() => _CampaignsPageState();
}

class _CampaignsPageState extends State<CampaignsPage> {
  final list = <_Camp>[];
  bool loading = true, saving = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final cfg = await cfgDoc();
      for (final c in (cfg['campaigns'] is List ? cfg['campaigns'] as List : const [])) {
        if (c is! Map) continue;
        list.add(_Camp('${c['id'] ?? randId()}', '${c['text'] ?? ''}', ['info', 'promo', 'warn'].contains('${c['type']}') ? '${c['type']}' : 'info',
            c['active'] == true, tsOrNull(c['from'])?.toDate(), tsOrNull(c['until'])?.toDate(), '${c['hFrom'] ?? ''}', '${c['hTo'] ?? ''}'));
      }
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> pickDate(_Camp c, bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? c.from : c.until) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d != null) setState(() => from ? c.from = d : c.until = d);
  }

  Future<void> pickHour(_Camp c, bool from) async {
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 12, minute: 0));
    if (t != null) setState(() => from ? c.hFrom = '${pad2(t.hour)}:${pad2(t.minute)}' : c.hTo = '${pad2(t.hour)}:${pad2(t.minute)}');
  }

  Future<void> save() async {
    final out = <Map<String, Object?>>[];
    for (final c in list) {
      final t = c.text.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.isEmpty && c.from == null && c.until == null) continue;
      if (t.isEmpty) return toast(context, 'Wpisz treść każdej akcji.');
      if (c.from != null && c.until != null && c.until!.isBefore(c.from!)) return toast(context, 'W akcji „${t.length > 30 ? t.substring(0, 30) : t}" data „do" jest przed datą „od".');
      if ((c.hFrom.isEmpty) != (c.hTo.isEmpty)) return toast(context, 'W akcji „${t.length > 30 ? t.substring(0, 30) : t}" podaj obie godziny albo żadnej.');
      out.add({
        'id': c.id,
        'text': t,
        'type': c.type,
        'active': c.active,
        'from': c.from == null ? null : Timestamp.fromDate(DateTime(c.from!.year, c.from!.month, c.from!.day)),
        'until': c.until == null ? null : Timestamp.fromDate(DateTime(c.until!.year, c.until!.month, c.until!.day, 23, 59, 59)),
        'hFrom': c.hFrom,
        'hTo': c.hTo,
      });
    }
    if (out.length > 10) return toast(context, 'Maksymalnie 10 akcji.');
    setState(() => saving = true);
    try {
      await saveCfg({'campaigns': out});
      if (mounted) toast(context, 'Zapisano. Zmiany są już na stronie.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    String dd(DateTime? d) => d == null ? 'bez daty' : '${pad2(d.day)}.${pad2(d.month)}.${d.year}';
    return ListView(padding: const EdgeInsets.all(10), children: [
      const Text('Baner na stronie w wybranym okresie (np. promocja na weekend, godziny happy hour).', style: TextStyle(color: Colors.black54)),
      for (var i = 0; i < list.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: list[i].text, maxLength: 200, maxLines: 2, decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Treść akcji')),
              Row(children: [
                Expanded(
                  child: DropdownButton<String>(
                    value: list[i].type,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 'info', child: Text('Informacja')),
                      DropdownMenuItem(value: 'promo', child: Text('Promocja')),
                      DropdownMenuItem(value: 'warn', child: Text('Uwaga')),
                    ],
                    onChanged: (v) => setState(() => list[i].type = v ?? 'info'),
                  ),
                ),
                Switch(value: list[i].active, onChanged: (v) => setState(() => list[i].active = v)),
                const Text('włączona'),
              ]),
              Wrap(spacing: 8, children: [
                OutlinedButton(onPressed: () => pickDate(list[i], true), child: Text('Od: ${dd(list[i].from)}')),
                OutlinedButton(onPressed: () => pickDate(list[i], false), child: Text('Do: ${dd(list[i].until)}')),
                OutlinedButton(onPressed: () => pickHour(list[i], true), child: Text('Godz. od: ${list[i].hFrom.isEmpty ? '—' : list[i].hFrom}')),
                OutlinedButton(onPressed: () => pickHour(list[i], false), child: Text('Godz. do: ${list[i].hTo.isEmpty ? '—' : list[i].hTo}')),
                TextButton(
                  onPressed: () => setState(() {
                    list[i].from = null;
                    list[i].until = null;
                    list[i].hFrom = '';
                    list[i].hTo = '';
                  }),
                  child: const Text('Wyczyść terminy'),
                ),
              ]),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => list.removeAt(i)), icon: const Icon(Icons.delete_outline), label: const Text('Usuń'))),
            ]),
          ),
        ),
      OutlinedButton.icon(onPressed: () => setState(() => list.add(_Camp(randId(), '', 'promo', true, null, null, '', ''))), icon: const Icon(Icons.add), label: const Text('Dodaj akcję')),
      saveBar(saving, save),
    ]);
  }
}

// ------------------------------------------------------------------ dowóz

class _Place {
  final TextEditingController name, fee, min, free;
  _Place(String n, dynamic f, dynamic m, dynamic fr)
      : name = TextEditingController(text: n),
        fee = TextEditingController(text: f is num ? '$f'.replaceAll('.', ',') : ''),
        min = TextEditingController(text: m is num ? '$m'.replaceAll('.', ',') : ''),
        free = TextEditingController(text: fr is num ? '$fr'.replaceAll('.', ',') : '');
}

class DeliveryAdminPage extends StatefulWidget {
  const DeliveryAdminPage({super.key});
  @override
  State<DeliveryAdminPage> createState() => _DeliveryAdminPageState();
}

class _DeliveryAdminPageState extends State<DeliveryAdminPage> {
  final list = <_Place>[];
  bool loading = true, saving = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final cfg = await cfgDoc();
      var raw = cfg['delivery'] is Map ? (cfg['delivery'] as Map)['places'] : null;
      if (raw is! List || raw.isEmpty) {
        final info = await fetchJson('info.json');
        raw = info['delivery'] is Map ? (info['delivery'] as Map)['places'] : [];
      }
      for (final p in (raw as List? ?? const [])) {
        if (p is Map) {
          list.add(_Place('${p['name']}', p['fee'], p['min'], p['freeFrom']));
        } else {
          list.add(_Place('$p', null, null, null));
        }
      }
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    final out = <Map<String, Object?>>[];
    final seen = <String>{};
    for (final p in list) {
      final name = p.name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final fee = parseZl(p.fee.text), min = parseZl(p.min.text), fr = parseZl(p.free.text);
      if (name.isEmpty && fee == null && min == null && fr == null) continue;
      if (name.isEmpty) return toast(context, 'Wpisz nazwę każdej miejscowości.');
      if ([fee, min, fr].any((x) => x != null && x.isNaN)) return toast(context, 'Popraw kwoty przy „$name" (np. 8 lub 8,50).');
      if (!seen.add(name.toLowerCase())) return toast(context, 'Miejscowość „$name" jest na liście dwa razy.');
      out.add({'name': name, 'fee': fee, 'min': min, 'freeFrom': fr});
    }
    setState(() => saving = true);
    try {
      await saveCfg({'delivery': {'places': out}});
      if (mounted) toast(context, 'Zapisano. Zmiany są już na stronie.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    InputDecoration d(String l) => InputDecoration(labelText: l, isDense: true, border: const OutlineInputBorder());
    return ListView(padding: const EdgeInsets.all(10), children: [
      const Text('Miejscowości, do których dowozisz. Kwoty w zł (puste = bez opłaty / bez minimum).', style: TextStyle(color: Colors.black54)),
      for (var i = 0; i < list.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Row(children: [
                Expanded(child: TextField(controller: list[i].name, decoration: d('Miejscowość'))),
                IconButton(onPressed: () => setState(() => list.removeAt(i)), icon: const Icon(Icons.delete_outline)),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: list[i].fee, keyboardType: TextInputType.number, decoration: d('Dowóz'))),
                const SizedBox(width: 6),
                Expanded(child: TextField(controller: list[i].min, keyboardType: TextInputType.number, decoration: d('Minimum'))),
                const SizedBox(width: 6),
                Expanded(child: TextField(controller: list[i].free, keyboardType: TextInputType.number, decoration: d('Dowóz 0 zł od'))),
              ]),
            ]),
          ),
        ),
      OutlinedButton.icon(onPressed: () => setState(() => list.add(_Place('', null, null, null))), icon: const Icon(Icons.add), label: const Text('Dodaj miejscowość')),
      saveBar(saving, save),
    ]);
  }
}

// ------------------------------------------------------------------ opinie i linki

class _Rev {
  final String id;
  final TextEditingController name, text, when;
  int stars;
  _Rev(this.id, String n, String t, String w, this.stars)
      : name = TextEditingController(text: n),
        text = TextEditingController(text: t),
        when = TextEditingController(text: w);
}

class ReviewsPage extends StatefulWidget {
  const ReviewsPage({super.key});
  @override
  State<ReviewsPage> createState() => _ReviewsPageState();
}

class _ReviewsPageState extends State<ReviewsPage> {
  final list = <_Rev>[];
  final gReview = TextEditingController(), gMaps = TextEditingController();
  bool loading = true, saving = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final cfg = await cfgDoc();
      gReview.text = '${cfg['googleReviewUrl'] ?? ''}';
      gMaps.text = '${cfg['googleMapsUrl'] ?? ''}';
      for (final r in (cfg['reviews'] is List ? cfg['reviews'] as List : const [])) {
        if (r is Map) list.add(_Rev('${r['id'] ?? randId()}', '${r['name'] ?? ''}', '${r['text'] ?? ''}', '${r['when'] ?? ''}', (r['stars'] is int) ? r['stars'] as int : 5));
      }
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    final out = <Map<String, Object?>>[];
    for (final r in list) {
      final name = r.name.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final text = r.text.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.isEmpty && text.isEmpty) continue;
      if (name.isEmpty || text.isEmpty) return toast(context, 'Uzupełnij autora i treść każdej opinii.');
      final w = r.when.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      out.add({
        'id': r.id,
        'name': name.length > 40 ? name.substring(0, 40) : name,
        'stars': r.stars,
        'when': w.length > 30 ? w.substring(0, 30) : w,
        'text': text.length > 400 ? text.substring(0, 400) : text,
      });
    }
    if (out.length > 12) return toast(context, 'Maksymalnie 12 opinii.');
    final a = gReview.text.trim(), b = gMaps.text.trim();
    if ((a.isNotEmpty && !RegExp(r'^https://\S+$').hasMatch(a)) || (b.isNotEmpty && !RegExp(r'^https://\S+$').hasMatch(b))) {
      return toast(context, 'Linki muszą zaczynać się od https://');
    }
    setState(() => saving = true);
    try {
      await saveCfg({'reviews': out, 'googleReviewUrl': a, 'googleMapsUrl': b});
      if (mounted) toast(context, 'Zapisano. Zmiany są już na stronie.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(10), children: [
      TextField(controller: gReview, keyboardType: TextInputType.url, decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Link „Dodaj opinię" w Google (https://…)')),
      const SizedBox(height: 8),
      TextField(controller: gMaps, keyboardType: TextInputType.url, decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Link do opinii w Mapach Google (https://…)')),
      const SizedBox(height: 12),
      const Text('Opinie pokazywane na stronie (wklejone ręcznie, do 12)', style: TextStyle(fontWeight: FontWeight.w800)),
      for (var i = 0; i < list.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(children: [
              Row(children: [
                Expanded(child: TextField(controller: list[i].name, maxLength: 40, decoration: const InputDecoration(labelText: 'Autor', isDense: true))),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: list[i].stars,
                  items: [for (var s = 5; s >= 1; s--) DropdownMenuItem(value: s, child: Text('★' * s))],
                  onChanged: (v) => setState(() => list[i].stars = v ?? 5),
                ),
              ]),
              TextField(controller: list[i].when, maxLength: 30, decoration: const InputDecoration(labelText: 'Kiedy (np. 2 tygodnie temu)', isDense: true)),
              TextField(controller: list[i].text, maxLength: 400, maxLines: 3, decoration: const InputDecoration(labelText: 'Treść opinii')),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => list.removeAt(i)), icon: const Icon(Icons.delete_outline), label: const Text('Usuń'))),
            ]),
          ),
        ),
      OutlinedButton.icon(onPressed: () => setState(() => list.add(_Rev(randId(), '', '', '', 5))), icon: const Icon(Icons.add), label: const Text('Dodaj opinię')),
      saveBar(saving, save),
    ]);
  }
}

// ------------------------------------------------------------------ własne produkty

class _Prod {
  final Map<String, dynamic> orig;
  final String id;
  final TextEditingController name, price, desc, tags;
  String cat;
  bool unavail, alok;
  final Set<String> badges;
  final Set<int> al, alm;
  _Prod(this.orig, this.id, String n, String p, String d, String t, this.cat, this.unavail, this.alok, this.badges, this.al, this.alm)
      : name = TextEditingController(text: n),
        price = TextEditingController(text: p),
        desc = TextEditingController(text: d),
        tags = TextEditingController(text: t);
}

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  final list = <_Prod>[];
  Set<String> staticKeys = {};
  bool loading = true, saving = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Set<int> _ints(dynamic v) => v is List ? v.whereType<num>().map((e) => e.toInt()).toSet() : <int>{};

  Future<void> load() async {
    try {
      final cfg = await cfgDoc();
      final menu = await fetchJson('menu.json');
      staticKeys = {for (final it in (menu['items'] as List? ?? const [])) '${(it as Map)['key']}'};
      for (final p in (cfg['products'] is List ? cfg['products'] as List : const [])) {
        if (p is! Map) continue;
        list.add(_Prod(Map<String, dynamic>.from(p), '${p['id'] ?? randId()}', '${p['name'] ?? ''}', '${p['price'] ?? ''}', '${p['desc'] ?? ''}',
            (p['tags'] is List ? (p['tags'] as List).join(', ') : ''), prodCats.any((c) => c[0] == '${p['cat']}') ? '${p['cat']}' : 'dodatki',
            p['unavail'] == true, p['alok'] == true,
            (p['badges'] is List ? (p['badges'] as List).map((e) => '$e').where(badgeNames.containsKey).toSet() : <String>{}), _ints(p['al']), _ints(p['alm'])));
      }
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    final out = <Map<String, Object?>>[];
    final used = {...staticKeys};
    for (final p in list) {
      final name = p.name.text.replaceAll(RegExp(r'\s+'), ' ').trim().toUpperCase();
      final desc = p.desc.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.isEmpty && p.price.text.trim().isEmpty && desc.isEmpty) continue;
      if (name.isEmpty) return toast(context, 'Wpisz nazwę każdego produktu.');
      final price = normPrice(p.price.text);
      if (price == null) return toast(context, 'Popraw cenę produktu „$name" (np. 39 zł).');
      final k = cleanName(name).toLowerCase();
      if (!used.add(k)) return toast(context, 'Produkt „$name" już istnieje w menu. Zmień nazwę.');
      final al = p.al.toList()..sort();
      final alm = p.alm.where((n) => !p.al.contains(n)).toList()..sort();
      final tags = p.tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).take(3).map((t) => t.length > 20 ? t.substring(0, 20) : t).toList();
      final o = Map<String, Object?>.from(p.orig);
      o.addAll({
        'id': p.id,
        'name': name,
        'price': price,
        'cat': p.cat,
        'desc': desc,
        'tags': tags,
        'badges': p.badges.toList(),
        'unavail': p.unavail,
        'alok': p.alok,
        'al': al,
        'alm': alm,
      });
      o.putIfAbsent('qz', () => '');
      out.add(o);
    }
    if (out.length > 40) return toast(context, 'Maksymalnie 40 własnych produktów.');
    setState(() => saving = true);
    try {
      await saveCfg({'products': out});
      if (mounted) toast(context, 'Zapisano. Produkty są już na stronie i w aplikacji klienta.');
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(10), children: [
      const Text('Produkty dodane w panelu pojawiają się na stronie i w aplikacji klienta tak samo jak pozostałe pozycje menu.', style: TextStyle(color: Colors.black54)),
      for (var i = 0; i < list.length; i++) _card(i),
      OutlinedButton.icon(
        onPressed: () => setState(() => list.add(_Prod({}, randId(), '', '', '', '', 'klasyczne', false, false, <String>{}, <int>{}, <int>{}))),
        icon: const Icon(Icons.add),
        label: const Text('Dodaj produkt'),
      ),
      saveBar(saving, save),
    ]);
  }

  Widget _card(int i) {
    final p = list[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: p.name, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Nazwa', isDense: true)),
          Row(children: [
            Expanded(child: TextField(controller: p.price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cena (np. 39)', isDense: true))),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButton<String>(
                value: p.cat,
                isExpanded: true,
                items: [for (final c in prodCats) DropdownMenuItem(value: c[0], child: Text(c[1]))],
                onChanged: (v) => setState(() => p.cat = v ?? 'dodatki'),
              ),
            ),
          ]),
          TextField(controller: p.desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Opis / skład', isDense: true)),
          TextField(controller: p.tags, decoration: const InputDecoration(labelText: 'Znaczki, po przecinku (np. 30cm, 24h)', isDense: true)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final b in badgeNames.entries)
              FilterChip(
                label: Text(b.value),
                selected: p.badges.contains(b.key),
                onSelected: (v) => setState(() => v ? p.badges.add(b.key) : p.badges.remove(b.key)),
              ),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('Niedostępne dziś'), value: p.unavail, onChanged: (v) => setState(() => p.unavail = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('Znam alergeny tego produktu'), value: p.alok, onChanged: (v) => setState(() => p.alok = v)),
          if (p.alok) ...[
            const Text('Zawiera:', style: TextStyle(fontWeight: FontWeight.w700)),
            Wrap(spacing: 4, children: [
              for (final a in alNames.entries)
                FilterChip(
                  label: Text('${a.value} (${a.key})', style: const TextStyle(fontSize: 12)),
                  selected: p.al.contains(a.key),
                  onSelected: (v) => setState(() => v ? p.al.add(a.key) : p.al.remove(a.key)),
                ),
            ]),
            const Text('Może zawierać:', style: TextStyle(fontWeight: FontWeight.w700)),
            Wrap(spacing: 4, children: [
              for (final a in alNames.entries)
                FilterChip(
                  label: Text('${a.value} (${a.key})', style: const TextStyle(fontSize: 12)),
                  selected: p.alm.contains(a.key),
                  onSelected: (v) => setState(() => v ? p.alm.add(a.key) : p.alm.remove(a.key)),
                ),
            ]),
          ],
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(() => list.removeAt(i)), icon: const Icon(Icons.delete_outline), label: const Text('Usuń produkt'))),
        ]),
      ),
    );
  }
}
