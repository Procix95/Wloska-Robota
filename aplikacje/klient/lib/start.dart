import 'package:flutter/material.dart';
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
    final site = live.site;
    final about = (
      title: site != null && site.aboutTitle.isNotEmpty ? site.aboutTitle : 'Pizza z duszą',
      paras: site != null && site.aboutParas.isNotEmpty
          ? site.aboutParas
          : <String>[
              'Ciasto wyrabiamy ręcznie i fermentujemy minimum 24 godziny. Dzięki temu jest lekkie, chrupiące i pełne smaku.',
            ],
      features: site != null && site.features.isNotEmpty ? site.features : <(String, String, String)>[],
    );
    final gal = site != null && site.gallery.isNotEmpty ? site.gallery : [for (final g in galeria) (g.$1.replaceFirst('assets/img/', 'images/'), g.$2)];
    final reviews = (live.cfg['reviews'] is List ? live.cfg['reviews'] as List : const [])
        .whereType<Map>()
        .where((r) => '${r['name'] ?? ''}'.trim().isNotEmpty && '${r['text'] ?? ''}'.trim().isNotEmpty && r['stars'] is int && (r['stars'] as int) >= 1 && (r['stars'] as int) <= 5)
        .take(12)
        .toList();
    final links = live.info['links'] is Map ? live.info['links'] as Map : const {};
    final gm = '${live.cfg['googleMapsUrl'] ?? ''}'.trim();
    final mapsUrl = gm.startsWith('https://') ? gm : '${links['map'] ?? kSite}';
    final gr = '${live.cfg['googleReviewUrl'] ?? ''}'.trim();
    final reviewUrl = gr.startsWith('https://') ? gr : '${links['googleReviews'] ?? ''}';
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(padding: EdgeInsets.zero, children: [
        // --- hero
        SizedBox(
          height: 430,
          child: Stack(fit: StackFit.expand, children: [
            const PanelOrSite('strona-tlo', 'images/hero-poster.jpg'),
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
                    style: serif(fontSize: 44, height: 1.05, fontWeight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 6),
                Text('${live.info['description'] ?? 'Pizza 30 cm z pieca, ciasto fermentowane 24 h, dowóz do okolicznych miejscowości.'}',
                    style: const TextStyle(color: Colors.white, fontSize: 15)),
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
                SizedBox(
                  height: 260,
                  width: double.infinity,
                  child: PanelOrSite('strona-o-nas', (live.site?.aboutImg ?? '').isEmpty ? 'images/DSC01433.webp' : live.site!.aboutImg,
                      alignment: Alignment.topCenter),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(about.title, style: serif(fontSize: 22, fontWeight: FontWeight.w800)),
                    for (final p in about.paras) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p)),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.spaceAround,
                      runSpacing: 10,
                      children: [for (final f in about.features) SizedBox(width: 140, child: _Feature(f.$1, f.$2, f.$3))],
                    ),
                  ]),
                ),
              ]),
            ),
            const SectionTitle('Z naszej kuchni'),
            SizedBox(
              height: 230,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: gal.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(children: [
                    SiteImage(gal[i].$1, width: 170, height: 230),
                    if (gal[i].$2.isNotEmpty)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC000000)])),
                          child: Text(gal[i].$2, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
            if (reviews.isNotEmpty) ...[
              const SectionTitle('Co mówią klienci', sub: 'Opinie z Google.'),
              for (final r in reviews)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${'★' * (r['stars'] as int)}${'☆' * (5 - (r['stars'] as int))}', style: const TextStyle(color: kGold, fontSize: 18)),
                      const SizedBox(height: 4),
                      Text('${r['text']}'),
                      const SizedBox(height: 6),
                      Text('${r['name']}${'${r['when'] ?? ''}'.isEmpty ? '' : ' · ${r['when']}'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    ]),
                  ),
                ),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => openUrl(mapsUrl), child: const Text('Wszystkie opinie'))),
                if (reviewUrl.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: () => openUrl(reviewUrl), child: const Text('Dodaj opinię'))),
                ],
              ]),
            ],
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
