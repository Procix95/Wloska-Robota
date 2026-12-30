import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:html/parser.dart' as hp;
import 'package:http/http.dart' as http;
import 'core.dart';

const alNames = {
  1: 'Gluten', 2: 'Skorupiaki', 3: 'Jaja', 4: 'Ryby', 5: 'Orzeszki ziemne', 6: 'Soja', 7: 'Laktoza',
  8: 'Orzechy', 9: 'Seler', 10: 'Gorczyca', 11: 'Sezam', 12: 'Dwutlenek siarki', 13: 'Łubin', 14: 'Mięczaki',
};
String alName(int n) => '${alNames[n] ?? '?'} ($n)';

const prodCats = [
  ['klasyczne', 'Klasyczne'], ['miesne', 'Mięsne'], ['vege', 'Wege'], ['swojskie', 'Pizze swojskie'],
  ['sosy', 'Sosy'], ['makarony', 'Makarony'], ['dodatki', 'Dodatki'],
];
const badgeNames = {'hit': '🔥 Hit', 'ostra': '🌶 Ostra', 'wege': '🌱 Wege', 'nowosc': '⭐ Nowość', 'polecamy': '👍 Polecamy'};

// ------------------------------------------------------------------ strona (HTML) – menu, galeria, „o nas"

class SiteItem {
  final String name, key, price, desc, alLine;
  final List<String> cats, sizes;
  SiteItem(this.name, this.key, this.price, this.desc, this.alLine, this.cats, this.sizes);
}

class SiteHtml {
  List<SiteItem> items = [];
  List<(String, String)> gallery = []; // (ścieżka, opis)
  String aboutTitle = '';
  List<String> aboutParas = [];
  List<(String, String, String)> features = []; // (ikona, tytuł, opis)
  String aboutImg = '';

  static String _t(dynamic e) => (e?.text ?? '').toString().replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  static SiteHtml? parse(String body) {
    try {
      final d = hp.parse(body);
      final out = SiteHtml();
      for (final el in d.querySelectorAll('#menuGrid .menu-item')) {
        final title = _t(el.querySelector('.menu-item-title')).replaceFirst(RegExp(r'^\d+\.\s*'), '');
        if (title.isEmpty) continue;
        var al = _t(el.querySelector('.menu-item-al'));
        al = al.replaceFirst(RegExp(r'^Alergeny:\s*'), '');
        out.items.add(SiteItem(
          title,
          title.toLowerCase(),
          _t(el.querySelector('.menu-item-price')),
          _t(el.querySelector('.menu-item-desc')),
          al,
          (el.attributes['data-category'] ?? '').split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList(),
          el.querySelectorAll('.size-badge').map(_t).where((e) => e.isNotEmpty).toList(),
        ));
      }
      for (final im in d.querySelectorAll('#galleryGrid img')) {
        final src = im.attributes['src'] ?? '';
        if (src.isNotEmpty) out.gallery.add((src, im.attributes['alt'] ?? ''));
      }
      out.aboutTitle = _t(d.querySelector('.about-text h3'));
      out.aboutParas = d.querySelectorAll('.about-text > p').map(_t).where((e) => e.isNotEmpty).toList();
      const icons = {'fa-fire': '🔥', 'fa-clock': '⏳', 'fa-leaf': '🌿', 'fa-heart': '❤️'};
      for (final f in d.querySelectorAll('.about-features .feature-card')) {
        final cls = f.querySelector('i')?.attributes['class'] ?? '';
        final ic = icons.entries.firstWhere((e) => cls.contains(e.key), orElse: () => const MapEntry('', '⭐')).value;
        out.features.add((ic, _t(f.querySelector('h4')), _t(f.querySelector('p'))));
      }
      out.aboutImg = d.querySelector('#aboutImg')?.attributes['src'] ?? '';
      return out.items.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }
}

/// Dane pobierane na żywo ze strony (z zapasem w aplikacji, gdy brak internetu).
class Live {
  Map<String, dynamic> cfg = {};
  Map<String, dynamic> info = {};
  SiteHtml? site;
  Map<String, dynamic> menuAsset = {};
  Map<String, dynamic> alAsset = {};
  bool online = false;
  Shop get shop => Shop.from(cfg, info);

  static Future<Map<String, dynamic>> _asset(String f) async =>
      jsonDecode(await rootBundle.loadString('assets/$f')) as Map<String, dynamic>;

  static Future<String?> _page() async {
    try {
      final r = await http
          .get(Uri.parse('$kSite/?app=${DateTime.now().millisecondsSinceEpoch}'), headers: {'Cache-Control': 'no-cache'})
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return utf8.decode(r.bodyBytes);
    } catch (_) {}
    return null;
  }

  static Future<Live> load() async {
    final l = Live();
    final pf = PhotoStore.loadIndex();
    final pg = _page();
    final r = await Future.wait([fetchConfig(), fetchJson('info.json')]);
    l.cfg = r[0];
    l.online = r[0].isNotEmpty;
    l.info = r[1].isNotEmpty ? r[1] : await _asset('info.json');
    final body = await pg;
    l.site = body == null ? null : SiteHtml.parse(body);
    if (l.site == null) {
      l.menuAsset = await _asset('menu.json');
      l.alAsset = await _asset('alergeny.json');
    }
    await pf;
    return l;
  }
}

// ------------------------------------------------------------------ menu (tak jak na stronie)

List<int> _ints(dynamic v) => v is List ? v.whereType<num>().map((e) => e.toInt()).toList() : <int>[];

class Dish {
  final String name, key, priceText, desc, alLine;
  final List<String> cats, sizes, badges;
  final double price;
  final bool available, alUnknown, isDay;
  final List<int> has, may;
  Dish(this.name, this.key, this.cats, this.priceText, this.price, this.desc, this.alLine, this.has, this.may,
      this.alUnknown, this.sizes, this.badges, this.available, this.isDay);
  String get cat => cats.isEmpty ? '' : cats.first;
  String get slug => photoSlug(key);
}

List<String> _badgeIds(dynamic v) => v is List ? v.map((e) => '$e').where(badgeNames.containsKey).toList() : <String>[];

({List<int> has, List<int> may}) _parseAl(String line) {
  final i = line.indexOf('może zawierać');
  final left = i < 0 ? line : line.substring(0, i);
  final right = i < 0 ? '' : line.substring(i);
  List<int> nums(String t) => RegExp(r'\((\d+)\)').allMatches(t).map((m) => int.parse(m.group(1)!)).toList();
  return (has: nums(left), may: nums(right));
}

String _grp(List<String> cats) {
  final c = cats.isEmpty ? '' : cats.first;
  return RegExp(r'klasyczne|miesne|vege').hasMatch(cats.join(' ')) ? 'pizza' : c;
}

({List<List<String>> cats, List<Dish> main, List<Dish> swojskie}) buildMenu(Live l) {
  final cfg = l.cfg;
  Map m(dynamic v) => v is Map ? v : const {};
  final prices = m(cfg['prices']), hidden = m(cfg['hidden']), unav = m(cfg['unavailable']), badges = m(cfg['badges']);
  final dayCfg = m(cfg['dish']);
  final dayKey = dayCfg['active'] == true ? '${dayCfg['key']}' : '';
  final mainList = <Dish>[];
  final sw = <Dish>[];

  if (l.site != null) {
    for (final it in l.site!.items) {
      if (hidden[it.key] == true) continue;
      final pt = '${prices[it.key] ?? it.price}';
      final a = _parseAl(it.alLine);
      final unk = it.alLine.contains('zapytaj obsługę') && a.has.isEmpty && a.may.isEmpty;
      mainList.add(Dish(it.name, it.key, it.cats, pt, priceNum(pt), it.desc, it.alLine, a.has, a.may, unk, it.sizes,
          _badgeIds(badges[it.key]), unav[it.key] != true, it.key == dayKey));
    }
  } else {
    final alMap = <String, Map>{};
    for (final a in (l.alAsset['items'] as List? ?? const [])) {
      final mm = a as Map;
      alMap[cleanName('${mm['name']}').toLowerCase()] = mm;
    }
    for (final it in (l.menuAsset['items'] as List? ?? const [])) {
      final mm = it as Map;
      final key = '${mm['key']}';
      if (hidden[key] == true) continue;
      final pt = '${prices[key] ?? mm['priceText']}';
      final a = alMap[cleanName('${mm['name']}').toLowerCase()];
      final has = a != null ? _ints(a['has']) : <int>[], may = a != null ? _ints(a['may']) : <int>[];
      final ok = a != null && a['ok'] == true;
      final line = !ok ? 'zapytaj obsługę' : '${has.isEmpty ? 'brak' : has.map(alName).join(', ')}${may.isEmpty ? '' : ' · może zawierać: ${may.map(alName).join(', ')}'}';
      mainList.add(Dish(cleanName('${mm['name']}'), key, [...(mm['categories'] as List? ?? ['${mm['category']}']).map((e) => '$e')], pt,
          priceNum(pt), a != null ? '${a['comp'] ?? ''}' : '', line, has, may, !ok, const ['30cm', '24h'], _badgeIds(badges[key]),
          unav[key] != true, key == dayKey));
    }
  }

  // produkty dodane w panelu: dokładnie jak na stronie (do 40, wstawiane za ostatnią pozycją tej samej grupy)
  final prods = cfg['products'] is List ? cfg['products'] as List : const [];
  var n = 0;
  for (final p in prods) {
    if (p is! Map || '${p['name'] ?? ''}'.trim().isEmpty || p['price'] is! String || '${p['price']}'.trim().isEmpty) continue;
    if (++n > 40) break;
    var cat = '${p['cat']}';
    if (!prodCats.any((c) => c[0] == cat)) cat = 'dodatki';
    final ok = p['alok'] == true;
    final has = ok ? _ints(p['al']) : <int>[];
    final may = ok ? _ints(p['alm']).where((x) => !has.contains(x)).toList() : <int>[];
    final line = !ok ? 'zapytaj obsługę' : '${has.isEmpty ? 'brak' : has.map(alName).join(', ')}${may.isEmpty ? '' : ' · może zawierać: ${may.map(alName).join(', ')}'}';
    final tags = (p['tags'] is List ? p['tags'] as List : const []).map((e) => '$e').where((e) => e.trim().isNotEmpty).take(3).toList();
    final d = Dish(cleanName('${p['name']}'), '${p['name']}'.toLowerCase(), [cat], '${p['price']}', priceNum(p['price']),
        '${p['desc'] ?? ''}', line, has, may, !ok, tags, _badgeIds(p['badges']), p['unavail'] != true, '${p['name']}'.toLowerCase() == dayKey);
    if (cat == 'swojskie') {
      sw.add(d);
      continue;
    }
    final g = _grp(d.cats);
    final idx = mainList.lastIndexWhere((x) => _grp(x.cats) == g);
    if (idx >= 0) {
      mainList.insert(idx + 1, d);
    } else {
      mainList.add(d);
    }
  }
  final cats = <List<String>>[
    for (final c in prodCats) if (c[0] != 'swojskie') [c[0], c[1]],
  ];
  if (sw.isNotEmpty) cats.insert(3, ['swojskie', 'Pizze swojskie']);
  return (cats: cats, main: mainList, swojskie: sw);
}

// ------------------------------------------------------------------ dowóz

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

String normPl(String s) => s
    .toLowerCase()
    .replaceAll('ą', 'a').replaceAll('ć', 'c').replaceAll('ę', 'e').replaceAll('ł', 'l')
    .replaceAll('ń', 'n').replaceAll('ó', 'o').replaceAll('ś', 's').replaceAll('ź', 'z').replaceAll('ż', 'z')
    .trim();

// ------------------------------------------------------------------ zdjęcia pizz z panelu

/// Ta sama nazwa zdjęcia co na stronie: site/ph_<slug>.
String photoSlug(String key) {
  final s = normPl(key).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return s.length > 60 ? s.substring(0, 60) : s;
}

class PhotoStore {
  static Map<String, int> index = {};
  static final Map<String, Uint8List?> _mem = {};
  static final Map<String, Future<Uint8List?>> _busy = {};

  static Future<void> loadIndex() async {
    try {
      final r = await http
          .get(Uri.parse('https://firestore.googleapis.com/v1/projects/$kProject/databases/(default)/documents/site/photos'))
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) return;
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final v = fsDecode({'mapValue': {'fields': d['fields'] ?? {}}});
      final m = (v is Map ? v['v'] : null);
      if (m is Map) {
        index = {};
        m.forEach((k, t) {
          if (t is int && t > 0) index['$k'] = t;
        });
      }
    } catch (_) {}
  }

  static bool has(String slug) => index.containsKey(slug);

  static Future<Uint8List?> get(String slug) {
    final ck = '$slug@${index[slug] ?? 0}';
    if (_mem.containsKey(ck)) return Future.value(_mem[ck]);
    return _busy.putIfAbsent(ck, () async {
      Uint8List? out;
      try {
        final r = await http
            .get(Uri.parse('https://firestore.googleapis.com/v1/projects/$kProject/databases/(default)/documents/site/ph_$slug'))
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 200) {
          final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          final f = d['fields'] as Map?;
          final str = f?['d']?['stringValue'] as String?;
          if (str != null && str.startsWith('data:image/jpeg;base64,')) {
            out = base64Decode(str.substring('data:image/jpeg;base64,'.length));
          }
        }
      } catch (_) {}
      _mem[ck] = out;
      _busy.remove(ck);
      return out;
    });
  }
}
