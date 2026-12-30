import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart' show rootBundle;
import 'core.dart';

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
    final pf = PhotoStore.loadIndex();
    final r = await Future.wait([
      fetchConfig(),
      fetchJson('info.json'),
      fetchJson('menu.json'),
      fetchJson('alergeny.json'),
    ]);
    await pf;
    l.cfg = r[0];
    l.online = r[0].isNotEmpty;
    l.info = r[1].isNotEmpty ? r[1] : await _asset('info.json');
    l.menu = r[2].isNotEmpty ? r[2] : await _asset('menu.json');
    l.al = r[3].isNotEmpty ? r[3] : await _asset('alergeny.json');
    return l;
  }
}


const alNames = {
  1: 'Gluten', 2: 'Skorupiaki', 3: 'Jaja', 4: 'Ryby', 5: 'Orzeszki ziemne', 6: 'Soja', 7: 'Laktoza',
  8: 'Orzechy', 9: 'Seler', 10: 'Gorczyca', 11: 'Sezam', 12: 'Dwutlenek siarki', 13: 'Łubin', 14: 'Mięczaki',
};

class Dish {
  final String name, key, cat, desc, priceText;
  final double price;
  final bool available, alOk;
  final List<int> has, may;
  String get slug => photoSlug(key);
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
    if (_mem.containsKey(slug)) return Future.value(_mem[slug]);
    return _busy.putIfAbsent(slug, () async {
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
      _mem[slug] = out;
      _busy.remove(slug);
      return out;
    });
  }
}
