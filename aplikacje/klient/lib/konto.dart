import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'core.dart';
import 'fb.dart';
import 'dane.dart';

class KontoPage extends StatelessWidget {
  final Live live;
  const KontoPage({super.key, required this.live});

  @override
  Widget build(BuildContext context) {
    if (!fbReady) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text('Konto jest chwilowo niedostępne (brak połączenia z bazą).\n$fbError'),
      );
    }
    return StreamBuilder<User?>(
      stream: fa.authStateChanges(),
      builder: (context, snap) {
        final u = snap.data;
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        return u == null ? const LoginForm() : AccountView(user: u);
      },
    );
  }
}

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});
  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool register = false, busy = false;

  Future<void> run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, authError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Konto klienta', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text('Zaloguj się, żeby mieć kartę lojalnościową (10 pieczątek = pizza), kody rabatowe i historię zamówień testowych.'),
      const SizedBox(height: 16),
      TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(labelText: 'E-mail', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: pass,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Hasło', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: busy
            ? null
            : () => run(() async {
                  final e = email.text.trim(), p = pass.text;
                  if (register) {
                    await fa.createUserWithEmailAndPassword(email: e, password: p);
                  } else {
                    await fa.signInWithEmailAndPassword(email: e, password: p);
                  }
                }),
        child: Text(register ? 'Załóż konto' : 'Zaloguj'),
      ),
      TextButton(
        onPressed: () => setState(() => register = !register),
        child: Text(register ? 'Mam już konto – zaloguj' : 'Nie mam konta – załóż'),
      ),
      if (!register)
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                    if (email.text.trim().isEmpty) throw 'Wpisz e-mail, na który wyślemy link.';
                    await fa.sendPasswordResetEmail(email: email.text.trim());
                    if (mounted) toast(context, 'Wysłaliśmy link do zmiany hasła.');
                  }),
          child: const Text('Nie pamiętam hasła'),
        ),
      const Divider(height: 28),
      OutlinedButton.icon(
        onPressed: busy ? null : () => run(() async { await startGoogleLogin('klient'); }),
        icon: const Icon(Icons.login),
        label: const Text('Zaloguj przez Google'),
      ),
      const SizedBox(height: 8),
      const Text('Konto jest wspólne ze stroną wloskarobota.eu: te same pieczątki i kody.',
          style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]);
  }
}

class AccountView extends StatefulWidget {
  final User user;
  const AccountView({super.key, required this.user});
  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  late Future<void> ready;

  @override
  void initState() {
    super.initState();
    ready = ensureAccount(widget.user);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    return FutureBuilder<void>(
      future: ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(padding: const EdgeInsets.all(14), children: [
          Row(children: [
            Expanded(
              child: Text('Cześć${(u.displayName ?? '').isEmpty ? '' : ', ${u.displayName}'}!',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            TextButton(onPressed: () => fa.signOut(), child: const Text('Wyloguj')),
          ]),
          Text(u.email ?? '', style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 10),
          if (snap.hasError)
            Text('Nie udało się wczytać profilu: ${authError(snap.error!)}', style: const TextStyle(color: kRed)),
          _card(u),
          const SizedBox(height: 12),
          _coupons(u),
          const SizedBox(height: 12),
          _orders(u),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => openUrl('$kSite/usun-konto.html'),
            child: const Text('Usuń konto i dane'),
          ),
        ]);
      },
    );
  }

  Widget _card(User u) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: fs.collection('loyalty').doc(u.uid).snapshots(),
      builder: (context, s) {
        final d = s.data?.data() ?? {};
        final stamps = (d['stamps'] as num?)?.toInt() ?? 0;
        final rewards = (d['rewards'] as num?)?.toInt() ?? 0;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              const Text('Karta lojalnościowa', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
                for (var i = 0; i < kLoyalGoal; i++)
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: i < stamps ? kRed : const Color(0xFFE6DDD9),
                    child: i < stamps ? const Icon(Icons.local_pizza, size: 18, color: Colors.white) : Text('${i + 1}'),
                  ),
              ]),
              const SizedBox(height: 6),
              Text(stamps >= kLoyalGoal
                  ? 'Karta pełna: pokaż ją przy kasie po pizzę gratis!'
                  : 'Pieczątki: $stamps / $kLoyalGoal   ·   Odebrane pizze gratis: $rewards'),
              const SizedBox(height: 10),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: QrImageView(data: 'KL:${u.uid}', size: 190),
              ),
              const Text('Pokaż ten kod przy kasie – obsługa doda pieczątkę.',
                  style: TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
        );
      },
    );
  }

  Widget _coupons(User u) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: fs.collection('coupons').where('uid', isEqualTo: u.uid).snapshots(),
      builder: (context, s) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final docs = (s.data?.docs ?? []).map((e) => e.data()).where((c) {
          final exp = tsMs(c['expiresAt']);
          return c['used'] != true && (exp == 0 || exp > now);
        }).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Twoje kody rabatowe', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (docs.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Brak aktywnych kodów.')),
          for (final c in docs)
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.local_offer, color: kRed),
                title: Text('${c['code']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${c['description'] ?? ''}'
                    '${tsMs(c['expiresAt']) > 0 ? '\nważny do ${fmtDateTime(tsMs(c['expiresAt'])).substring(0, 10)}' : ''}'),
                children: [
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(8),
                    child: QrImageView(data: 'WR:${c['code']}', size: 170),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('Pokaż ten kod przy kasie albo podaj go słownie.', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
        ]);
      },
    );
  }

  Widget _orders(User u) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: fs.collection('orders').where('uid', isEqualTo: u.uid).snapshots(),
      builder: (context, s) {
        if (s.hasError || !s.hasData || s.data!.docs.isEmpty) return const SizedBox.shrink();
        final docs = s.data!.docs.map((e) => e.data()).toList()
          ..sort((a, b) => tsMs(b['createdAt']).compareTo(tsMs(a['createdAt'])));
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Zamówienia testowe', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          for (final o in docs.take(10))
            ListTile(
              dense: true,
              title: Text('${fmtDateTime(tsMs(o['createdAt']))} · ${zl((o['total'] as num?) ?? 0)}'),
              subtitle: Text('${(o['items'] as List? ?? []).map((i) => '${i['qty']}× ${i['name']}').join(', ')}\nStatus: ${o['status']}'),
            ),
        ]);
      },
    );
  }
}
