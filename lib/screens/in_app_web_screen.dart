import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Shows a web page inside the app, never in an outside browser.
/// Only the hosts in [allowedHosts] (and their subdomains) can be opened, so a
/// tap on an advert or an outside link does nothing.
class InAppWebScreen extends StatefulWidget {
  const InAppWebScreen({
    super.key,
    required this.title,
    required this.url,
    required this.allowedHosts,
  });

  final String title;
  final Uri url;
  final List<String> allowedHosts;

  @override
  State<InAppWebScreen> createState() => _InAppWebScreenState();
}

class _InAppWebScreenState extends State<InAppWebScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _failed = false;

  bool _allowed(Uri u) =>
      (u.scheme == 'https' || u.scheme == 'about') &&
      (u.scheme == 'about' ||
          widget.allowedHosts.any((h) => u.host == h || u.host.endsWith('.$h')));

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => setState(() => _progress = p),
        onPageStarted: (_) => setState(() => _failed = false),
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) setState(() => _failed = true);
        },
        onNavigationRequest: (r) => _allowed(Uri.parse(r.url))
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ))
      ..loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else {
          nav.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(value: _progress / 100),
                )
              : null,
        ),
        body: _failed
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.wifi_off, size: 48),
                  const SizedBox(height: 12),
                  const Text('This page could not load. Check the internet connection.'),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _controller.reload, child: const Text('Try again')),
                ]),
              )
            : WebViewWidget(controller: _controller),
      ),
    );
  }
}
