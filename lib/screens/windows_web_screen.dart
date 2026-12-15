import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_windows/webview_windows.dart';

/// Shows one web page inside the Windows app in Microsoft Edge WebView2, for
/// example a chapter PDF in Edge's own PDF reader when the app's reader can't
/// show it. Pop-ups open in the same view, so nothing leaves the app.
class WindowsWebScreen extends StatefulWidget {
  const WindowsWebScreen({super.key, required this.url, required this.title});
  final String url;
  final String title;

  @override
  State<WindowsWebScreen> createState() => _WindowsWebScreenState();
}

class _WindowsWebScreenState extends State<WindowsWebScreen> {
  final _web = WebviewController();
  bool _ready = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) throw Exception('no WebView2');
      await _web.initialize();
      await _web.setPopupWindowPolicy(WebviewPopupWindowPolicy.sameWindow);
      await _web.loadUrl(widget.url);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(() => _problem = 'This needs Microsoft Edge WebView2, which comes with Windows 10 and 11. '
            'Please install it from Microsoft and try again.');
      }
    }
  }

  @override
  void dispose() {
    _web.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: _problem != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_problem!, textAlign: TextAlign.center)))
          : _ready
              ? Webview(_web)
              : const Center(child: CircularProgressIndicator()),
    );
  }
}
