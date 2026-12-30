import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core.dart';
import 'dane.dart';
import 'main.dart';
import 'tema.dart';

class StartPage extends StatelessWidget {
  final Live live;
  final Future<void> Function() onRefresh;
  final void Function(int tab) goTab;
  const StartPage({super.key, required this.live, required this.onRefresh, required this.goTab});

  @override
  Widget build(BuildContext context) {
    final shop = live.shop;
    final st = shop.status(DateTime.now());
    final nb = noticeBar(live.cfg);
    final closures = shop.upcomingClosures(DateTime.now());
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(padding: EdgeInsets.zero, children: [
        // --- hero
        SizedBox(
          height: 430,
          child: Stack(fit: StackFit.expand, children: [
            Image.asset('assets/img/hero-poster.jpg', fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Color(0x33000000), Color(0xE6000000)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: st.$1 ? kGreen : kRed, borderRadius: BorderRadius.circular(20)),
                  child: Text(st.$1 ? '● Otwarte teraz' : '● Zamknięte', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 4),
                Text(st.$3, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 10),
                Text('Włoska Robota',
                    style: GoogleFonts.playfairDisplay(fontSize: 44, height: 1.05, fontWeight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 6),
                const Text('Pizza 30 cm z pieca, ciasto fermentowane 24 h, dowóz do okolicznych miejscowości.',
                    style: TextStyle(color: Colors.white, fontSize: 15)),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(onPressed: callPizzeria, icon: const Icon(Icons.phone), label: const Text('Zadzwoń i zamów')),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white, width: 1.5)),
                    onPressed: () => goTab(1),
                    child: const Text('Menu'),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (nb != null) Padding(padding: const EdgeInsets.only(top: 8), child: nb),
            if (closures.isNotEmpty)
              Card(
                color: const Color(0xFFFFF1C2),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('🚫 Zamknięte dni', style: TextStyle(fontWeight: FontWeight.w800)),
                    for (final c in closures) Text('• $c'),
                  ]),
                ),
              ),
            const SectionTitle('Dlaczego Włoska Robota?', sub: 'To nie jest zwykła pizzeria. To pasja, tradycja i szacunek do rzemiosła.'),
            Card(
              clipBehavior: Clip.antiAlias,
              elevation: 2,
              shadowColor: Colors.black26,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Image.asset('assets/img/DSC01433.webp', height: 240, width: double.infinity, fit: BoxFit.cover, alignment: Alignment.topCenter),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Pizza z duszą', style: GoogleFonts.playfairDisplay(fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    const Text('Ciasto wyrabiamy ręcznie i fermentujemy minimum 24 godziny. Dzięki temu jest lekkie, chrupiące i pełne smaku.'),
                    const SizedBox(height: 8),
                    const Text('Używamy składników najwyższej jakości: włoska mąka, pomidory San Marzano, mozzarella fior di latte, świeże zioła.'),
                    const SizedBox(height: 12),
                    Row(children: const [
                      Expanded(child: _Feature('🔥', 'Piec włoski', 'Wypiek w 400°C')),
                      Expanded(child: _Feature('🍅', 'Pomidory', 'San Marzano')),
                      Expanded(child: _Feature('⏳', 'Ciasto', 'fermentuje 24 h')),
                    ]),
                  ]),
                ),
              ]),
            ),
            const SectionTitle('Z naszej kuchni'),
            SizedBox(
              height: 230,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: galeria.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(children: [
                    Image.asset(galeria[i].$1, width: 170, height: 230, fit: BoxFit.cover),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC000000)])),
                        child: Text(galeria[i].$2, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            const SectionTitle('Dowozimy do Ciebie?'),
            Card(
              color: kGreen,
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: const Text('🚚', style: TextStyle(fontSize: 34)),
                title: const Text('Sprawdź swoją miejscowość', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                subtitle: Text('Dowozimy do ${deliveryPlaces(live).length} okolicznych miejscowości.', style: const TextStyle(color: Colors.white70)),
                trailing: const Icon(Icons.chevron_right, color: Colors.white),
                onTap: () => goTab(4),
              ),
            ),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: const Text('⭐', style: TextStyle(fontSize: 34)),
                title: const Text('Karta lojalnościowa', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Zbieraj pieczątki i odbieraj nagrody. Załóż konto w aplikacji.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => goTab(3),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Feature extends StatelessWidget {
  final String icon, title, sub;
  const _Feature(this.icon, this.title, this.sub);
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(icon, style: const TextStyle(fontSize: 28)),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ]);
}
