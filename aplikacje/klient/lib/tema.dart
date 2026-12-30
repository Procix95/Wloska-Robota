import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'core.dart';
import 'dane.dart';

const kGreen = Color(0xFF009246);
const kGold = Color(0xFFD4AF37);
const kBg = Color(0xFFF8F8F8);
const kInk = Color(0xFF1A1A1A);

const galeria = [
  ('assets/img/DSC01358.webp', 'Pizza w piecu'),
  ('assets/img/DSC01437.webp', 'Pizza Quattro Formaggi'),
  ('assets/img/DSC01412.webp', 'Próba pizzy'),
  ('assets/img/DSC01389.webp', 'Pizzaiolo Włoska Robota'),
  ('assets/img/DSC01373.webp', 'Pizzaiolo przy pracy'),
  ('assets/img/DSC01283.webp', 'Świeże pomidory'),
  ('assets/img/DSC01314.webp', 'Pomidory na desce'),
];

ThemeData klientTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    colorScheme: ColorScheme.fromSeed(seedColor: kRed, brightness: Brightness.light).copyWith(
      primary: kRed,
      secondary: kGreen,
      tertiary: kGold,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: kBg,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: serif(fontSize: 22, fontWeight: FontWeight.w800, color: kInk),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xFFFFE0DE),
      labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kRed,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Poppins'),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kRed,
        side: const BorderSide(color: kRed, width: 1.5),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Poppins'),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder(), side: BorderSide.none),
  );
}

/// Tytuł sekcji jak na stronie: szeryfowy, z trójkolorowym paskiem.
class SectionTitle extends StatelessWidget {
  final String text;
  final String? sub;
  const SectionTitle(this.text, {super.key, this.sub});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: serif(fontSize: 26, fontWeight: FontWeight.w800, color: kInk)),
          const SizedBox(height: 6),
          const TriBar(),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(sub!, style: const TextStyle(color: Colors.black54))),
        ]),
      );
}

class TriBar extends StatelessWidget {
  const TriBar({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 84,
          height: 5,
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [kGreen, kGold, kRed])),
        ),
      );
}

/// Zdjęcie pizzy z panelu strony (pobierane, gdy jest widoczne). Bez zdjęcia: ładny zamiennik.
class DishPhoto extends StatelessWidget {
  final String slug;
  final double height;
  const DishPhoto({super.key, required this.slug, this.height = 150});

  Widget _placeholder() => Container(
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFFFFE9C7), Color(0xFFFFD2CC)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: const Center(child: Text('🍕', style: TextStyle(fontSize: 54))),
      );

  @override
  Widget build(BuildContext context) {
    if (!PhotoStore.has(slug)) return _placeholder();
    return FutureBuilder<Uint8List?>(
      future: PhotoStore.get(slug),
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return Container(height: height, color: const Color(0xFFF1E7E2), child: const Center(child: CircularProgressIndicator(strokeWidth: 2)));
        }
        final b = s.data;
        if (b == null) return _placeholder();
        return Image.memory(b, height: height, width: double.infinity, fit: BoxFit.cover, gaplessPlayback: true);
      },
    );
  }
}

/// Szeryfowy nagłówek jak na stronie (Playfair Display).
TextStyle serif({double? fontSize, double? height, FontWeight? fontWeight, Color? color}) => TextStyle(
      fontFamily: 'PlayfairDisplay',
      fontSize: fontSize,
      height: height,
      color: color,
      fontWeight: fontWeight,
      fontVariations: [FontVariation('wght', (fontWeight?.value ?? 700).toDouble())],
    );

/// Zdjęcie ze strony (ścieżka względna, np. images/DSC01433.webp) pobierane na żywo; w razie braku sieci – kopia z aplikacji.
class SiteImage extends StatelessWidget {
  final String path;
  final double? width, height;
  final BoxFit fit;
  final Alignment alignment;
  const SiteImage(this.path, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.alignment = Alignment.center});

  @override
  Widget build(BuildContext context) {
    final clean = path.startsWith('/') ? path.substring(1) : path;
    final base = clean.split('/').last;
    final box = Container(width: width, height: height, color: const Color(0xFFF1E7E2));
    return Image.network(
      '$kSite/$clean',
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      loadingBuilder: (c, child, p) => p == null ? child : box,
      errorBuilder: (c, e, s) => Image.asset('assets/img/$base', width: width, height: height, fit: fit, alignment: alignment, errorBuilder: (c, e, s) => box),
    );
  }
}

/// Zdjęcie z panelu strony (np. strona-o-nas, strona-tlo); gdy go nie ma – zdjęcie domyślne ze strony.
class PanelOrSite extends StatelessWidget {
  final String slug, fallbackPath;
  final double? width, height;
  final Alignment alignment;
  const PanelOrSite(this.slug, this.fallbackPath, {super.key, this.width, this.height, this.alignment = Alignment.center});

  @override
  Widget build(BuildContext context) {
    final fb = SiteImage(fallbackPath, width: width, height: height, alignment: alignment);
    if (!PhotoStore.has(slug)) return fb;
    return FutureBuilder<Uint8List?>(
      future: PhotoStore.get(slug),
      builder: (context, s) {
        final b = s.data;
        if (b == null) return s.connectionState == ConnectionState.done ? fb : Container(width: width, height: height, color: const Color(0xFFF1E7E2));
        return Image.memory(b, width: width, height: height, fit: BoxFit.cover, alignment: alignment, gaplessPlayback: true);
      },
    );
  }
}
