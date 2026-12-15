import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/catalogue.dart';
import '../offline/net_status.dart';
import '../screens/video_screen.dart';
import '../services/teacher_api.dart';
import 'class_cards.dart';
import 'lesson_player.dart';

/// The chapter's picked YouTube videos as clean tiles: a picture and a title.
/// Tapping a tile opens the video in the app's own player. Nothing else is on
/// the page. Videos come from assets/data/videos.json, then from the teacher
/// server's list for the chapter.
class VideosTab extends StatefulWidget {
  const VideosTab({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<VideosTab> createState() => _VideosTabState();
}

class _VideosTabState extends State<VideosTab> {
  Future<List<VideoItem>>? _fromServer;

  @override
  Widget build(BuildContext context) {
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
    final bundled = context.read<Catalogue>().videos[widget.chapterRef.chapter.id] ?? const [];
    if (bundled.isNotEmpty) return VideoTiles(videos: bundled, chapterRef: widget.chapterRef);
    _fromServer ??= context.read<TeacherApi>().videos(widget.chapterRef);
    return FutureBuilder<List<VideoItem>>(
      future: _fromServer,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data ?? const <VideoItem>[];
        if (list.isEmpty) return _ComingSoon(chapterRef: widget.chapterRef);
        return VideoTiles(videos: list, chapterRef: widget.chapterRef);
      },
    );
  }
}

/// A grid of video tiles: one column on a phone, more on a tablet or laptop.
class VideoTiles extends StatelessWidget {
  const VideoTiles({super.key, required this.videos, required this.chapterRef});
  final List<VideoItem> videos;
  final ChapterRef chapterRef;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      const gap = 16.0;
      final width = box.maxWidth - 2 * gap;
      final cols = (width / 320).floor().clamp(1, 4);
      final tileW = (width - gap * (cols - 1)) / cols;
      return GridView.builder(
        padding: const EdgeInsets.all(gap),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
          mainAxisExtent: tileW * 9 / 16 + 84,
        ),
        itemCount: videos.length,
        itemBuilder: (context, i) => VideoTile(
          video: videos[i],
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => VideoScreen(videos: videos, start: i, chapterRef: chapterRef),
          )),
        ),
      );
    });
  }
}

/// One video: its picture with a play mark, the title and the channel.
class VideoTile extends StatelessWidget {
  const VideoTile({super.key, required this.video, required this.onTap, this.playing = false});
  final VideoItem video;
  final VoidCallback onTap;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: playing ? BorderSide(color: t.colorScheme.primary, width: 2) : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                VideoThumb(youtubeId: video.youtubeId),
                Center(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(playing ? Icons.equalizer : Icons.play_arrow_rounded,
                          color: Colors.white, size: 32),
                    ),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.titleSmall),
                    if (video.channel != null) ...[
                      const SizedBox(height: 2),
                      Text(video.channel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// YouTube's own picture for a video.
class VideoThumb extends StatelessWidget {
  const VideoThumb({super.key, required this.youtubeId});
  final String youtubeId;

  @override
  Widget build(BuildContext context) => Image.network(
        'https://i.ytimg.com/vi/$youtubeId/mqdefault.jpg',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.ondemand_video_outlined, size: 40),
        ),
      );
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.video_library_outlined, size: 48),
            const SizedBox(height: 12),
            Text(
                AppConfig.backendConfigured
                    ? 'Videos for this chapter are coming soon'
                    : 'Videos for this chapter are picked by the AI teacher, which isn\'t set up in this '
                        'test app yet. Videos are ready for Class 10 Maths chapters 1, 4, 5 and 8, and '
                        'Class 8 Science chapters 2, 4, 7 and 10.',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.co_present_outlined),
              label: const Text('Start class instead'),
              onPressed: () => openClass(context, chapterRef),
            ),
          ]),
        ),
      );
}
