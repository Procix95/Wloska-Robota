import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'core.dart';
import 'fb.dart';
import 'main.dart';

class ScanPage extends StatefulWidget {
  final User user;
  final Role role;
  const ScanPage({super.key, required this.user, required this.role});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final MobileScannerController ctl = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  final manual = TextEditingController();
  bool busy = false;
  String msg = '';
  bool msgOk = true;
  String? custUid;
  Map<String, dynamic>? loyal;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> coupons = [];
  final List<String> hist = [];

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void say(String t, {bool ok = true}) {
    setState(() {
      msg = t;
      msgOk = ok;
    });
    HapticFeedback.mediumImpact();
  }

  void reset() => setState(() {
        busy = false;
        msg = '';
        custUid = null;
        loyal = null;
        coupons = [];
        manual.clear();
      });

  Future<void> onDetect(BarcodeCapture cap) async {
    if (busy || cap.barcodes.isEmpty) return;
    final raw = cap.barcodes.first.rawValue;
    if (raw == null || raw.trim().isEmpty) return;
    await handle(raw);
  }

  Future<void> handle(String raw) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final t = raw.trim();
      final km = RegExp(r'^KL:([A-Za-z0-9]{10,40})$', caseSensitive: false).firstMatch(t);
      if (km != null) {
        await loadCustomer(km.group(1)!);
        return;
      }
      if (t.contains('@')) {
        final sn = await fs.collection('loyalty').where('email', isEqualTo: t.toLowerCase()).get();
        if (sn.docs.isEmpty) {
          say('Nie znaleziono klienta o tym e-mailu (musi raz otworzyć konto).', ok: false);
          setState(() => busy = false);
          return;
        }
        await loadCustomer(sn.docs.first.id);
        return;
      }
      var code = t.toUpperCase();
      if (code.startsWith('WR:')) code = code.substring(3);
      if (!RegExp(r'^[A-Z0-9-]{3,40}$').hasMatch(code)) {
        say('To nie jest kod rabatowy ani karta klienta: ${t.length > 40 ? t.substring(0, 40) : t}', ok: false);
        setState(() => busy = false);
        return;
      }
      final q = await fs.collection('coupons').where('code', isEqualTo: code).get();
      if (q.docs.isEmpty) {
        say('Nie znaleziono kodu $code', ok: false);
        setState(() => busy = false);
        return;
      }
      final good = q.docs.where((d) => couponOff(d.data()) == null).toList();
      if (good.isEmpty) {
        say('Kod $code: ${couponOff(q.docs.first.data())}', ok: false);
        setState(() => busy = false);
        return;
      }
      final r = await redeem(good.first);
      say(r ?? 'ZATWIERDZONE: $code. Kod unieważniony.', ok: r == null);
      if (r == null) hist.insert(0, '🎟 $code');
      setState(() => busy = false);
    } catch (e) {
      say(authError(e), ok: false);
      setState(() => busy = false);
    }
  }

  /// null = kod dobry, inaczej powód odrzucenia
  String? couponOff(Map<String, dynamic> d) {
    if (d['used'] == true) return 'już wykorzystany';
    final exp = tsMs(d['expiresAt']);
    if (exp > 0 && exp < DateTime.now().millisecondsSinceEpoch) return 'wygasł';
    return null;
  }

  Future<String?> redeem(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    String? err;
    try {
      await fs.runTransaction((tx) async {
        final snap = await tx.get(doc.reference);
        if (!snap.exists) {
          err = 'Kod nie istnieje.';
          return;
        }
        final d = snap.data()!;
        final off = couponOff(d);
        if (off != null) {
          err = 'Kod $off.';
          return;
        }
        tx.update(doc.reference, {'used': true, 'usedAt': FieldValue.serverTimestamp()});
        tx.set(fs.collection('logs').doc(),
            logData('coupon', widget.user, '${d['uid'] ?? ''}', '${d['userEmail'] ?? ''}', '${d['code']} — ${d['description']}'));
      });
    } catch (e) {
      return authError(e);
    }
    return err;
  }

  Future<void> loadCustomer(String uid) async {
    final ls = await fs.collection('loyalty').doc(uid).get();
    final cs = await fs.collection('coupons').where('uid', isEqualTo: uid).get();
    if (!ls.exists) {
      say('Ten klient nie ma karty lojalnościowej.', ok: false);
      setState(() => busy = false);
      return;
    }
    setState(() {
      custUid = uid;
      loyal = ls.data();
      coupons = cs.docs.where((d) => couponOff(d.data()) == null).toList();
      msg = '';
    });
    HapticFeedback.lightImpact();
  }

  Future<void> act(String what) async {
    final uid = custUid;
    if (uid == null) return;
    final ref = fs.collection('loyalty').doc(uid);
    try {
      String done = '';
      await fs.runTransaction((tx) async {
        final sn = await tx.get(ref);
        if (!sn.exists) throw 'Klient nie ma karty.';
        final d = sn.data()!;
        final st = (d['stamps'] as num?)?.toInt() ?? 0;
        final tot = (d['total'] as num?)?.toInt() ?? 0;
        final rw = (d['rewards'] as num?)?.toInt() ?? 0;
        final nm = '${d['name'] ?? ''}'.isEmpty ? '${d['email'] ?? ''}' : '${d['name']}';
        if (what == 'stamp') {
          if (st >= kLoyalGoal) throw 'Karta pełna: najpierw wydaj pizzę gratis.';
          tx.update(ref, {'stamps': st + 1, 'total': tot + 1, 'lastStampAt': FieldValue.serverTimestamp()});
          tx.set(fs.collection('logs').doc(), logData('stamp', widget.user, uid, nm, '${st + 1}/$kLoyalGoal'));
          done = '➕ pieczątka ${st + 1}/$kLoyalGoal · $nm';
        } else if (what == 'reward') {
          if (st < kLoyalGoal) throw 'Karta nie jest jeszcze pełna.';
          tx.update(ref, {'stamps': 0, 'rewards': rw + 1, 'lastRewardAt': FieldValue.serverTimestamp()});
          tx.set(fs.collection('logs').doc(), logData('reward', widget.user, uid, nm, 'pizza gratis nr ${rw + 1}'));
          done = '🍕 pizza gratis · $nm';
        } else if (what == 'unstamp') {
          final n = st > 0 ? st - 1 : 0;
          tx.update(ref, {'stamps': n, 'total': tot > 0 ? tot - 1 : 0, 'lastStampAt': null});
          tx.set(fs.collection('logs').doc(), logData('unstamp', widget.user, uid, nm, 'cofnięto do $n/$kLoyalGoal'));
          done = '↩ cofnięto pieczątkę · $nm';
        }
      });
      hist.insert(0, done);
      say('Gotowe: $done');
      await loadCustomer(uid);
    } catch (e) {
      final s = '$e';
      say(s.contains('permission-denied')
          ? 'Odmowa: za krótko od poprzedniej pieczątki (min. $kStampCooldownH h) albo reguły nie pozwalają.'
          : s.startsWith('Exception') || s.contains('[cloud_firestore') ? authError(e) : s,
          ok: false);
    }
  }

  Future<void> useCoupon(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final r = await redeem(d);
    if (r == null) {
      hist.insert(0, '🎟 ${d.data()['code']}');
      say('Wykorzystano kod ${d.data()['code']}.');
      if (custUid != null) await loadCustomer(custUid!);
    } else {
      say(r, ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = loyal;
    final stamps = (l?['stamps'] as num?)?.toInt() ?? 0;
    return ListView(padding: const EdgeInsets.all(10), children: [
      if (custUid == null && !busy)
        SizedBox(
          height: 260,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: MobileScanner(controller: ctl, onDetect: onDetect),
          ),
        ),
      if (busy && custUid == null && msg.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
      if (msg.isNotEmpty)
        Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: msgOk ? const Color(0xFFD7F5DC) : const Color(0xFFFFDAD6),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text('${msgOk ? '✅' : '❌'} $msg', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      if (custUid != null && l != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${l['name'] ?? ''}'.isEmpty ? '${l['email']}' : '${l['name']}',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              Text('${l['email'] ?? ''}', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 8),
              Wrap(spacing: 5, runSpacing: 5, children: [
                for (var i = 0; i < kLoyalGoal; i++)
                  CircleAvatar(radius: 14, backgroundColor: i < stamps ? kRed : const Color(0xFFE6DDD9),
                      child: i < stamps ? const Icon(Icons.local_pizza, size: 15, color: Colors.white) : Text('${i + 1}', style: const TextStyle(fontSize: 11))),
              ]),
              const SizedBox(height: 6),
              Text('Pieczątki $stamps/$kLoyalGoal · pizze gratis: ${(l['rewards'] as num?)?.toInt() ?? 0}'
                  '${tsMs(l['lastStampAt']) > 0 ? '\nOstatnia pieczątka: ${fmtDateTime(tsMs(l['lastStampAt']))}' : ''}'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (stamps < kLoyalGoal) FilledButton.icon(onPressed: () => act('stamp'), icon: const Icon(Icons.add), label: const Text('Dodaj pieczątkę')),
                if (stamps >= kLoyalGoal) FilledButton.icon(onPressed: () => act('reward'), icon: const Icon(Icons.local_pizza), label: const Text('Wydaj pizzę gratis')),
                if (stamps > 0) OutlinedButton(onPressed: () => act('unstamp'), child: const Text('Cofnij pieczątkę')),
              ]),
              if (coupons.isNotEmpty) const Divider(height: 24),
              if (coupons.isNotEmpty) const Text('Aktywne kody klienta', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final c in coupons)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c.data()['code']}'),
                  subtitle: Text('${c.data()['description'] ?? ''}'),
                  trailing: FilledButton.tonal(onPressed: () => useCoupon(c), child: const Text('Wykorzystaj')),
                ),
            ]),
          ),
        ),
      if (custUid != null || msg.isNotEmpty)
        FilledButton.icon(onPressed: reset, icon: const Icon(Icons.qr_code_scanner), label: const Text('Skanuj dalej')),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: TextField(
            controller: manual,
            decoration: const InputDecoration(
                border: OutlineInputBorder(), isDense: true, labelText: 'Kod rabatowy lub e-mail klienta'),
            onSubmitted: (v) => v.trim().isEmpty ? null : handle(v),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => manual.text.trim().isEmpty ? null : handle(manual.text), child: const Text('Sprawdź')),
      ]),
      if (hist.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 14), child: Text('Ostatnie w tej sesji', style: TextStyle(fontWeight: FontWeight.w800))),
      for (final h in hist.take(8)) Text(h),
    ]);
  }
}
