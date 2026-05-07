import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class VideoItem {
  final String title;
  final String url; // YouTube URL

  const VideoItem({required this.title, required this.url});
}

class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key});

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  // THEME
  static const Color _brandRed = Color(0xFFE74C3C);
  static const Color _surface = Color(0xFFF7F7FA);

  // 👉 अपनी लिस्ट यहाँ रखो (language की ज़रूरत नहीं)
  final List<VideoItem> _videos = const [
    VideoItem(title: 'How to play', url: 'https://youtu.be/ZhyTNzTWRU8'),
    // चाहो तो और वीडियो जोड़ दो
    // VideoItem(title: 'English Video Sample', url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
  ];

  late final List<YoutubePlayerController> _controllers;

  @override
  void initState() {
    super.initState();

    _controllers = _videos.map((v) {
      final id = YoutubePlayer.convertUrlToId(v.url);
      return YoutubePlayerController(
        initialVideoId: id ?? '',
        flags: YoutubePlayerFlags(
          autoPlay: true, // screen खुलते ही play
          mute: false,
          controlsVisibleAtStart: true,
          disableDragSeek: false,
          enableCaption: false,
          forceHD: false,
        ),
      );
    }).toList();
  }

  @override
  void deactivate() {
    // किसी दूसरे पेज पर जाने पर भी pause कर दें
    for (final c in _controllers) {
      if (c.value.isPlaying) c.pause();
    }
    super.deactivate();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.pause();
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _onWillPop() async {
    for (final c in _controllers) {
      if (c.value.isPlaying) c.pause();
    }
    return true; // पेज pop होने देगा
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: _surface,
        appBar: AppBar(
          backgroundColor: _surface,
          elevation: 0,
          leadingWidth: 52,
          leading: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: InkWell(
              onTap: () async {
                await _onWillPop();
                if (mounted) Navigator.pop(context);
              },
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: _brandRed,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          title: Text(
            'How To Play',
            style: GoogleFonts.poppins(
              color: Colors.black87,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          centerTitle: false,
        ),
        body: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: _videos.length,
          separatorBuilder: (_, __) => const SizedBox(height: 16),
          itemBuilder: (context, i) {
            final v = _videos[i];
            final ctrl = _controllers[i];
            return _VideoCard(title: v.title, url: v.url, controller: ctrl);
          },
        ),
      ),
    );
  }
}

/* ---------- Pretty player card ---------- */

class _VideoCard extends StatelessWidget {
  final String title;
  final String url;
  final YoutubePlayerController controller;

  const _VideoCard({
    required this.title,
    required this.url,
    required this.controller,
  });

  static const Color _brandRed = Color(0xFFE74C3C);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
        border: Border.all(color: const Color(0xFFECEFF3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _brandRed.withOpacity(.95),
                  _brandRed.withOpacity(.80),
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.play_circle_fill_rounded, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Open in YouTube',
                  icon: const Icon(
                    Icons.open_in_new_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () async {
                    final uri = Uri.parse(url);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                ),
              ],
            ),
          ),

          // Player
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(14),
            ),
            child: YoutubePlayer(
              controller: controller,
              showVideoProgressIndicator: true,
              progressIndicatorColor: _brandRed,
              progressColors: const ProgressBarColors(
                playedColor: _brandRed,
                handleColor: _brandRed,
              ),
              onReady: () {
                // controller.play(); // flags.autoPlay true है
              },
            ),
          ),
        ],
      ),
    );
  }
}
