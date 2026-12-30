import 'dart:async';
import 'package:flutter/material.dart';
import 'core.dart';
import 'dane.dart';
import 'fb.dart';
import 'konto.dart';
import 'koszyk.dart';
import 'menu.dart';
import 'start.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initFirebase();
  runApp(const KlientApp());
}

final GlobalKey<ScaffoldMessengerState> msgKey = GlobalKey<ScaffoldMessengerState>();

class KlientApp extends StatelessWidget {
  const KlientApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Włoska Robota',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: msgKey,
        theme: klientTheme(),
        home: const Shell(),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  Live? live;
  Timer? timer;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 60), (_) => reload());
    reload();
    if (fbReady) {
      listenGoogleLogin('wloskarobota', (m, ok) {
        msgKey.currentState?.showSnackBar(SnackBar(content: Text(m)));
        if (ok && mounted) setState(() => tab = 3);
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  /// Pobiera wszystko ze strony na nowo (co minutę, po powrocie do aplikacji i po pociągnięciu listy w dół).
  Future<void> reload() async {
    if (loading) return;
    loading = true;
    try {
      final l = await Live.load();
      if (mounted) setState(() => live = l);
    } finally {
      loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = live;
    if (l == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/img/logo-badge.webp', width: 150),
            const SizedBox(height: 20),
            const CircularProgressIndicator(color: kRed),
          ]),
        ),
      );
    }
    final pages = <Widget>[
      StartPage(live: l, onRefresh: reload, goTab: (i) => setState(() => tab = i)),
      MenuPage(live: l, onRefresh: reload),
      HoursPage(live: l, onRefresh: reload),
      KontoPage(live: l),
      DeliveryPage(live: l),
    ];
    return Scaffold(
      appBar: tab == 0
          ? null
          : AppBar(
              title: const Text('Włoska Robota'),
              leading: Padding(padding: const EdgeInsets.all(8), child: Image.asset('assets/img/logo-mark.webp')),
              actions: [IconButton(tooltip: 'Zadzwoń', icon: const Icon(Icons.phone, color: kRed), onPressed: callPizzeria)],
              bottom: const PreferredSize(preferredSize: Size.fromHeight(4), child: SizedBox(height: 4, width: double.infinity, child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [kGreen, kGold, kRed]))))),
            ),
      extendBodyBehindAppBar: false,
      body: SafeArea(top: tab == 0 ? false : true, bottom: false, child: IndexedStack(index: tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: kRed), label: 'Start'),
          NavigationDestination(icon: Icon(Icons.local_pizza_outlined), selectedIcon: Icon(Icons.local_pizza, color: kRed), label: 'Menu'),
          NavigationDestination(icon: Icon(Icons.schedule_outlined), selectedIcon: Icon(Icons.schedule, color: kRed), label: 'Godziny'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: kRed), label: 'Konto'),
          NavigationDestination(icon: Icon(Icons.delivery_dining_outlined), selectedIcon: Icon(Icons.delivery_dining, color: kRed), label: 'Dowóz'),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ komunikat

/// Komunikat z panelu albo trwająca akcja z kalendarza (tak jak na stronie).
Map? effectiveNotice(Map<String, dynamic> cfg) {
  final now = DateTime.now();
  final t = now.millisecondsSinceEpoch;
  final n = cfg['notice'];
  if (n is Map && n['active'] == true && '${n['text'] ?? ''}'.isNotEmpty) {
    final from = n['from'] is int ? n['from'] as int : 0, until = n['until'] is int ? n['until'] as int : 0;
    if ((until == 0 || until > t) && (from == 0 || from <= t)) return n;
  }
  final min = now.hour * 60 + now.minute;
  int? hm(dynamic v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${v ?? ''}');
    return m == null ? null : int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  for (final c in (cfg['campaigns'] is List ? cfg['campaigns'] as List : const [])) {
    if (c is! Map || c['active'] != true || '${c['text'] ?? ''}'.isEmpty) continue;
    final f = c['from'] is int ? c['from'] as int : 0, u = c['until'] is int ? c['until'] as int : 0;
    if ((f != 0 && t < f) || (u != 0 && t > u)) continue;
    final a = hm(c['hFrom']), b = hm(c['hTo']);
    if (a != null && b != null) {
      final ok = a <= b ? (min >= a && min < b) : (min >= a || min < b);
      if (!ok) continue;
    }
    return {'text': c['text'], 'type': c['type']};
  }
  return null;
}

Widget? noticeBar(Map<String, dynamic> cfg) {
  final n = effectiveNotice(cfg);
  if (n == null) return null;
  final type = '${n['type']}';
  final bg = type == 'warn' ? const Color(0xFFFFDAD6) : (type == 'promo' ? const Color(0xFFFFF1C2) : const Color(0xFFD7F5DC));
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 8, top: 4),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
    child: Row(children: [
      Text(type == 'warn' ? '⚠️' : '📣', style: const TextStyle(fontSize: 20)),
      const SizedBox(width: 10),
      Expanded(child: Text('${n['text']}', style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );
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
    final found = q.isEmpty ? null : places.where((p) => normPl(p.name) == normPl(q)).toList();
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
