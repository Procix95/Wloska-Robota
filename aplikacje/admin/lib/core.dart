// Wspólny kod aplikacji Włoska Robota (ta sama kopia jest w aplikacji klienta i administracji).
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const kSite = 'https://wloskarobota.eu';
const kProject = 'wloskarobota-4c044';
const kPhone = '+48668862396';
const kPhoneShow = '668 862 396';
const kLoyalGoal = 10;
const kStampCooldownH = 2;
const kRed = Color(0xFFB3261E);
const kDark = Color(0xFF1B1411);

/// Rozpakowanie odpowiedzi Firestore REST do zwykłych map (to samo co fsDecode na stronie).
dynamic fsDecode(Map<String, dynamic>? v) {
  if (v == null) return null;
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) return int.tryParse('${v['integerValue']}') ?? 0;
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'] == true;
  if (v.containsKey('timestampValue')) {
    return DateTime.tryParse('${v['timestampValue']}')?.millisecondsSinceEpoch;
  }
  if (v.containsKey('nullValue')) return null;
  if (v.containsKey('arrayValue')) {
    final vals = (v['arrayValue']['values'] as List?) ?? const [];
    return vals.map((e) => fsDecode(Map<String, dynamic>.from(e as Map))).toList();
  }
  if (v.containsKey('mapValue')) {
    final f = (v['mapValue']['fields'] as Map?) ?? const {};
    return f.map((k, e) => MapEntry('$k', fsDecode(Map<String, dynamic>.from(e as Map))));
  }
  return null;
}

/// Publiczne ustawienia strony (site/config) – bez logowania.
Future<Map<String, dynamic>> fetchConfig() async {
  try {
    final r = await http
        .get(Uri.parse(
            'https://firestore.googleapis.com/v1/projects/$kProject/databases/(default)/documents/site/config'))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) return {};
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final out = fsDecode({'mapValue': {'fields': d['fields'] ?? {}}});
    return out is Map ? Map<String, dynamic>.from(out) : {};
  } catch (_) {
    return {};
  }
}

Future<Map<String, dynamic>> fetchJson(String path) async {
  try {
    final r = await http.get(Uri.parse('$kSite/api/$path')).timeout(const Duration(seconds: 12));
    if (r.statusCode == 200) return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  } catch (_) {}
  return {};
}

Future<void> openUrl(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

void callPizzeria() => openUrl('tel:$kPhone');

String pad2(int n) => n.toString().padLeft(2, '0');
String isoDate(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';
String hhmm(int m) => '${pad2(m ~/ 60)}:${pad2(m % 60)}';
String shortDate(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}.${p[1]}' : iso;
}

String fmtDateTime(dynamic ms) {
  if (ms is! int) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${pad2(d.day)}.${pad2(d.month)}.${d.year} ${pad2(d.hour)}:${pad2(d.minute)}';
}

double priceNum(dynamic t) {
  final m = RegExp(r'\d+(?:[.,]\d+)?').firstMatch('${t ?? ''}');
  return m == null ? 0 : double.tryParse(m.group(0)!.replaceAll(',', '.')) ?? 0;
}

String zl(num v) {
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll('.', ',');
  return '$s zł';
}

String cleanName(String n) => n.replaceFirst(RegExp(r'^\s*\d+\.\s*'), '').trim();

// ---------------------------------------------------------------- godziny otwarcia

const dayNames = ['niedziela', 'poniedziałek', 'wtorek', 'środa', 'czwartek', 'piątek', 'sobota'];
const allHol = ['ny', 'tk', 'wn', 'pw', 'm1', 'm3', 'zs', 'bc', 'wa', 'ws', 'nn', 'wi', 'b1', 'b2'];
const holLabels = {
  'ny': 'Nowy Rok',
  'tk': 'Trzech Króli',
  'wn': 'Wielkanoc',
  'pw': 'Poniedziałek Wielkanocny',
  'm1': 'Święto Pracy',
  'm3': 'Święto Konstytucji 3 Maja',
  'zs': 'Zielone Świątki',
  'bc': 'Boże Ciało',
  'wa': 'Wniebowzięcie NMP',
  'ws': 'Wszystkich Świętych',
  'nn': 'Święto Niepodległości',
  'wi': 'Wigilia',
  'b1': 'Boże Narodzenie (1. dzień)',
  'b2': 'Boże Narodzenie (2. dzień)',
};

/// key -> data (YYYY-MM-DD) dla danego roku
Map<String, String> holidays(int y) {
  final a = y % 19, b = y ~/ 100, c = y % 100;
  final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
  final hh = (19 * a + b - d - g + 15) % 30, i = c ~/ 4, k = c % 4;
  final l = (32 + 2 * e + 2 * i - hh - k) % 7, m = (a + 11 * hh + 22 * l) ~/ 451;
  final mon = (hh + l - 7 * m + 114) ~/ 31, day = ((hh + l - 7 * m + 114) % 31) + 1;
  final easter = DateTime(y, mon, day);
  String at(int n) => isoDate(easter.add(Duration(days: n)));
  final out = <String, String>{
    'ny': isoDate(DateTime(y, 1, 1)),
    'tk': isoDate(DateTime(y, 1, 6)),
    'wn': isoDate(easter),
    'pw': at(1),
    'm1': isoDate(DateTime(y, 5, 1)),
    'm3': isoDate(DateTime(y, 5, 3)),
    'zs': at(49),
    'bc': at(60),
    'wa': isoDate(DateTime(y, 8, 15)),
    'ws': isoDate(DateTime(y, 11, 1)),
    'nn': isoDate(DateTime(y, 11, 11)),
  };
  if (y >= 2025) out['wi'] = isoDate(DateTime(y, 12, 24));
  out['b1'] = isoDate(DateTime(y, 12, 25));
  out['b2'] = isoDate(DateTime(y, 12, 26));
  return out;
}

class Shop {
  /// 7 pozycji (0 = niedziela): null = zamknięte, albo [otwarcie, zamknięcie] w minutach
  final List<List<int>?> days;
  final List<Map<String, String>> off; // {f,t,n}
  final List<String> closed; // pojedyncze daty (stary zapis)
  final List<String> hol;
  Shop(this.days, this.off, this.closed, this.hol);

  static List<List<int>?> _defaultDays(Map<String, dynamic> info) {
    final out = List<List<int>?>.filled(7, null);
    int mm(String s) {
      final p = s.split(':');
      return int.parse(p[0]) * 60 + int.parse(p[1]);
    }

    for (final h in (info['hours'] as List? ?? const [])) {
      final m = Map<String, dynamic>.from(h as Map);
      if (m['closed'] == true || m['open'] == null) continue;
      out[m['day'] as int] = [mm('${m['open']}'), mm('${m['close']}')];
    }
    return out;
  }

  factory Shop.from(Map<String, dynamic> cfg, Map<String, dynamic> info) {
    List<List<int>?> days = _defaultDays(info);
    final h = cfg['hours'];
    var off = <Map<String, String>>[];
    var closed = <String>[];
    var hol = List<String>.from(allHol);
    if (h is Map) {
      final d = h['days'];
      if (d is List && d.length == 7) {
        days = d.map<List<int>?>((x) {
          if (x is Map && x['o'] is num && x['c'] is num && x['o'] < x['c']) {
            return [(x['o'] as num).toInt(), (x['c'] as num).toInt()];
          }
          return null;
        }).toList();
      }
      if (h['off'] is List) {
        off = (h['off'] as List)
            .whereType<Map>()
            .map((e) => {'f': '${e['f'] ?? ''}', 't': '${e['t'] ?? e['f'] ?? ''}', 'n': '${e['n'] ?? ''}'})
            .where((e) => e['f']!.length == 10)
            .toList();
      }
      if (h['closed'] is List) closed = (h['closed'] as List).map((e) => '$e').toList();
      if (h['hol'] is List) hol = (h['hol'] as List).map((e) => '$e').toList();
    }
    return Shop(days, off, closed, hol);
  }

  /// Powód zamknięcia danego dnia albo null, gdy dzień nie jest wolny.
  String? closedReason(DateTime day) {
    final iso = isoDate(day);
    for (final o in off) {
      if (iso.compareTo(o['f']!) >= 0 && iso.compareTo(o['t']!) <= 0) {
        return o['n']!.isEmpty ? 'dzień wolny' : o['n']!;
      }
    }
    if (closed.contains(iso)) return 'dzień wolny';
    final hs = holidays(day.year);
    for (final k in hol) {
      if (hs[k] == iso) return holLabels[k] ?? 'święto';
    }
    return null;
  }

  List<int>? hoursOf(DateTime day) => days[day.weekday % 7];

  /// Tekst statusu: (czyOtwarte, nagłówek, szczegół)
  (bool, String, String) status(DateTime now) {
    final r = closedReason(now);
    final h = hoursOf(now);
    final min = now.hour * 60 + now.minute;
    if (r == null && h != null && min >= h[0] && min < h[1]) {
      final left = h[1] - min;
      return (true, 'Otwarte teraz', 'do ${hhmm(h[1])}${left <= 60 ? ' (jeszcze $left min)' : ''}');
    }
    if (r == null && h != null && min < h[0]) {
      return (false, 'Zamknięte', 'otwieramy dziś o ${hhmm(h[0])}');
    }
    for (var i = 1; i <= 400; i++) {
      final d = DateTime(now.year, now.month, now.day).add(Duration(days: i));
      if (closedReason(d) != null) continue;
      final hh = hoursOf(d);
      if (hh == null) continue;
      final when = i == 1 ? 'jutro' : '${dayNames[d.weekday % 7]} ${shortDate(isoDate(d))}';
      final why = r != null ? '$r. ' : '';
      return (false, 'Zamknięte', '${why}Otwieramy $when o ${hhmm(hh[0])}');
    }
    return (false, 'Zamknięte', r ?? '');
  }

  /// Nadchodzące zamknięcia ustawione przez właściciela (zakresy i pojedyncze dni).
  List<String> upcomingClosures(DateTime now) {
    final today = isoDate(now);
    final list = <String>[];
    for (final o in off) {
      if (o['t']!.compareTo(today) < 0) continue;
      final a = shortDate(o['f']!), b = shortDate(o['t']!);
      final n = o['n']!.isEmpty ? '' : ' – ${o['n']}';
      list.add(o['f'] == o['t'] ? '$a$n' : '$a – $b$n');
    }
    for (final c in closed) {
      if (c.compareTo(today) >= 0) list.add(shortDate(c));
    }
    return list;
  }
}

// ---------------------------------------------------------------- wygląd

ThemeData appTheme() => ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: kRed, brightness: Brightness.light),
      useMaterial3: true,
      appBarTheme: const AppBarTheme(centerTitle: true),
    );

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c).hideCurrentSnackBar();
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(msg)));
}

String authError(Object e) {
  final s = '$e';
  if (s.contains('invalid-credential') || s.contains('wrong-password') || s.contains('user-not-found')) {
    return 'Błędny e-mail lub hasło.';
  }
  if (s.contains('email-already-in-use')) return 'Konto z tym adresem już istnieje.';
  if (s.contains('weak-password')) return 'Hasło jest za słabe (min. 6 znaków).';
  if (s.contains('invalid-email')) return 'Niepoprawny adres e-mail.';
  if (s.contains('network')) return 'Brak połączenia z internetem.';
  if (s.contains('too-many-requests')) return 'Za dużo prób. Spróbuj za chwilę.';
  if (s.contains('permission-denied')) return 'Brak uprawnień do tej operacji.';
  return 'Coś poszło nie tak: $s';
}
