import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../l10n/l10n_context.dart';
import 'smooth_image.dart';

class YoutubeVideoPlayer extends StatefulWidget {
  const YoutubeVideoPlayer({
    super.key,
    required this.videoId,
    this.active = true,
  });

  final String videoId;
  final bool active;

  @override
  State<YoutubeVideoPlayer> createState() => _YoutubeVideoPlayerState();
}

class _YoutubeVideoPlayerState extends State<YoutubeVideoPlayer> {
  YoutubePlayerController? _controller;

  @override
  void didUpdateWidget(covariant YoutubeVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId || !widget.active) {
      _controller?.close();
      _controller = null;
    }
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  void _play() {
    if (!widget.active) return;
    setState(() {
      _controller = YoutubePlayerController.fromVideoId(
        videoId: widget.videoId,
        autoPlay: true,
        params: const YoutubePlayerParams(showFullscreenButton: true),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller != null) {
      return YoutubePlayer(key: ObjectKey(controller), controller: controller);
    }
    return Semantics(
      button: true,
      label: context.t('common:play'),
      child: InkWell(
        onTap: widget.active ? _play : null,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SmoothImage(
                url: 'https://i.ytimg.com/vi/${widget.videoId}/hqdefault.jpg',
              ),
              Container(color: Colors.black26),
              const Center(
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedPlay,
                  size: 42,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
