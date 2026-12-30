import 'package:flutter/material.dart';
import 'core.dart';
import 'dane.dart';
import 'koszyk.dart';
import 'main.dart';
import 'tema.dart';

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
    final main = m.main.where((d) => cat == null || (cat != 'swojskie' && d.cats.contains(cat))).toList();
    final sw = (cat == null || cat == 'swojskie') ? m.swojskie : <Dish>[];
    final day = [...m.main, ...m.swojskie].where((d) => d.isDay && d.available).toList();
    final nb = noticeBar(widget.live.cfg);
    final items = <Object>[
      if (nb != null) nb,
      _Head(m.cats),
      if (day.isNotEmpty) _Day(day.first),
      ...main,
      if (sw.isNotEmpty) 'sw',
      ...sw,
      'note',
    ];
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: ValueListenableBuilder<List<CartLine>>(
        valueListenable: cart,
        builder: (_, lines, __) {
          if (lines.isEmpty) return const SizedBox.shrink();
          final n = lines.fold<int>(0, (a, b) => a + b.qty);
          return FloatingActionButton.extended(
            backgroundColor: kRed,
            foregroundColor: Colors.white,
            onPressed: () => openCart(context, widget.live),
            icon: const Icon(Icons.shopping_basket),
            label: Text('Koszyk ($n) · ${zl(cartTotal())}'),
          );
        },
      ),
      body: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final it = items[i];
            if (it is Widget) return it;
            if (it is _Head) return _header(it.cats);
            if (it is _Day) return _dayCard(it.d);
            if (it == 'sw') {
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pizze swojskie', style: serif(fontSize: 24, fontWeight: FontWeight.w800)),
                  const Text('Nasze pizze po swojsku, z lokalnym smakiem.', style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 4),
                ]),
              );
            }
            if (it == 'note') {
              return const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Masz alergię? Pełna karta alergenów jest na stronie wloskarobota.eu/alergeny.html. W razie wątpliwości zadzwoń: $kPhoneShow.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              );
            }
            return _dishCard(it as Dish);
          },
        ),
      ),
    );
  }

  Widget _header(List<List<String>> cats) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Nasze menu', sub: 'Pizza 30 cm z pieca, ciasto fermentowane 24 h.'),
      SizedBox(
        height: 46,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _chip('Wszystko', cat == null, () => setState(() => cat = null)),
          for (final c in cats) _chip(c[1], cat == c[0], () => setState(() => cat = c[0])),
        ]),
      ),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(avoid.isEmpty ? '🌾 Unikam alergenów…' : 'Unikam: ${avoid.map((e) => alNames[e]).join(', ')}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          children: [
            Wrap(spacing: 6, children: [
              for (final e in alNames.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: avoid.contains(e.key),
                  selectedColor: const Color(0xFFFFB4AB),
                  onSelected: (v) => setState(() => v ? avoid.add(e.key) : avoid.remove(e.key)),
                ),
            ]),
          ],
        ),
      ),
    ]);
  }

  Widget _chip(String t, bool sel, VoidCallback f) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: sel ? Colors.white : kInk)),
          selected: sel,
          selectedColor: kRed,
          backgroundColor: Colors.white,
          showCheckmark: false,
          onSelected: (_) => f(),
        ),
      );

  Widget _dayCard(Dish d) {
    final text = '${widget.live.cfg['dish'] is Map ? (widget.live.cfg['dish'] as Map)['text'] ?? '' : ''}'.trim();
    return Card(
      color: const Color(0xFFFFF4D6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('⭐ Pizza dnia', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF8A6A00))),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text(d.name, style: serif(fontSize: 22, fontWeight: FontWeight.w800))),
            Text(d.priceText, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: kRed)),
          ]),
          Text(text.isEmpty ? d.desc : text),
        ]),
      ),
    );
  }

  Widget _dishCard(Dish d) {
    final clash = d.has.where(avoid.contains).toList();
    final maybe = d.may.where(avoid.contains).toList();
    final warn = clash.isNotEmpty ? const Color(0xFFFFDAD6) : (maybe.isNotEmpty ? const Color(0xFFFFF1C2) : null);
    return Card(
      clipBehavior: Clip.antiAlias,
      color: warn ?? Colors.white,
      elevation: 2,
      shadowColor: Colors.black26,
      child: Opacity(
        opacity: d.available ? 1 : 0.7,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            DishPhoto(slug: d.slug),
            Positioned(
              right: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(20)),
                child: Text(d.priceText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (d.badges.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Wrap(spacing: 6, children: [
                    for (final b in d.badges)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFFFF1C2), borderRadius: BorderRadius.circular(12)),
                        child: Text(badgeNames[b] ?? b, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ]),
                ),
              Text(d.name, style: serif(fontSize: 20, fontWeight: FontWeight.w800)),
              if (d.desc.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(d.desc, style: const TextStyle(color: Colors.black87))),
              const SizedBox(height: 6),
              Text.rich(TextSpan(children: [
                const TextSpan(text: 'Alergeny: ', style: TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: d.alLine.isEmpty ? 'zapytaj obsługę' : d.alLine),
              ]), style: const TextStyle(fontSize: 12.5, color: Colors.black87)),
              if (d.sizes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, children: [
                    for (final s in d.sizes)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFEFE6E2), borderRadius: BorderRadius.circular(10)),
                        child: Text(s, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                  ]),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: d.available
                    ? FilledButton.icon(
                        onPressed: () {
                          addToCart(d);
                          toast(context, 'Dodano: ${d.name}');
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Do koszyka'),
                      )
                    : const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('Niedostępne dziś', style: TextStyle(color: kRed, fontWeight: FontWeight.w800)),
                      ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Head {
  final List<List<String>> cats;
  _Head(this.cats);
}

class _Day {
  final Dish d;
  _Day(this.d);
}
