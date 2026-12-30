// Koszyk i TESTOWE zamawianie. Nic nie jest naprawdę płacone: „płatność kartą" to symulacja.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'core.dart';
import 'fb.dart';
import 'dane.dart';

class CartLine {
  final String key, name;
  final double price;
  int qty;
  CartLine(this.key, this.name, this.price, this.qty);
}

final ValueNotifier<List<CartLine>> cart = ValueNotifier<List<CartLine>>([]);

void addToCart(Dish d) {
  final l = List<CartLine>.from(cart.value);
  final i = l.indexWhere((e) => e.key == d.key);
  if (i >= 0) {
    l[i].qty++;
  } else {
    l.add(CartLine(d.key, d.name, d.price, 1));
  }
  cart.value = l;
}

double cartTotal() => cart.value.fold<double>(0, (a, b) => a + b.price * b.qty);

void openCart(BuildContext context, Live live) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => CartSheet(live: live),
  );
}

class CartSheet extends StatefulWidget {
  final Live live;
  const CartSheet({super.key, required this.live});
  @override
  State<CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<CartSheet> {
  bool delivery = false;
  String? place;
  String pay = 'karta-test';
  final name = TextEditingController();
  final phone = TextEditingController();
  final addr = TextEditingController();
  final note = TextEditingController();
  bool busy = false;

  Place? get pl {
    if (place == null) return null;
    for (final p in deliveryPlaces(widget.live)) {
      if (p.name == place) return p;
    }
    return null;
  }

  double get fee {
    if (!delivery) return 0;
    final p = pl;
    if (p == null || p.fee == null) return 0;
    if (p.freeFrom != null && p.freeFrom! > 0 && cartTotal() >= p.freeFrom!) return 0;
    return p.fee!;
  }

  Future<void> submit() async {
    final user = fbReady ? fa.currentUser : null;
    if (user == null) {
      toast(context, 'Zaloguj się w zakładce Konto, żeby złożyć zamówienie.');
      return;
    }
    if (name.text.trim().isEmpty || phone.text.trim().length < 9) {
      toast(context, 'Wpisz imię i numer telefonu.');
      return;
    }
    if (delivery) {
      if (place == null || addr.text.trim().isEmpty) {
        toast(context, 'Wybierz miejscowość i wpisz adres dowozu.');
        return;
      }
      final p = pl;
      if (p != null && p.min != null && cartTotal() < p.min!) {
        toast(context, 'Minimalne zamówienie do ${p.name}: ${zl(p.min!)}.');
        return;
      }
    }
    if (pay == 'karta-test') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Płatność kartą – TEST'),
          content: Text(
              'To jest tryb testowy. Żadne pieniądze nie zostaną pobrane i nie podajesz numeru karty.\n\n'
              'Do zapłaty (symulacja): ${zl(cartTotal() + fee)}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Anuluj')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Zapłać (test)')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => busy = true);
    try {
      final total = cartTotal() + fee;
      final ref = await fs.collection('orders').add({
        'uid': user.uid,
        'email': user.email ?? '',
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'mode': delivery ? 'dowoz' : 'odbior',
        'place': delivery ? place : '',
        'address': delivery ? addr.text.trim() : '',
        'note': note.text.trim(),
        'items': cart.value.map((e) => {'key': e.key, 'name': e.name, 'price': e.price, 'qty': e.qty}).toList(),
        'itemsTotal': cartTotal(),
        'fee': fee,
        'total': total,
        'pay': pay == 'karta-test' ? 'karta (TEST, bez pobrania)' : 'gotówka przy odbiorze',
        'paid': pay == 'karta-test',
        'test': true,
        'status': 'nowe',
        'createdAt': FieldValue.serverTimestamp(),
      });
      cart.value = [];
      if (!mounted) return;
      Navigator.pop(context);
      showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Zamówienie testowe wysłane'),
          content: Text('Numer: ${ref.id.substring(0, 6).toUpperCase()}\n\n'
              'To tylko test: pizzeria nie przygotuje tego zamówienia. '
              'Prawdziwe zamówienie złożysz telefonicznie: $kPhoneShow.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
            FilledButton(onPressed: () { Navigator.pop(c); callPizzeria(); }, child: const Text('Zadzwoń')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        toast(context, authError(e).contains('uprawnie')
            ? 'Brak uprawnień: właściciel musi opublikować nowe reguły Firestore (kolekcja orders).'
            : authError(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final places = deliveryPlaces(widget.live);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ValueListenableBuilder<List<CartLine>>(
        valueListenable: cart,
        builder: (_, lines, __) => ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Koszyk (tryb testowy)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Zamówienia przez aplikację są na razie tylko testem. Prawdziwe zamawiasz telefonicznie.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
          for (final l in lines)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.name),
              subtitle: Text(zl(l.price * l.qty)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    final n = List<CartLine>.from(cart.value);
                    final i = n.indexWhere((e) => e.key == l.key);
                    if (i >= 0) {
                      n[i].qty--;
                      if (n[i].qty <= 0) n.removeAt(i);
                    }
                    cart.value = n;
                    if (n.isEmpty) Navigator.pop(context);
                  },
                ),
                Text('${l.qty}', style: const TextStyle(fontSize: 16)),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () {
                    final n = List<CartLine>.from(cart.value);
                    final i = n.indexWhere((e) => e.key == l.key);
                    if (i >= 0) n[i].qty++;
                    cart.value = n;
                  },
                ),
              ]),
            ),
          const Divider(),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Odbiór'), icon: Icon(Icons.store)),
              ButtonSegment(value: true, label: Text('Dowóz'), icon: Icon(Icons.delivery_dining)),
            ],
            selected: {delivery},
            onSelectionChanged: (s) => setState(() => delivery = s.first),
          ),
          const SizedBox(height: 8),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Imię', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telefon', border: OutlineInputBorder())),
          if (delivery) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: place,
              decoration: const InputDecoration(labelText: 'Miejscowość', border: OutlineInputBorder()),
              items: [for (final p in places) DropdownMenuItem(value: p.name, child: Text(p.name))],
              onChanged: (v) => setState(() => place = v),
            ),
            const SizedBox(height: 8),
            TextField(controller: addr, decoration: const InputDecoration(labelText: 'Adres (ulica, numer)', border: OutlineInputBorder())),
          ],
          const SizedBox(height: 8),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Uwagi (opcjonalnie)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: 'karta-test',
            groupValue: pay,
            onChanged: (v) => setState(() => pay = v!),
            title: const Text('Karta online (TEST, bez pobrania)'),
          ),
          RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: 'gotowka',
            groupValue: pay,
            onChanged: (v) => setState(() => pay = v!),
            title: const Text('Gotówka lub karta przy odbiorze'),
          ),
          const Divider(),
          if (delivery) Text('Dowóz: ${zl(fee)}'),
          Text('Razem: ${zl(cartTotal() + fee)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: busy || lines.isEmpty ? null : submit,
            icon: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.lock_outline),
            label: Text(pay == 'karta-test' ? 'Zapłać kartą (test)' : 'Złóż zamówienie (test)'),
          ),
        ]),
      ),
    );
  }
}
