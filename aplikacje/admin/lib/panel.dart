import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'core.dart';

/// Pełny panel administratora ze strony (wszystkie funkcje: produkty, alergeny, rangi, kody, raporty…).
class FullPanelPage extends StatefulWidget {
  const FullPanelPage({super.key});
  @override
  State<FullPanelPage> createState() => _FullPanelPageState();
}

class _FullPanelPageState extends State<FullPanelPage> with AutomaticKeepAliveClientMixin {
  late final WebViewController c;
  int progress = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onProgress: (p) {
        if (mounted) setState(() => progress = p);
      }))
      ..loadRequest(Uri.parse('$kSite/#konto'));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(children: [
      Container(
        color: const Color(0xFFFFF1C2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(children: [
          const Expanded(
            child: Text('Zaloguj się tu e-mailem i hasłem (Google w tym widoku nie działa).', style: TextStyle(fontSize: 12)),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: () => c.reload()),
        ]),
      ),
      if (progress < 100) LinearProgressIndicator(value: progress / 100),
      Expanded(child: WebViewWidget(controller: c)),
    ]);
  }
}
