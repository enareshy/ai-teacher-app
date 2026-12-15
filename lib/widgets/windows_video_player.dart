import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_windows/webview_windows.dart';

/// YouTube's player for the Windows app. The Android and web player can't run
/// on Windows, so this shows the same privacy-enhanced YouTube player
/// (youtube-nocookie.com) in Microsoft Edge WebView2, which comes with
/// Windows 10 and 11.
///
/// The player page is served from a made-up local address so that YouTube
/// sees a proper site and agrees to play. Pop-ups are blocked, and if
/// anything tries to leave the player page, the page is put back; a picked
/// video of this chapter is played instead when that is where it was going.
class WindowsVideoPlayer extends StatefulWidget {
  const WindowsVideoPlayer({
    super.key,
    required this.videoId,
    required this.picked,
    required this.onPick,
  });

  final String videoId;
  final Set<String> picked;
  final ValueChanged<String> onPick;

  @override
  State<WindowsVideoPlayer> createState() => _WindowsVideoPlayerState();
}

const _host = 'player.ai-teacher.example';

const _page = '''<!DOCTYPE html>
<html><head><meta charset="utf-8">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
iframe{position:absolute;inset:0;width:100%;height:100%;border:0}</style></head>
<body><iframe id="p" allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
referrerpolicy="strict-origin-when-cross-origin" allowfullscreen></iframe>
<script>
var id = new URLSearchParams(location.search).get('v') || '';
if (/^[A-Za-z0-9_-]{6,20}\$/.test(id)) {
  document.getElementById('p').src = 'https://www.youtube-nocookie.com/embed/' + id +
    '?autoplay=1&rel=0&iv_load_policy=3&playsinline=1&origin=' + encodeURIComponent(location.origin);
}
</script></body></html>''';

class _WindowsVideoPlayerState extends State<WindowsVideoPlayer> {
  final _web = WebviewController();
  StreamSubscription<String>? _urls;
  bool _ready = false;
  String? _problem;

  String _pageFor(String id) =>
      'https://$_host/player.html?v=${Uri.encodeQueryComponent(id)}';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        throw Exception('no WebView2');
      }
      final dir = Directory(
        '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}player',
      );
      await dir.create(recursive: true);
      await File('${dir.path}${Platform.pathSeparator}player.html')
          .writeAsString(_page);
      await _web.initialize();
      await _web.setBackgroundColor(Colors.black);
      await _web.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await _web.addVirtualHostNameMapping(
        _host,
        dir.path,
        WebviewHostResourceAccessKind.allow,
      );
      _urls = _web.url.listen(_onUrl);
      await _web.loadUrl(_pageFor(widget.videoId));
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _problem =
              'Videos need Microsoft Edge WebView2, which comes with Windows 10 and 11. '
              'Please install it from Microsoft, then open this video again.',
        );
      }
    }
  }

  void _onUrl(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host == _host || url == 'about:blank') return;
    // Something tried to leave the player: stay in the app.
    final id = u.queryParameters['v'];
    if (id != null && widget.picked.contains(id) && id != widget.videoId) {
      widget.onPick(id);
    } else {
      _web.loadUrl(_pageFor(widget.videoId));
    }
  }

  @override
  void didUpdateWidget(WindowsVideoPlayer old) {
    super.didUpdateWidget(old);
    if (old.videoId != widget.videoId && _ready) {
      _web.loadUrl(_pageFor(widget.videoId));
    }
  }

  @override
  void dispose() {
    _urls?.cancel();
    _web.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Colors.black,
        child: _problem != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _problem!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              )
            : _ready
            ? Webview(_web)
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
