import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/catalogue.dart';
import '../services/progress_service.dart';
import '../widgets/videos_tab.dart';
import '../widgets/windows_video_player.dart';

/// The Windows app plays videos in Edge WebView2; elsewhere YouTube's own player package.
bool get _onWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// Plays one of the chapter's picked videos in YouTube's own player, inside
/// the app, with the chapter's other videos underneath (or beside it on a
/// wide screen). Only the picked videos can play here: taps on YouTube's own
/// links or suggestions inside the player do nothing.
class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key, required this.videos, required this.start, required this.chapterRef});
  final List<VideoItem> videos;
  final int start;
  final ChapterRef chapterRef;

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  YoutubePlayerController? _player;
  late final Set<String> _picked = {for (final v in widget.videos) v.youtubeId};
  late int _index = widget.start;

  VideoItem get _video => widget.videos[_index];

  /// A video counts as watched once it has been on screen this long.
  static const watchedAfter = Duration(seconds: 30);
  Timer? _watchTimer;

  void _startWatchTimer() {
    _watchTimer?.cancel();
    final id = _video.youtubeId;
    _watchTimer = Timer(watchedAfter, () {
      if (mounted) context.read<ProgressService>().recordVideo(widget.chapterRef.chapter.id, id);
    });
  }

  @override
  void initState() {
    super.initState();
    _startWatchTimer();
    if (_onWindows) return;
    final player = _player = YoutubePlayerController.fromVideoId(
      videoId: _video.youtubeId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        // youtube-nocookie.com: YouTube keeps no viewing history for the student.
        privacyEnhancedMode: true,
        // Suggestions at the end come only from the same channel.
        strictRelatedVideos: true,
        showVideoAnnotations: false,
        showFullscreenButton: true,
      ),
    );
    // Keep everything inside the app. A tap on the YouTube logo, the title or
    // a suggestion would normally open YouTube; here it plays only if it is
    // one of this chapter's picked videos, and otherwise does nothing.
    player.webViewController.setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (request) {
        final id = Uri.tryParse(request.url)?.queryParameters['v'];
        if (id != null && _picked.contains(id)) _select(widget.videos.indexWhere((v) => v.youtubeId == id));
        return NavigationDecision.prevent;
      },
    ));
  }

  void _select(int i) {
    if (i < 0 || i == _index) return;
    setState(() => _index = i);
    _startWatchTimer();
    _player?.loadVideoById(videoId: _video.youtubeId);
  }

  @override
  void dispose() {
    _watchTimer?.cancel();
    _player?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final player = ClipRRect(
      borderRadius: BorderRadius.circular(wide ? 16 : 0),
      child: _onWindows
          ? WindowsVideoPlayer(
              videoId: _video.youtubeId,
              picked: _picked,
              onPick: (id) => _select(widget.videos.indexWhere((v) => v.youtubeId == id)),
            )
          : YoutubePlayer(controller: _player!, aspectRatio: 16 / 9),
    );
    final about = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_video.title, style: t.textTheme.titleMedium),
        if (_video.channel != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_video.channel!, style: t.textTheme.bodySmall),
          ),
      ]),
    );
    final others = [
      for (var i = 0; i < widget.videos.length; i++)
        if (i != _index) _UpNext(video: widget.videos[i], onTap: () => _select(i)),
    ];
    final otherHeading = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text('More videos for this chapter', style: t.textTheme.labelLarge),
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.chapterRef.chapter.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: wide
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [player, about]),
                      ),
                    ),
                    if (others.isNotEmpty) ...[
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 340,
                        child: ListView(children: [otherHeading, ...others]),
                      ),
                    ],
                  ]),
                )
              : ListView(children: [
                  player,
                  about,
                  if (others.isNotEmpty) otherHeading,
                  ...others,
                  const SizedBox(height: 16),
                ]),
        ),
      ),
    );
  }
}

/// A smaller tile for the other videos: picture on the left, title beside it.
class _UpNext extends StatelessWidget {
  const _UpNext({required this.video, required this.onTap});
  final VideoItem video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 136, child: AspectRatio(aspectRatio: 16 / 9, child: VideoThumb(youtubeId: video.youtubeId))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(video.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: t.textTheme.bodyMedium),
              if (video.channel != null)
                Text(video.channel!, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }
}
