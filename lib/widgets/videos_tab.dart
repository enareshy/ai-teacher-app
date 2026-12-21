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
  List<VideoItem> _picked = const [];
  final _search = TextEditingController();
  String? _words;
  Future<VideoSearch>? _results;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _find(String text) {
    final words = text.trim();
    setState(() {
      if (words.isEmpty) {
        _words = null;
        _results = null;
      } else {
        _words = words;
        _results = context.read<TeacherApi>().searchVideos(widget.chapterRef, words);
      }
    });
  }

  void _clear() {
    _search.clear();
    _find('');
  }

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: _find,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search videos about ${widget.chapterRef.chapter.title}',
              border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(28))),
              isDense: true,
              suffixIcon: _words == null
                  ? null
                  : IconButton(tooltip: 'Back to picked videos', icon: const Icon(Icons.close), onPressed: _clear),
            ),
          ),
        ),
        Expanded(child: _words == null ? _pickedView() : _searchView()),
      ],
    );
  }

  Widget _pickedView() {
    final bundled = context.read<Catalogue>().videos[widget.chapterRef.chapter.id] ?? const [];
    if (bundled.isNotEmpty) {
      _picked = bundled;
      return VideoTiles(videos: bundled, chapterRef: widget.chapterRef);
    }
    _fromServer ??= context.read<TeacherApi>().videos(widget.chapterRef);
    return FutureBuilder<List<VideoItem>>(
      future: _fromServer,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data ?? const <VideoItem>[];
        _picked = list;
        if (list.isEmpty) return _ComingSoon(chapterRef: widget.chapterRef);
        return VideoTiles(videos: list, chapterRef: widget.chapterRef);
      },
    );
  }

  /// Picked lessons that match the typed words: this chapter's first, then the
  /// rest of the same class and subject, so a search never comes back empty-handed
  /// when the app already has a fitting lesson.
  List<VideoItem> _matchingPicked(String typed) {
    final words = {
      for (final w in typed.toLowerCase().split(RegExp(r'\s+'))) if (w.length > 2) w,
    };
    if (words.isEmpty) return const [];
    bool fits(VideoItem v) => words.every(v.title.toLowerCase().contains);
    final cat = context.read<Catalogue>();
    final r = widget.chapterRef;
    final out = <VideoItem>[for (final v in _picked) if (fits(v)) v];
    final seen = {for (final v in out) v.youtubeId};
    for (final c in cat.classesFor(r.curriculum)) {
      if (c.number != r.classNo) continue;
      for (final s in c.subjects) {
        if (s.name != r.subject.name) continue;
        for (final b in s.books) {
          for (final ch in b.chapters) {
            for (final v in cat.videos[ch.id] ?? const <VideoItem>[]) {
              if (out.length >= 24) return out;
              if (fits(v) && seen.add(v.youtubeId)) out.add(v);
            }
          }
        }
      }
    }
    return out;
  }

  Widget _searchView() {
    return FutureBuilder<VideoSearch>(
      future: _results,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final found = snap.data ?? const VideoSearch([], reason: VideoSearchReason.error);
        if (found.videos.isNotEmpty) {
          return VideoTiles(videos: found.videos, chapterRef: widget.chapterRef);
        }
        // Nothing from YouTube: look through the lessons already picked for this
        // chapter and the rest of its class and subject instead.
        final local = _matchingPicked(_words!);
        final note = switch (found.reason) {
          VideoSearchReason.noServer => local.isEmpty
              ? 'No lessons in the app match "${_words!}" yet. Searching all of YouTube isn\'t switched on '
                  'in this test app.'
              : 'Lessons already in the app that match "${_words!}":',
          VideoSearchReason.noKey => 'Video search isn\'t switched on yet.',
          VideoSearchReason.busy => 'Video search has had a lot of use today. Please try again tomorrow.',
          VideoSearchReason.error => 'Search didn\'t work just now. Check the internet and try again.',
          null => 'No videos found for "${_words!}".',
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              local.isEmpty || found.reason == VideoSearchReason.noServer
                  ? note
                  : '$note These lessons already in the app match your words.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (local.isNotEmpty)
            Expanded(child: VideoTiles(videos: local, chapterRef: widget.chapterRef))
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back to picked videos'),
                  onPressed: _clear,
                ),
              ),
            ),
        ]);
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
    final notes = context.read<Catalogue>().notes[chapterRef.chapter.id];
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
          idea: notes == null || videos[i].idea == null || videos[i].idea! >= notes.ideas.length
              ? null
              : notes.label(videos[i].idea!),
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
  const VideoTile({super.key, required this.video, required this.onTap, this.playing = false, this.idea});
  final VideoItem video;

  /// The chapter idea this video explains, shown on its picture.
  final String? idea;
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
                if (idea != null)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    right: 56,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xCC000000),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          child: Text('Explains: $idea',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                      ),
                    ),
                  ),
                if (video.minutes != null)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Text('${video.minutes} min',
                            style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                    ),
                  ),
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
                        'test app yet. You can still search above for this chapter\'s topic.',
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
