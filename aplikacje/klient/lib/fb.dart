// Firebase: ta sama baza co strona wloskarobota.eu (kopia wspólna dla obu aplikacji).
import 'package:app_links/app_links.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core.dart';

const fbOptions = FirebaseOptions(
  apiKey: 'AIzaSyDoqjW1vcVdcDh_zEhrI3s6jLxINedh8G0',
  appId: '1:304699522128:web:eb35d88706ef3a6f6a6555',
  messagingSenderId: '304699522128',
  projectId: 'wloskarobota-4c044',
  storageBucket: 'wloskarobota-4c044.firebasestorage.app',
  authDomain: 'wloskarobota-4c044.firebaseapp.com',
);

bool fbReady = false;
String fbError = '';

Future<void> initFirebase() async {
  try {
    await Firebase.initializeApp(options: fbOptions);
    fbReady = true;
  } catch (e) {
    fbError = '$e';
  }
}

FirebaseFirestore get fs => FirebaseFirestore.instance;
FirebaseAuth get fa => FirebaseAuth.instance;

/// Logowanie Google przez stronę wloskarobota.eu (ten sam przycisk Google co na stronie).
/// Strona po zalogowaniu wraca do aplikacji adresem  <schemat>://login?t=<token>.
Future<void> startGoogleLogin(String app) => openUrl('$kSite/app-login.html?app=$app');

void listenGoogleLogin(String scheme, void Function(String msg, bool ok) onResult) {
  final links = AppLinks();
  Future<void> handle(Uri? u) async {
    if (u == null || u.scheme != scheme || u.host != 'login') return;
    final t = u.queryParameters['t'];
    if (t == null || t.isEmpty) return;
    try {
      await fa.signInWithCredential(GoogleAuthProvider.credential(idToken: t));
      onResult('Zalogowano przez Google.', true);
    } catch (e) {
      onResult(authError(e), false);
    }
  }

  links.getInitialLink().then(handle).catchError((_) {});
  links.uriLinkStream.listen(handle, onError: (_) {});
}

Timestamp welcomeExpiry() {
  final n = DateTime.now();
  var d = DateTime(n.year, n.month + 1, n.day, 23, 59, 59);
  if (d.day != n.day) d = DateTime(n.year, n.month + 1, 0, 23, 59, 59);
  return Timestamp.fromDate(d);
}

/// Profil klienta + kod powitalny -5 zł (tak samo jak na stronie) i karta lojalnościowa.
Future<void> ensureAccount(User u) async {
  final uref = fs.collection('users').doc(u.uid);
  final snap = await uref.get();
  if (!snap.exists) {
    final profile = {'email': u.email ?? '', 'name': u.displayName ?? '', 'createdAt': FieldValue.serverTimestamp()};
    try {
      final b = fs.batch();
      b.set(uref, profile);
      b.set(fs.collection('coupons').doc('welcome_${u.uid}'), {
        'uid': u.uid,
        'userEmail': u.email ?? '',
        'code': 'WITAJ5-${u.uid.substring(0, 6).toUpperCase()}',
        'description': '-5 zł na zamówienie (kod powitalny)',
        'expiresAt': welcomeExpiry(),
        'used': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await b.commit();
    } catch (_) {
      final again = await uref.get();
      if (!again.exists) await uref.set(profile);
    }
  }
  final lref = fs.collection('loyalty').doc(u.uid);
  final ls = await lref.get();
  if (!ls.exists) {
    await lref.set({
      'email': (u.email ?? '').toLowerCase(),
      'name': u.displayName ?? '',
      'stamps': 0,
      'total': 0,
      'rewards': 0,
      'lastStampAt': null,
      'lastRewardAt': null,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

int tsMs(dynamic t) => t is Timestamp ? t.millisecondsSinceEpoch : 0;
