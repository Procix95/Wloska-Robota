import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'adm.dart';
import 'core.dart';
import 'fb.dart';

class _U {
  final String id;
  final Map<String, dynamic> d;
  Map<String, dynamic>? loyal;
  _U(this.id, this.d);
  String get email => '${d['email'] ?? ''}';
  String get name => '${d['name'] ?? ''}';
}

Future<List<_U>> _loadUsers() async {
  final us = await fs.collection('users').get();
  final ly = await fs.collection('loyalty').get();
  final lm = {for (final l in ly.docs) l.id: l.data()};
  final out = [for (final u in us.docs) _U(u.id, u.data())..loyal = lm[u.id]];
  out.sort((a, b) => tsMs(b.d['createdAt']).compareTo(tsMs(a.d['createdAt'])));
  return out;
}

// ------------------------------------------------------------------ klienci

class ClientsPage extends StatefulWidget {
  const ClientsPage({super.key});
  @override
  State<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends State<ClientsPage> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    return Loader<List<_U>>(
      load: _loadUsers,
      builder: (c, all, reload) {
        final f = all.where((u) => q.isEmpty || u.email.toLowerCase().contains(q) || u.name.toLowerCase().contains(q)).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Szukaj po e-mailu lub imieniu (${all.length} klientów)', border: const OutlineInputBorder(), isDense: true),
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: reload,
              child: ListView.builder(
                itemCount: f.length,
                itemBuilder: (c, i) {
                  final u = f[i];
                  final st = (u.loyal?['stamps'] ?? 0);
                  return ListTile(
                    title: Text(u.name.isEmpty ? u.email : u.name),
                    subtitle: Text('${u.email}\nPieczątki: $st/$kLoyalGoal · wizyt: ${u.loyal?['total'] ?? 0}'),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientDetail(u.id, u.d, u.loyal)));
                      reload();
                    },
                  );
                },
              ),
            ),
          ),
        ]);
      },
    );
  }
}

class ClientDetail extends StatefulWidget {
  final String uid;
  final Map<String, dynamic> user;
  final Map<String, dynamic>? loyal;
  const ClientDetail(this.uid, this.user, this.loyal, {super.key});
  @override
  State<ClientDetail> createState() => _ClientDetailState();
}

class _ClientDetailState extends State<ClientDetail> {
  int refresh = 0;

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _coupons() async {
    final s = await fs.collection('coupons').where('uid', isEqualTo: widget.uid).get();
    final l = s.docs.toList();
    l.sort((a, b) => tsMs(b.data()['createdAt']).compareTo(tsMs(a.data()['createdAt'])));
    return l;
  }

  Future<void> grant() async {
    final r = await showGrantDialog(context, widget.uid, '${widget.user['email'] ?? ''}');
    if (r == true) setState(() => refresh++);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final l = widget.loyal;
    return Scaffold(
      appBar: AppBar(title: Text('${u['name'] ?? u['email'] ?? 'Klient'}', style: const TextStyle(fontSize: 17))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('${u['email'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
        Text('Założone: ${u['createdAt'] is Timestamp ? fmtDateTime(tsMs(u['createdAt'])) : '—'}'),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Pieczątki: ${l?['stamps'] ?? 0}/$kLoyalGoal\nWszystkie wizyty: ${l?['total'] ?? 0}\nPizze gratis: ${l?['rewards'] ?? 0}\nOstatnia pieczątka: ${l?['lastStampAt'] is Timestamp ? fmtDateTime(tsMs(l!['lastStampAt'])) : '—'}',
            ),
          ),
        ),
        Row(children: [
          const Expanded(child: Text('Kody i rabaty', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          FilledButton.icon(onPressed: grant, icon: const Icon(Icons.add), label: const Text('Przyznaj kod')),
        ]),
        FutureBuilder(
          key: ValueKey(refresh),
          future: _coupons(),
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
            if (s.hasError) return Text(authError(s.error!));
            final docs = s.data!;
            if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(12), child: Text('Brak kodów.'));
            return Column(children: [
              for (final d in docs)
                Card(
                  child: ListTile(
                    title: Text('${d['code']}', style: TextStyle(fontWeight: FontWeight.w800, decoration: d['used'] == true ? TextDecoration.lineThrough : null)),
                    subtitle: Text('${d['description']}\nWażny do: ${d['expiresAt'] is Timestamp ? fmtDateTime(tsMs(d['expiresAt'])) : 'bez limitu'}${d['used'] == true ? '\nWykorzystany' : ''}'),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (!await confirmDlg(context, 'Usunąć kod ${d['code']}?')) return;
                        try {
                          await d.reference.delete();
                          setState(() => refresh++);
                        } catch (e) {
                          if (context.mounted) toast(context, authError(e));
                        }
                      },
                    ),
                  ),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}

/// Okno przyznawania kodu klientowi (uid == '__all__' → wszystkim).
Future<bool?> showGrantDialog(BuildContext context, String uid, String email) {
  final desc = TextEditingController();
  final code = TextEditingController();
  final days = TextEditingController(text: '30');
  return showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(uid == '__all__' ? 'Kod dla wszystkich klientów' : 'Kod dla $email'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: desc, maxLength: 120, decoration: const InputDecoration(labelText: 'Opis rabatu (np. −10% na pizzę)')),
          TextField(controller: code, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: uid == '__all__' ? 'Przedrostek (opcjonalnie)' : 'Kod (puste = losowy)')),
          TextField(controller: days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Ważny dni (puste = bez limitu)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Anuluj')),
        FilledButton(
          onPressed: () async {
            final text = desc.text.trim();
            if (text.isEmpty) return toast(d, 'Wpisz opis rabatu.');
            Timestamp? exp;
            final dn = days.text.trim();
            if (dn.isNotEmpty) {
              final n = int.tryParse(dn) ?? 0;
              if (n < 1 || n > 3650) return toast(d, 'Ważność: 1–3650 dni.');
              final t = DateTime.now().add(Duration(days: n));
              exp = Timestamp.fromDate(DateTime(t.year, t.month, t.day, 23, 59, 59));
            }
            try {
              if (uid == '__all__') {
                final pre = code.text.trim().toUpperCase();
                if (pre.isNotEmpty && !RegExp(r'^[A-Z0-9-]{2,18}$').hasMatch(pre)) return toast(d, 'Przedrostek: 2–18 znaków (litery, cyfry, myślnik).');
                final users = await _loadUsers();
                if (!await confirmDlg(d, 'Przyznać ten rabat WSZYSTKIM klientom (${users.length})?')) return;
                final exist = await fs.collection('coupons').get();
                final taken = {for (final c in exist.docs) '${c['code']}'};
                for (var i = 0; i < users.length; i += 400) {
                  final b = fs.batch();
                  for (final u in users.skip(i).take(400)) {
                    String cd;
                    do {
                      cd = genCode(pre);
                    } while (!taken.add(cd));
                    b.set(fs.collection('coupons').doc(), {'uid': u.id, 'userEmail': u.email, 'code': cd, 'description': text, 'expiresAt': exp, 'used': false, 'createdAt': FieldValue.serverTimestamp()});
                  }
                  await b.commit();
                }
              } else {
                var cd = code.text.trim().toUpperCase();
                if (cd.isEmpty) cd = genCode();
                if (!RegExp(r'^[A-Z0-9-]{3,30}$').hasMatch(cd)) return toast(d, 'Kod: 3–30 znaków (litery, cyfry, myślnik).');
                final ex = await fs.collection('coupons').where('code', isEqualTo: cd).limit(1).get();
                if (ex.docs.isNotEmpty) return toast(d, 'Taki kod już istnieje.');
                await fs.collection('coupons').add({'uid': uid, 'userEmail': email, 'code': cd, 'description': text, 'expiresAt': exp, 'used': false, 'createdAt': FieldValue.serverTimestamp()});
              }
              if (d.mounted) Navigator.pop(d, true);
            } catch (e) {
              if (d.mounted) toast(d, authError(e));
            }
          },
          child: const Text('Przyznaj'),
        ),
      ],
    ),
  );
}

// ------------------------------------------------------------------ rabaty i kody promocyjne

class DiscountsPage extends StatefulWidget {
  const DiscountsPage({super.key});
  @override
  State<DiscountsPage> createState() => _DiscountsPageState();
}

class _DiscountsPageState extends State<DiscountsPage> {
  int refresh = 0;

  Future<void> newPromo() async {
    final desc = TextEditingController(), code = TextEditingController(text: 'WR${genCode()}'), days = TextEditingController(text: '30');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nowy kod promocyjny'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Klient wpisuje go w Koncie → „Masz kod promocyjny?" i dostaje rabat.', style: TextStyle(fontSize: 12)),
            TextField(controller: code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Kod (3–20 liter i cyfr)')),
            TextField(controller: desc, maxLength: 120, decoration: const InputDecoration(labelText: 'Opis rabatu')),
            TextField(controller: days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Ważny dni (puste = bez limitu)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Anuluj')),
          FilledButton(
            onPressed: () async {
              final cd = code.text.replaceAll(RegExp(r'\s+'), '').toUpperCase();
              if (!RegExp(r'^[A-Z0-9]{3,20}$').hasMatch(cd)) return toast(d, 'Kod: 3–20 liter i cyfr (bez spacji i polskich znaków).');
              if (desc.text.trim().isEmpty) return toast(d, 'Wpisz opis rabatu.');
              Timestamp? exp;
              if (days.text.trim().isNotEmpty) {
                final n = int.tryParse(days.text.trim()) ?? 0;
                if (n < 1 || n > 3650) return toast(d, 'Ważność: 1–3650 dni.');
                final t = DateTime.now().add(Duration(days: n));
                exp = Timestamp.fromDate(DateTime(t.year, t.month, t.day, 23, 59, 59));
              }
              try {
                final ex = await fs.doc('promoCodes/$cd').get();
                if (ex.exists) return toast(d, 'Taki kod promocyjny już istnieje.');
                await fs.doc('promoCodes/$cd').set({'code': cd, 'description': desc.text.trim(), 'expiresAt': exp, 'active': true, 'createdAt': FieldValue.serverTimestamp()});
                if (d.mounted) Navigator.pop(d, true);
              } catch (e) {
                if (d.mounted) toast(d, authError(e));
              }
            },
            child: const Text('Utwórz'),
          ),
        ],
      ),
    );
    if (ok == true) setState(() => refresh++);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(10), children: [
      Card(
        child: ListTile(
          leading: const Icon(Icons.group),
          title: const Text('Kod dla WSZYSTKICH klientów'),
          subtitle: const Text('Każdy dostaje własny, osobny kod'),
          onTap: () async {
            final r = await showGrantDialog(context, '__all__', '');
            if (r == true && mounted) toast(context, 'Przyznano kody wszystkim klientom.');
          },
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.person_add_alt_1),
          title: const Text('Kod dla jednego klienta'),
          subtitle: const Text('Wybierz klienta na liście w zakładce Klienci'),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        const Expanded(child: Text('Kody promocyjne', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
        FilledButton.icon(onPressed: newPromo, icon: const Icon(Icons.add), label: const Text('Nowy kod')),
      ]),
      FutureBuilder(
        key: ValueKey(refresh),
        future: fs.collection('promoCodes').get(),
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
          if (s.hasError) return Text(authError(s.error!));
          final docs = s.data!.docs;
          if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(12), child: Text('Brak kodów promocyjnych.'));
          return Column(children: [
            for (final d in docs)
              Card(
                child: ListTile(
                  title: Text('${d.id}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${d['description']}\nDo: ${d['expiresAt'] is Timestamp ? fmtDateTime(tsMs(d['expiresAt'])) : 'bez limitu'}'),
                  isThreeLine: true,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Switch(
                      value: d['active'] == true,
                      onChanged: (v) async {
                        try {
                          await d.reference.update({'active': v});
                          setState(() => refresh++);
                        } catch (e) {
                          if (context.mounted) toast(context, authError(e));
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (!await confirmDlg(context, 'Usunąć kod ${d.id}?')) return;
                        try {
                          await d.reference.delete();
                          setState(() => refresh++);
                        } catch (e) {
                          if (context.mounted) toast(context, authError(e));
                        }
                      },
                    ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    ]);
  }
}

// ------------------------------------------------------------------ obsługa (konta pracowników)

class StaffPage extends StatefulWidget {
  const StaffPage({super.key});
  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  final name = TextEditingController(), email = TextEditingController(), pass = TextEditingController();
  int refresh = 0;
  bool busy = false;

  Future<void> create() async {
    final em = email.text.trim().toLowerCase();
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(em)) return toast(context, 'Wpisz poprawny e-mail.');
    if (pass.text.length < 6) return toast(context, 'Hasło musi mieć min. 6 znaków.');
    setState(() => busy = true);
    FirebaseAuth? a2;
    try {
      FirebaseApp app2;
      try {
        app2 = Firebase.app('staff-creator');
      } catch (_) {
        app2 = await Firebase.initializeApp(name: 'staff-creator', options: fbOptions);
      }
      a2 = FirebaseAuth.instanceFor(app: app2);
      try {
        final cr = await a2.createUserWithEmailAndPassword(email: em, password: pass.text);
        if (name.text.trim().isNotEmpty) await cr.user!.updateDisplayName(name.text.trim());
        final uid = cr.user!.uid;
        await a2.signOut();
        await fs.doc('staff/$uid').set({'email': em, 'name': name.text.trim(), 'createdAt': FieldValue.serverTimestamp()});
        if (mounted) toast(context, 'Gotowe! Konto $em utworzone. Przekaż pracownikowi e-mail i hasło.');
        name.clear();
        email.clear();
        pass.clear();
      } on FirebaseAuthException catch (e) {
        try {
          await a2.signOut();
        } catch (_) {}
        if (e.code == 'email-already-in-use') {
          final us = await fs.collection('users').where('email', isEqualTo: em).limit(1).get();
          if (us.docs.isNotEmpty && mounted && await confirmDlg(context, 'Konto $em już istnieje. Nadać mu uprawnienia do skanowania?')) {
            await fs.doc('staff/${us.docs.first.id}').set({'email': em, 'name': '${us.docs.first['name'] ?? name.text.trim()}', 'createdAt': FieldValue.serverTimestamp()});
            if (mounted) toast(context, 'Nadano uprawnienia do skanowania: $em');
          } else if (us.docs.isEmpty && mounted) {
            toast(context, 'Takie konto już istnieje, ale nie ma go na liście klientów (musi się najpierw raz zalogować).');
          }
        } else {
          rethrow;
        }
      }
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() {
        busy = false;
        refresh++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(12), children: [
      const Text('Pracownik z takim kontem widzi tylko skaner i zamówienia. Nie widzi klientów ani ustawień.', style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 8),
      TextField(controller: name, decoration: const InputDecoration(labelText: 'Imię pracownika', border: OutlineInputBorder(), isDense: true)),
      const SizedBox(height: 8),
      TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-mail pracownika', border: OutlineInputBorder(), isDense: true)),
      const SizedBox(height: 8),
      TextField(controller: pass, decoration: const InputDecoration(labelText: 'Hasło startowe (min. 6 znaków)', border: OutlineInputBorder(), isDense: true)),
      const SizedBox(height: 8),
      FilledButton(onPressed: busy ? null : create, child: Text(busy ? 'Tworzę…' : 'Utwórz konto obsługi')),
      const SizedBox(height: 12),
      const Text('Aktywne konta obsługi', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      FutureBuilder(
        key: ValueKey(refresh),
        future: fs.collection('staff').get(),
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
          if (s.hasError) return Text(authError(s.error!));
          final docs = s.data!.docs;
          if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(12), child: Text('Brak kont obsługi.'));
          return Column(children: [
            for (final d in docs)
              Card(
                child: ListTile(
                  title: Text('${d['name'] ?? ''}'.isEmpty ? '${d['email']}' : '${d['name']}'),
                  subtitle: Text('${d['email']}'),
                  trailing: TextButton(
                    onPressed: () async {
                      if (!await confirmDlg(context, 'Odebrać temu kontu uprawnienia?')) return;
                      try {
                        await d.reference.delete();
                        setState(() => refresh++);
                      } catch (e) {
                        if (context.mounted) toast(context, authError(e));
                      }
                    },
                    child: const Text('Odbierz dostęp'),
                  ),
                ),
              ),
          ]);
        },
      ),
    ]);
  }
}

// ------------------------------------------------------------------ raport

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  int range = 0; // 0 dziś, 7, 30
  String type = '';
  int refresh = 0;

  static const evLabel = {'stamp': '➕ Pieczątka', 'reward': '🍕 Pizza gratis', 'unstamp': '↩ Cofnięta pieczątka', 'coupon': '🎟 Kod', 'couponundo': '↩ Cofnięty kod'};

  Future<(List<Map<String, dynamic>>, int)> _load() async {
    final since = DateTime.now().subtract(const Duration(days: 29));
    final s0 = DateTime(since.year, since.month, since.day);
    final snap = await fs.collection('logs').where('at', isGreaterThanOrEqualTo: Timestamp.fromDate(s0)).orderBy('at', descending: true).limit(3000).get();
    final us = await fs.collection('users').get();
    final evs = [for (final d in snap.docs) d.data()];
    final st = DateTime.now();
    final start = range == 0 ? DateTime(st.year, st.month, st.day) : DateTime(st.year, st.month, st.day).subtract(Duration(days: range - 1));
    final newClients = us.docs.where((u) => tsMs(u.data()['createdAt']) >= start.millisecondsSinceEpoch).length;
    return (evs, newClients);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      key: ValueKey('$refresh'),
      future: _load(),
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(authError(s.error!))));
        final all = s.data!.$1;
        final newClients = s.data!.$2;
        final now = DateTime.now();
        final start = (range == 0 ? DateTime(now.year, now.month, now.day) : DateTime(now.year, now.month, now.day).subtract(Duration(days: range - 1))).millisecondsSinceEpoch;
        final evs = all.where((e) => tsMs(e['at']) >= start).toList();
        int cnt(String t) => evs.where((e) => e['type'] == t).length;
        final by = <String, Map<String, int>>{};
        for (final e in evs) {
          final k = '${e['byName'] ?? '(nieznany)'}';
          final m = by.putIfAbsent(k, () => {'stamp': 0, 'reward': 0, 'coupon': 0, 'unstamp': 0});
          if (m.containsKey(e['type'])) m[e['type']] = m[e['type']]! + 1;
        }
        final list = evs.where((e) => type.isEmpty || e['type'] == type || (type == 'coupon' && e['type'] == 'couponundo')).take(100).toList();
        Widget stat(int n, String l) => Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(children: [Text('$n', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)), Text(l, style: const TextStyle(fontSize: 11), textAlign: TextAlign.center)]))));
        return RefreshIndicator(
          onRefresh: () async => setState(() => refresh++),
          child: ListView(padding: const EdgeInsets.all(10), children: [
            SegmentedButton<int>(
              segments: const [ButtonSegment(value: 0, label: Text('Dziś')), ButtonSegment(value: 7, label: Text('7 dni')), ButtonSegment(value: 30, label: Text('30 dni'))],
              selected: {range},
              onSelectionChanged: (v) => setState(() => range = v.first),
            ),
            const SizedBox(height: 8),
            Row(children: [stat(cnt('stamp'), 'pieczątek'), stat(cnt('reward'), 'pizz gratis'), stat(cnt('coupon'), 'kodów'), stat(newClients, 'nowych klientów')]),
            const Text('Według pracownika', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (by.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Brak zdarzeń w tym okresie.')),
            for (final e in (by.keys.toList()..sort()))
              ListTile(dense: true, title: Text(e), subtitle: Text('➕ ${by[e]!['stamp']} · 🍕 ${by[e]!['reward']} · 🎟 ${by[e]!['coupon']}${by[e]!['unstamp']! > 0 ? ' · ↩ ${by[e]!['unstamp']}' : ''}')),
            const Divider(),
            Row(children: [
              const Expanded(child: Text('Zdarzenia', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              DropdownButton<String>(
                value: type,
                items: const [
                  DropdownMenuItem(value: '', child: Text('Wszystkie')),
                  DropdownMenuItem(value: 'stamp', child: Text('Pieczątki')),
                  DropdownMenuItem(value: 'reward', child: Text('Pizze gratis')),
                  DropdownMenuItem(value: 'coupon', child: Text('Kody')),
                  DropdownMenuItem(value: 'unstamp', child: Text('Cofnięte')),
                ],
                onChanged: (v) => setState(() => type = v ?? ''),
              ),
            ]),
            if (list.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Brak zdarzeń.')),
            for (final e in list)
              ListTile(
                dense: true,
                title: Text('${evLabel[e['type']] ?? e['type']} — ${e['customerName'] ?? ''}'),
                subtitle: Text('${fmtDateTime(tsMs(e['at']))} · ${e['byName'] ?? ''}${('${e['detail'] ?? ''}').isNotEmpty ? ' · ${e['detail']}' : ''}'),
              ),
          ]),
        );
      },
    );
  }
}
