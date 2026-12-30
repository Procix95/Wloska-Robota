import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'core.dart';
import 'fb.dart';

const evLabel = {
  'stamp': '➕ Pieczątka',
  'reward': '🍕 Pizza gratis',
  'unstamp': '↩ Cofnięta pieczątka',
  'coupon': '🎟 Kod',
  'couponundo': '↩ Cofnięty kod',
};

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  late Future<_Today> fut = _load();

  Future<_Today> _load() async {
    final n = DateTime.now();
    final start = Timestamp.fromDate(DateTime(n.year, n.month, n.day));
    final t = _Today();
    final lg = await fs.collection('logs').where('at', isGreaterThanOrEqualTo: start).orderBy('at', descending: true).limit(500).get();
    t.logs = lg.docs.map((d) => d.data()).toList();
    try {
      final us = await fs.collection('users').where('createdAt', isGreaterThanOrEqualTo: start).get();
      t.newUsers = us.docs.length;
    } catch (_) {
      t.newUsers = -1;
    }
    try {
      final os = await fs.collection('orders').where('createdAt', isGreaterThanOrEqualTo: start).get();
      t.orders = os.docs.length;
    } catch (_) {
      t.orders = -1;
    }
    return t;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Today>(
        future: fut,
        builder: (context, s) {
          if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(authError(s.error!))));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final t = s.data!;
          int c(String type) => t.logs.where((e) => e['type'] == type).length;
          Widget tile(String label, String v, IconData i) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Icon(i, color: kRed),
                    Text(v, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                    Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                  ]),
                ),
              );
          return RefreshIndicator(
            onRefresh: () async {
              setState(() => fut = _load());
              await fut;
            },
            child: ListView(padding: const EdgeInsets.all(10), children: [
              const Text('Dziś w pizzerii', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.05,
                children: [
                  tile('pieczątki', '${c('stamp')}', Icons.add_circle_outline),
                  tile('pizze gratis', '${c('reward')}', Icons.local_pizza),
                  tile('kody rabatowe', '${c('coupon')}', Icons.local_offer),
                  tile('nowi klienci', t.newUsers < 0 ? '–' : '${t.newUsers}', Icons.person_add),
                  tile('zamówienia (test)', t.orders < 0 ? '–' : '${t.orders}', Icons.shopping_basket),
                  tile('wszystkich zdarzeń', '${t.logs.length}', Icons.list),
                ],
              ),
              const Text('Ostatnie zdarzenia', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              for (final e in t.logs.take(40))
                ListTile(
                  dense: true,
                  title: Text('${evLabel[e['type']] ?? e['type']} · ${e['customerName'] ?? ''}'),
                  subtitle: Text('${fmtDateTime(tsMs(e['at']))} · ${e['byName'] ?? ''}${'${e['detail'] ?? ''}'.isEmpty ? '' : ' — ${e['detail']}'}'),
                ),
              if (t.logs.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Dzisiaj jeszcze nic się nie wydarzyło.')),
            ]),
          );
        },
      );
}

class _Today {
  List<Map<String, dynamic>> logs = [];
  int newUsers = 0, orders = 0;
}

// ------------------------------------------------------------------ zamówienia (testowe)

const orderStatuses = ['nowe', 'w realizacji', 'gotowe', 'wydane', 'anulowane'];

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: fs.collection('orders').orderBy('createdAt', descending: true).limit(60).snapshots(),
        builder: (context, s) {
          if (s.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text('Nie można wczytać zamówień: ${authError(s.error!)}\n\n'
                    'Opublikuj w Firebase nowe reguły z kolekcją orders.'),
              ),
            );
          }
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final docs = s.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('Brak zamówień. (Zamówienia z aplikacji klienta to na razie testy.)'));
          return ListView(padding: const EdgeInsets.all(8), children: [
            for (final d in docs) _orderCard(context, d),
          ]);
        },
      );

  Widget _orderCard(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final o = d.data();
    final items = (o['items'] as List? ?? []).map((i) => '${i['qty']}× ${i['name']}').join('\n');
    final status = '${o['status'] ?? 'nowe'}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('#${d.id.substring(0, 6).toUpperCase()} · ${o['name']}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            if (o['test'] == true) const Chip(label: Text('TEST'), visualDensity: VisualDensity.compact),
          ]),
          Text(fmtDateTime(tsMs(o['createdAt'])), style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 6),
          Text(items),
          const SizedBox(height: 6),
          Text('${o['mode'] == 'dowoz' ? '🚚 Dowóz: ${o['place']}, ${o['address']}' : '🏪 Odbiór'}'
              '${'${o['note'] ?? ''}'.isEmpty ? '' : '\nUwagi: ${o['note']}'}'),
          Text('Razem: ${zl((o['total'] as num?) ?? 0)} · ${o['pay']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          Row(children: [
            TextButton.icon(
              onPressed: () => openUrl('tel:${o['phone']}'),
              icon: const Icon(Icons.phone),
              label: Text('${o['phone']}'),
            ),
            const Spacer(),
            DropdownButton<String>(
              value: orderStatuses.contains(status) ? status : 'nowe',
              items: [for (final s in orderStatuses) DropdownMenuItem(value: s, child: Text(s))],
              onChanged: (v) async {
                if (v == null) return;
                try {
                  await d.reference.update({'status': v});
                } catch (e) {
                  if (context.mounted) toast(context, authError(e));
                }
              },
            ),
          ]),
        ]),
      ),
    );
  }
}
