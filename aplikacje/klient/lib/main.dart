import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'core.dart';
import 'fb.dart';
import 'konto.dart';
import 'koszyk.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initFirebase();
  runApp(const KlientApp());
}

class KlientApp extends StatelessWidget {
  const KlientApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Włoska Robota',
        debugShowCheckedModeBanner: false,
        theme: appTheme(),
        home: const Shell(),
      );
}

/// Dane pobierane na żywo ze strony (z zapasem w aplikacji, gdy brak internetu).
class Live {
  Map<String, dynamic> cfg = {};
  Map<String, dynamic> info = {};
  Map<String, dynamic> menu = {};
  Map<String, dynamic> al = {};
  bool online = false;
  Shop get shop => Shop.from(cfg, info);

  static Future<Map<String, dynamic>> _asset(String f) async =>
      jsonDecode(await rootBundle.loadString('assets/$f')) as Map<String, dynamic>;

  static Future<Live> load() async {
    final l = Live();
    final r = await Future.wait([
      fetchConfig(),
      fetchJson('info.json'),
      fetchJson('menu.json'),
      fetchJson('alergeny.json'),
    ]);
    l.cfg = r[0];
    l.online = r[0].isNotEmpty;
    l.info = r[1].isNotEmpty ? r[1] : await _asset('info.json');
    l.menu = r[2].isNotEmpty ? r[2] : await _asset('menu.json');
    l.al = r[3].isNotEmpty ? r[3] : await _asset('alergeny.json');
    return l;
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  Live? live;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final l = await Live.load();
    if (mounted) setState(() => live = l);
  }

  @override
  Widget build(BuildContext context) {
    final l = live;
    if (l == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final pages = <Widget>[
      MenuPage(live: l, onRefresh: reload),
      HoursPage(live: l, onRefresh: reload),
      KontoPage(live: l),
      DeliveryPage(live: l),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Włoska Robota'),
        actions: [
          IconButton(
            tooltip: 'Zadzwoń',
            icon: const Icon(Icons.phone),
            onPressed: callPizzeria,
          ),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.local_pizza_outlined), selectedIcon: Icon(Icons.local_pizza), label: 'Menu'),
          NavigationDestination(icon: Icon(Icons.schedule_outlined), selectedIcon: Icon(Icons.schedule), label: 'Godziny'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Konto'),
          NavigationDestination(icon: Icon(Icons.delivery_dining_outlined), selectedIcon: Icon(Icons.delivery_dining), label: 'Dowóz'),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ komunikat

Widget? noticeBar(Map<String, dynamic> cfg) {
  final n = cfg['notice'];
  if (n is! Map || n['active'] != true || '${n['text'] ?? ''}'.isEmpty) return null;
  final now = DateTime.now().millisecondsSinceEpoch;
  if (n['from'] is int && (n['from'] as int) > now) return null;
  if (n['until'] is int && (n['until'] as int) < now) return null;
  final warn = '${n['type']}' == 'warn' || '${n['type']}' == 'warning';
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      color: warn ? const Color(0xFFFFE9B0) : const Color(0xFFE3F0FF),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(children: [
      Icon(warn ? Icons.warning_amber : Icons.info_outline),
      const SizedBox(width: 10),
      Expanded(child: Text('${n['text']}', style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );
}

// ------------------------------------------------------------------ menu

const alNames = {
  1: 'Gluten', 2: 'Skorupiaki', 3: 'Jaja', 4: 'Ryby', 5: 'Orzeszki ziemne', 6: 'Soja', 7: 'Laktoza',
  8: 'Orzechy', 9: 'Seler', 10: 'Gorczyca', 11: 'Sezam', 12: 'Dwutlenek siarki', 13: 'Łubin', 14: 'Mięczaki',
};

class Dish {
  final String name, key, cat, desc, priceText;
  final double price;
  final bool available, alOk;
  final List<int> has, may;
  Dish(this.name, this.key, this.cat, this.desc, this.priceText, this.price, this.available, this.alOk, this.has, this.may);
}

List<int> _ints(dynamic v) => v is List ? v.whereType<num>().map((e) => e.toInt()).toList() : <int>[];

({List<List<String>> cats, List<Dish> dishes}) buildMenu(Live l) {
  final cfg = l.cfg;
  final prices = cfg['prices'] is Map ? cfg['prices'] as Map : const {};
  final hidden = cfg['hidden'] is Map ? cfg['hidden'] as Map : const {};
  final unav = cfg['unavailable'] is Map ? cfg['unavailable'] as Map : const {};
  final alMap = <String, Map>{};
  for (final a in (l.al['items'] as List? ?? const [])) {
    final m = a as Map;
    alMap[cleanName('${m['name']}').toLowerCase()] = m;
  }
  final cats = <List<String>>[];
  for (final c in (l.menu['categories'] as List? ?? const [])) {
    final m = c as Map;
    cats.add(['${m['id']}', '${m['name']}']);
  }
  final dishes = <Dish>[];
  for (final it in (l.menu['items'] as List? ?? const [])) {
    final m = it as Map;
    final key = '${m['key']}';
    if (hidden[key] == true) continue;
    final pt = '${prices[key] ?? m['priceText']}';
    final a = alMap[cleanName('${m['name']}').toLowerCase()];
    final comp = a != null ? '${a['comp'] ?? ''}' : '${m['description'] ?? ''}';
    dishes.add(Dish(cleanName('${m['name']}'), key, '${m['category']}', comp, pt, priceNum(pt), unav[key] != true,
        a != null ? a['ok'] == true : false, a != null ? _ints(a['has']) : [], a != null ? _ints(a['may']) : []));
  }
  final ids = cats.map((e) => e[0]).toSet();
  for (final p in (cfg['products'] is List ? cfg['products'] as List : const [])) {
    if (p is! Map || '${p['name'] ?? ''}'.isEmpty || '${p['price'] ?? ''}'.isEmpty) continue;
    var cat = '${p['cat']}';
    if (cat == 'swojskie' && !ids.contains('swojskie')) {
      cats.add(['swojskie', 'Pizze swojskie']);
      ids.add('swojskie');
    }
    if (!ids.contains(cat)) cat = 'dodatki';
    final ok = p['alok'] == true;
    dishes.add(Dish(cleanName('${p['name']}'), '${p['name']}'.toLowerCase(), cat, '${p['desc'] ?? ''}', '${p['price']}',
        priceNum(p['price']), p['unavail'] != true, ok, ok ? _ints(p['al']) : [], ok ? _ints(p['alm']) : []));
  }
  return (cats: cats, dishes: dishes);
}

class MenuPage extends StatefulWidget {
  final Live live;
  final Future<void> Function() onRefresh;
  const MenuPage({super.key, required this.live, required this.onRefresh});
  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  String? cat;
  final Set<int> avoid = {};

  @override
  Widget build(BuildContext context) {
    final m = buildMenu(widget.live);
    final shown = m.dishes.where((d) => cat == null || d.cat == cat).toList();
    final nb = noticeBar(widget.live.cfg);
    return Scaffold(
      floatingActionButton: ValueListenableBuilder<List<CartLine>>(
        valueListenable: cart,
        builder: (_, lines, __) {
          if (lines.isEmpty) return const SizedBox.shrink();
          final n = lines.fold<int>(0, (a, b) => a + b.qty);
          return FloatingActionButton.extended(
            onPressed: () => openCart(context, widget.live),
            icon: const Icon(Icons.shopping_basket),
            label: Text('Koszyk ($n) · ${zl(cartTotal())}'),
          );
        },
      ),
      body: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
          children: [
            if (nb != null) nb,
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(label: const Text('Wszystko'), selected: cat == null, onSelected: (_) => setState(() => cat = null)),
                ),
                for (final c in m.cats)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(c[1]), selected: cat == c[0], onSelected: (_) => setState(() => cat = c[0])),
                  ),
              ]),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(avoid.isEmpty ? 'Unikam alergenów…' : 'Unikam: ${avoid.map((e) => alNames[e]).join(', ')}',
                  style: const TextStyle(fontSize: 14)),
              children: [
                Wrap(spacing: 6, children: [
                  for (final e in alNames.entries)
                    FilterChip(
                      label: Text(e.value),
                      selected: avoid.contains(e.key),
                      onSelected: (v) => setState(() => v ? avoid.add(e.key) : avoid.remove(e.key)),
                    ),
                ]),
              ],
            ),
            for (final d in shown) _dishCard(d),
            if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Brak pozycji.')),
            const SizedBox(height: 8),
            const Text(
              'Alergeny: czerwone = zawiera, żółte = może zawierać. W razie wątpliwości zapytaj obsługę: $kPhoneShow.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dishCard(Dish d) {
    final clash = d.has.where(avoid.contains).toList();
    final maybe = d.may.where(avoid.contains).toList();
    final bg = clash.isNotEmpty
        ? const Color(0xFFFFDAD6)
        : maybe.isNotEmpty
            ? const Color(0xFFFFF1C2)
            : null;
    return Card(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(d.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
            Text(d.priceText, style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          if (d.desc.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(d.desc)),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 2, children: [
            if (!d.alOk)
              const Chip(label: Text('alergeny do potwierdzenia'), visualDensity: VisualDensity.compact)
            else if (d.has.isEmpty && d.may.isEmpty)
              const Chip(label: Text('brak alergenów'), visualDensity: VisualDensity.compact)
            else ...[
              for (final n in d.has)
                Chip(
                  label: Text('${alNames[n]} $n', style: const TextStyle(fontSize: 12)),
                  backgroundColor: const Color(0xFFFFB4AB),
                  visualDensity: VisualDensity.compact,
                ),
              for (final n in d.may)
                Chip(
                  label: Text('${alNames[n]} $n?', style: const TextStyle(fontSize: 12)),
                  backgroundColor: const Color(0xFFFFE08A),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ]),
          Align(
            alignment: Alignment.centerRight,
            child: d.available
                ? FilledButton.tonalIcon(
                    onPressed: () {
                      addToCart(d);
                      toast(context, 'Dodano: ${d.name}');
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Do koszyka'),
                  )
                : const Text('Niedostępne dziś', style: TextStyle(color: kRed, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ godziny

class HoursPage extends StatelessWidget {
  final Live live;
  final Future<void> Function() onRefresh;
  const HoursPage({super.key, required this.live, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final shop = live.shop;
    final now = DateTime.now();
    final st = shop.status(now);
    final closures = shop.upcomingClosures(now);
    final nb = noticeBar(live.cfg);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        if (nb != null) nb,
        Card(
          color: st.$1 ? const Color(0xFFD7F5DC) : const Color(0xFFFFDAD6),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(children: [
              Icon(st.$1 ? Icons.check_circle : Icons.cancel, size: 40, color: st.$1 ? Colors.green[800] : kRed),
              const SizedBox(height: 6),
              Text(st.$2, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(st.$3, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            ]),
          ),
        ),
        if (closures.isNotEmpty)
          Card(
            color: const Color(0xFFFFF1C2),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('🚫 Zamknięte dni', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                for (final c in closures) Text('• $c', style: const TextStyle(fontSize: 15)),
              ]),
            ),
          ),
        const SizedBox(height: 8),
        const Text('Godziny otwarcia', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        for (final i in [1, 2, 3, 4, 5, 6, 0])
          ListTile(
            dense: true,
            title: Text(dayNames[i][0].toUpperCase() + dayNames[i].substring(1),
                style: TextStyle(fontWeight: now.weekday % 7 == i ? FontWeight.w800 : FontWeight.w500)),
            trailing: Text(shop.days[i] == null ? 'zamknięte' : '${hhmm(shop.days[i]![0])} – ${hhmm(shop.days[i]![1])}'),
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('W święta ustawowo wolne od pracy możemy być zamknięci. Zamówienia: telefonicznie $kPhoneShow.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ dowóz i kontakt

class Place {
  final String name;
  final double? fee, min, freeFrom;
  Place(this.name, this.fee, this.min, this.freeFrom);
}

double? _num(dynamic v) => v is num ? v.toDouble() : null;

List<Place> deliveryPlaces(Live l) {
  dynamic raw;
  final d = l.cfg['delivery'];
  if (d is Map && d['places'] is List && (d['places'] as List).isNotEmpty) raw = d['places'];
  raw ??= (l.info['delivery'] is Map ? (l.info['delivery'] as Map)['places'] : null) ?? [];
  return (raw as List).map<Place>((p) {
    if (p is Map) return Place('${p['name']}', _num(p['fee']), _num(p['min']), _num(p['freeFrom']));
    return Place('$p', null, null, null);
  }).toList();
}

String _norm(String s) => s
    .toLowerCase()
    .replaceAll('ą', 'a').replaceAll('ć', 'c').replaceAll('ę', 'e').replaceAll('ł', 'l')
    .replaceAll('ń', 'n').replaceAll('ó', 'o').replaceAll('ś', 's').replaceAll('ź', 'z').replaceAll('ż', 'z')
    .trim();

class DeliveryPage extends StatefulWidget {
  final Live live;
  const DeliveryPage({super.key, required this.live});
  @override
  State<DeliveryPage> createState() => _DeliveryPageState();
}

class _DeliveryPageState extends State<DeliveryPage> {
  final ctl = TextEditingController();
  String q = '';

  @override
  Widget build(BuildContext context) {
    final places = deliveryPlaces(widget.live);
    final found = q.isEmpty ? null : places.where((p) => _norm(p.name) == _norm(q)).toList();
    final info = widget.live.info;
    final links = info['links'] is Map ? info['links'] as Map : const {};
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text('🚚 Czy dowozimy do Ciebie?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      TextField(
        controller: ctl,
        decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Wpisz swoją miejscowość'),
        onChanged: (v) => setState(() => q = v),
      ),
      if (found != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: found.isNotEmpty
              ? Text('✅ Tak, dowozimy do: ${found.first.name}.${_cond(found.first)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1B5E20)))
              : const Text('Nie widzę tej miejscowości na liście. Zadzwoń, to sprawdzimy: $kPhoneShow',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kRed)),
        ),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 4, children: [
        for (final p in places)
          ActionChip(label: Text(p.name), onPressed: () => setState(() { ctl.text = p.name; q = p.name; })),
      ]),
      const Divider(height: 32),
      const Text('Kontakt', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      ListTile(
        leading: const Icon(Icons.phone),
        title: const Text('Zadzwoń i zamów'),
        subtitle: const Text(kPhoneShow),
        onTap: callPizzeria,
      ),
      ListTile(
        leading: const Icon(Icons.map),
        title: const Text('Dojazd w mapach'),
        subtitle: const Text('Głuponie 103, 64-316 Kuślin'),
        onTap: () => openUrl('${links['map'] ?? 'https://www.google.com/maps/search/?api=1&query=Włoska+Robota+Głuponie+103+Kuślin'}'),
      ),
      ListTile(
        leading: const Icon(Icons.facebook),
        title: const Text('Facebook'),
        onTap: () => openUrl('${links['facebook'] ?? 'https://www.facebook.com/'}'),
      ),
      ListTile(
        leading: const Icon(Icons.star_outline),
        title: const Text('Oceń nas w Google'),
        onTap: () => openUrl('${widget.live.cfg['googleReviewUrl'] ?? links['googleReviews'] ?? kSite}'),
      ),
      ListTile(
        leading: const Icon(Icons.language),
        title: const Text('Strona wloskarobota.eu'),
        onTap: () => openUrl(kSite),
      ),
      const SizedBox(height: 8),
      const Text('Zamówienia przyjmujemy telefonicznie. Płatność gotówką lub kartą przy odbiorze/dowozie.',
          style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]);
  }

  String _cond(Place p) {
    final b = <String>[];
    if (p.fee != null && p.fee! > 0) b.add('dowóz ${zl(p.fee!)}');
    if (p.min != null && p.min! > 0) b.add('min. zamówienie ${zl(p.min!)}');
    if (p.freeFrom != null && p.freeFrom! > 0) b.add('dowóz 0 zł od ${zl(p.freeFrom!)}');
    return b.isEmpty ? '' : ' (${b.join(', ')})';
  }
}
