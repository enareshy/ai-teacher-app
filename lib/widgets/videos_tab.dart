import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/catalogue.dart';
import '../offline/net_status.dart';
import '../screens/in_app_web_screen.dart';
import 'class_cards.dart';
import 'lesson_player.dart';

/// Hand-picked YouTube videos for the chapter, played inside the app with
/// YouTube's own player. Add videos in assets/data/videos.json.
class VideosTab extends StatefulWidget {
  const VideosTab({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<VideosTab> createState() => _VideosTabState();
}

class _VideosTabState extends State<VideosTab> {
  YoutubePlayerController? _controller;
  String? _playing;

  void _play(VideoItem v) {
    if (_controller == null) {
      setState(() {
        _controller = YoutubePlayerController.fromVideoId(
          videoId: v.youtubeId,
          autoPlay: true,
          params: const YoutubePlayerParams(showFullscreenButton: true, strictRelatedVideos: true),
        );
        _playing = v.youtubeId;
      });
    } else {
      _controller!.loadVideoById(videoId: v.youtubeId);
      setState(() => _playing = v.youtubeId);
    }
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  Uri get _searchUri {
    final r = widget.chapterRef;
    final q = r.curriculum == Curriculum.us
        ? 'Grade ${r.classNo} ${r.subject.name} ${r.chapter.title}'
        : 'NCERT Class ${r.classNo} ${r.subject.name} ${r.chapter.title}';
    return Uri.https('m.youtube.com', '/results', {'search_query': q});
  }

  @override
  Widget build(BuildContext context) {
    final videos = context.read<Catalogue>().videos[widget.chapterRef.chapter.id] ?? const [];
    final t = Theme.of(context);
    final online = context.watch<NetStatus>().online;
    if (!online) {
      // Videos stream from YouTube and can't be saved; teach the notes aloud instead.
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: ListTile(
              leading: Icon(Icons.cloud_off_outlined),
              title: Text('Videos need the internet'),
              subtitle: Text('YouTube does not allow saving videos. Listen to your teacher\'s lesson instead.'),
            ),
          ),
          const SizedBox(height: 8),
          StartClassCard(chapterRef: widget.chapterRef),
          LessonPlayer(chapterRef: widget.chapterRef),
        ],
      );
    }
    if (videos.isEmpty && !kIsWeb && WebViewPlatform.instance != null) {
      // No hand-picked videos yet: show YouTube's own results for this chapter
      // right here, so every chapter has videos to watch inside the app.
      return Column(
        children: [
          ListTile(
            dense: true,
            leading: const Icon(Icons.video_library_outlined),
            title: const Text('Videos from YouTube for this chapter'),
            subtitle: const Text('Tap a video to watch it here.'),
            trailing: TextButton(
              onPressed: () => openClass(context, widget.chapterRef),
              child: const Text('Start class'),
            ),
          ),
          Expanded(child: _YoutubeResults(url: _searchUri)),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_controller != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: YoutubePlayer(controller: _controller!, aspectRatio: 16 / 9),
          ),
        if (videos.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.video_library_outlined),
              title: Text('No hand-picked videos for this chapter yet'),
              subtitle: Text('You can look for videos on YouTube below.'),
            ),
          ),
        for (final v in videos)
          if (kIsWeb)
            Card(
              child: ListTile(
                leading: const Icon(Icons.play_circle_outline, size: 36),
                title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: const Text('Plays inside the Android app'),
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('This web demo can\'t play videos. They play inside the Android app.'))),
              ),
            )
          else
          Card(
            child: ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  'https://i.ytimg.com/vi/${v.youtubeId}/mqdefault.jpg',
                  width: 96,
                  height: 54,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                      width: 96, height: 54, child: Icon(Icons.play_circle_outline)),
                ),
              ),
              title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: v.channel != null ? Text(v.channel!) : null,
              selected: _playing == v.youtubeId,
              onTap: () => _play(v),
            ),
          ),
        const SizedBox(height: 8),
        if (!kIsWeb)
          OutlinedButton.icon(
            icon: const Icon(Icons.search),
            label: const Text('Find more videos'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => InAppWebScreen(
                title: 'Videos: ${widget.chapterRef.chapter.title}',
                url: _searchUri,
                allowedHosts: const ['youtube.com', 'youtu.be', 'google.com'],
              ),
            )),
          ),
        const SizedBox(height: 16),
        StartClassCard(chapterRef: widget.chapterRef),
        LessonPlayer(chapterRef: widget.chapterRef),
        const SizedBox(height: 8),
        Text('Videos are made by other creators and play from YouTube.',
            style: t.textTheme.bodySmall, textAlign: TextAlign.center),
      ],
    );
  }
}

/// YouTube's search results for a chapter, shown inside the tab. Only YouTube
/// (and Google's consent pages) can open, so adverts and outside links do nothing.
class _YoutubeResults extends StatefulWidget {
  const _YoutubeResults({required this.url});
  final Uri url;

  @override
  State<_YoutubeResults> createState() => _YoutubeResultsState();
}

class _YoutubeResultsState extends State<_YoutubeResults> {
  late final WebViewController _web;
  bool _failed = false;
  int _progress = 0;

  static const _hosts = ['youtube.com', 'youtu.be', 'google.com', 'ytimg.com'];

  bool _allowed(Uri u) =>
      u.scheme == 'about' ||
      (u.scheme == 'https' && _hosts.any((h) => u.host == h || u.host.endsWith('.$h')));

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => mounted ? setState(() => _progress = p) : null,
        onPageStarted: (_) => mounted ? setState(() => _failed = false) : null,
        onWebResourceError: (e) {
          if ((e.isForMainFrame ?? true) && mounted) setState(() => _failed = true);
        },
        onNavigationRequest: (r) =>
            _allowed(Uri.parse(r.url)) ? NavigationDecision.navigate : NavigationDecision.prevent,
      ))
      ..loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wifi_off, size: 48),
          const SizedBox(height: 12),
          const Text('YouTube could not load. Check the internet connection.'),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _web.reload, child: const Text('Try again')),
        ]),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _web.canGoBack()) {
          await _web.goBack();
        } else {
          nav.pop();
        }
      },
      child: Stack(children: [
        WebViewWidget(controller: _web),
        if (_progress < 100) LinearProgressIndicator(value: _progress / 100),
      ]),
    );
  }
}
