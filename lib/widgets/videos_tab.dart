import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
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
