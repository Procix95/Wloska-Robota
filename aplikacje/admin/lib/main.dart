import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'core.dart';
import 'fb.dart';
import 'skaner.dart';
import 'dzis.dart';
import 'klienci.dart';
import 'strona.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initFirebase();
  runApp(const AdminApp());
}

final GlobalKey<ScaffoldMessengerState> msgKey = GlobalKey<ScaffoldMessengerState>();

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Włoska Robota Admin',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: msgKey,
        theme: appTheme(),
        home: fbReady
            ? const AuthGate()
            : Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Brak połączenia z bazą.\n$fbError')))),
      );
}

class Role {
  final bool admin, staff;
  const Role(this.admin, this.staff);
  bool get any => admin || staff;
}

Future<Role> loadRole(User u) async {
  var a = false, s = false;
  try {
    a = (await fs.collection('admins').doc(u.uid).get()).exists;
  } catch (_) {}
  if (!a) {
    try {
      s = (await fs.collection('staff').doc(u.uid).get()).exists;
    } catch (_) {}
  }
  return Role(a, s);
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    listenGoogleLogin('wloskarobotaadmin', (m, ok) => msgKey.currentState?.showSnackBar(SnackBar(content: Text(m))));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: fa.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          final u = snap.data;
          if (u == null) return const LoginPage();
          return RoleGate(user: u);
        },
      );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool busy = false;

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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Włoska Robota – Admin')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('Logowanie dla właściciela i obsługi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-mail', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(
              controller: pass,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Hasło', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy ? null : () => run(() async { await fa.signInWithEmailAndPassword(email: email.text.trim(), password: pass.text); }),
            child: const Text('Zaloguj'),
          ),
          const Divider(height: 28),
          OutlinedButton.icon(
            onPressed: busy ? null : () => run(() async { await startGoogleLogin('admin'); }),
            icon: const Icon(Icons.login),
            label: const Text('Zaloguj przez Google'),
          ),
        ]),
      );
}

class RoleGate extends StatefulWidget {
  final User user;
  const RoleGate({super.key, required this.user});
  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  late Future<Role> fut = loadRole(widget.user);

  @override
  Widget build(BuildContext context) => FutureBuilder<Role>(
        future: fut,
        builder: (context, s) {
          if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final r = s.data!;
          if (!r.any) {
            return Scaffold(
              appBar: AppBar(title: const Text('Brak dostępu')),
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Text('Konto ${widget.user.email} nie jest kontem administratora ani obsługi.\n\n'
                      'Właściciel dodaje konto obsługi w panelu: Konto → Obsługa.'),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => fa.signOut(), child: const Text('Wyloguj')),
                  TextButton(onPressed: () => setState(() => fut = loadRole(widget.user)), child: const Text('Sprawdź ponownie')),
                ]),
              ),
            );
          }
          return Home(user: widget.user, role: r);
        },
      );
}

class Home extends StatelessWidget {
  final User user;
  final Role role;
  const Home({super.key, required this.user, required this.role});

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, Widget)>[
      ('Skaner', ScanPage(user: user, role: role)),
      if (role.admin) ('Dziś', const TodayPage()),
      ('Zamówienia', const OrdersPage()),
      if (role.admin) ('Klienci', const ClientsPage()),
      if (role.admin) ('Rabaty', const DiscountsPage()),
      if (role.admin) ('Strona', const SiteMenuPage()),
      if (role.admin) ('Obsługa', const StaffPage()),
      if (role.admin) ('Raport', const ReportPage()),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(role.admin ? 'Admin' : 'Obsługa'),
          actions: [
            IconButton(tooltip: 'Wyloguj', icon: const Icon(Icons.logout), onPressed: () => fa.signOut()),
          ],
          bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: t.$1)]),
        ),
        body: TabBarView(
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final t in tabs) t.$2],
        ),
      ),
    );
  }
}

/// Dziennik zdarzeń (tak samo jak na stronie: kto, kiedy, komu).
Map<String, dynamic> logData(String type, User by, String custUid, String custName, String detail) => {
      'type': type,
      'byUid': by.uid,
      'byName': by.displayName ?? by.email ?? '',
      'customerUid': custUid,
      'customerName': custName,
      'detail': detail,
      'at': FieldValue.serverTimestamp(),
    };
