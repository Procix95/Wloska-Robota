import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core.dart';
import 'dane.dart';
import 'koszyk.dart';
import 'main.dart';
import 'tema.dart';

class MenuPage extends StatefulWidget {
  final Live live;
  final Future<void> Function() onRefresh;
  final String? startCat;
  const MenuPage({super.key, required this.live, required this.onRefresh, this.startCat});
  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  String? cat;
  final Set<int> avoid = {};

  @override
  void initState() {
    super.initState();
    cat = widget.startCat;
  }

  @override
  Widget build(BuildContext context) {
    final m = buildMenu(widget.live);
    final shown = m.dishes.where((d) => cat == null || d.cat == cat).toList();
    final nb = noticeBar(widget.live.cfg);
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
          itemCount: shown.length + 2,
          itemBuilder: (context, i) {
            if (i == 0) return _header(m, nb);
            if (i == shown.length + 1) {
              return const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Alergeny: czerwone = zawiera, żółte = może zawierać. W razie wątpliwości zapytaj obsługę: $kPhoneShow.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              );
            }
            return _dishCard(shown[i - 1]);
          },
        ),
      ),
    );
  }

  Widget _header(({List<List<String>> cats, List<Dish> dishes}) m, Widget? nb) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (nb != null) nb,
      const SectionTitle('Nasze menu', sub: 'Pizza 30 cm z pieca, ciasto fermentowane 24 h.'),
      SizedBox(
        height: 46,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _chip('Wszystko', cat == null, () => setState(() => cat = null)),
          for (final c in m.cats) _chip(c[1], cat == c[0], () => setState(() => cat = c[0])),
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

  Widget _dishCard(Dish d) {
    final clash = d.has.where(avoid.contains).toList();
    final maybe = d.may.where(avoid.contains).toList();
    final warn = clash.isNotEmpty ? const Color(0xFFFFDAD6) : (maybe.isNotEmpty ? const Color(0xFFFFF1C2) : null);
    return Card(
      clipBehavior: Clip.antiAlias,
      color: warn ?? Colors.white,
      elevation: 2,
      shadowColor: Colors.black26,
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
            Text(d.name, style: GoogleFonts.playfairDisplay(fontSize: 20, fontWeight: FontWeight.w800)),
            if (d.desc.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(d.desc, style: const TextStyle(color: Colors.black87))),
            const SizedBox(height: 8),
            Wrap(spacing: 4, runSpacing: 0, children: [
              if (!d.alOk)
                const Chip(label: Text('alergeny do potwierdzenia', style: TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact)
              else if (d.has.isEmpty && d.may.isEmpty)
                const Chip(label: Text('brak alergenów', style: TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact)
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
                  ? FilledButton.icon(
                      onPressed: () {
                        addToCart(d);
                        toast(context, 'Dodano: ${d.name}');
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Do koszyka'),
                    )
                  : const Text('Niedostępne dziś', style: TextStyle(color: kRed, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ]),
    );
  }
}
