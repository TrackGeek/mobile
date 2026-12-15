import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/l10n_context.dart';
import '../../models/chat.dart';
import '../../models/gallery_item.dart';
import '../../pages/media_gallery_page.dart';
import '../media/smooth_image.dart';

const chatStickerAsset = 'assets/images/logo.png';

String chatMessagePreview(BuildContext context, ChatMessage message) =>
    chatMessagePreviewText(message, context.t);

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isOwn,
    required this.isRead,
    this.onLongPress,
  });

  final ChatMessage message;
  final bool isOwn;
  final bool isRead;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sticker =
        message.type == ChatMessageType.sticker && !message.isDeleted;
    final image = message.type == ChatMessageType.image && !message.isDeleted;
    final bare = sticker || image;
    final background = bare
        ? Colors.transparent
        : isOwn
        ? scheme.primary
        : scheme.surfaceContainerHighest;
    final foreground = isOwn && !bare ? scheme.onPrimary : scheme.onSurface;
    final meta = foreground.withValues(alpha: 0.7);
    final locale = Intl.canonicalizedLocale(L10nScope.of(context).language);
    final time = DateFormat.Hm(locale).format(message.createdAt);

    final Widget body;
    if (message.isDeleted) {
      body = Text(
        chatMessagePreview(context, message),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontStyle: FontStyle.italic,
          color: meta,
        ),
      );
    } else if (sticker) {
      body = Semantics(
        label: context.t('chat:stickerAlt'),
        image: true,
        child: Image.asset(chatStickerAsset, width: 96, height: 96),
      );
    } else if (image) {
      body = _ChatImage(message: message);
    } else {
      body = Text(
        message.content ?? '',
        style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
      );
    }

    final status = !isOwn || message.isDeleted
        ? null
        : message.pending
        ? Icon(Icons.schedule, size: 14, color: meta)
        : Semantics(
            label: context.t(isRead ? 'chat:read' : 'chat:sent'),
            child: Icon(
              isRead ? Icons.done_all : Icons.done,
              size: 15,
              color: isRead
                  ? (bare ? scheme.primary : Colors.lightBlueAccent)
                  : meta,
            ),
          );

    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: bare
                ? EdgeInsets.zero
                : const EdgeInsets.fromLTRB(12, 8, 10, 6),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isOwn ? 18 : 4),
                bottomRight: Radius.circular(isOwn ? 4 : 18),
              ),
            ),
            child: Column(
              crossAxisAlignment: isOwn
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                body,
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      time,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: bare ? scheme.onSurfaceVariant : meta,
                      ),
                    ),
                    if (status != null) ...[const SizedBox(width: 4), status],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatImage extends StatelessWidget {
  const _ChatImage({required this.message});

  static const _maxWidth = 240.0;
  static const _maxHeight = 280.0;

  final ChatMessage message;

  void _open(BuildContext context, String url) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/gallery'),
        builder: (_) => MediaGalleryPage(
          title: '',
          items: [GalleryItem(url: url)],
          externalVideo: false,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = (message.imageWidth ?? _maxWidth).toDouble();
    final height = (message.imageHeight ?? _maxWidth).toDouble();
    final scale = [
      1.0,
      _maxWidth / width,
      _maxHeight / height,
    ].reduce((a, b) => a < b ? a : b);
    final size = Size(width * scale, height * scale);
    final bytes = message.localBytes;
    final url = message.content;

    final Widget picture;
    if (bytes != null) {
      picture = Image.memory(
        bytes,
        width: size.width,
        height: size.height,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else if (url != null) {
      picture = SmoothImage(url: url, width: size.width, height: size.height);
    } else {
      picture = SizedBox.fromSize(size: size);
    }

    return Semantics(
      label: context.t('chat:imageAlt'),
      image: true,
      button: url != null && !message.pending,
      child: GestureDetector(
        onTap: url == null || message.pending
            ? null
            : () => _open(context, url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Stack(
              alignment: Alignment.center,
              children: [
                picture,
                if (message.pending)
                  Positioned.fill(
                    child: ColoredBox(
                      color: scheme.surface.withValues(alpha: 0.45),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TypingBubble extends StatefulWidget {
  const TypingBubble({super.key});

  @override
  State<TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        label: context.t('chat:typing'),
        liveRegion: true,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
              bottomRight: Radius.circular(18),
            ),
          ),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
                    child: Transform.translate(
                      offset: Offset(0, -3 * _bounce(_controller.value, i)),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: scheme.onSurfaceVariant,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static double _bounce(double t, int index) {
    final phase = (t - index * 0.15) % 1.0;
    if (phase > 0.4) return 0;
    final x = phase / 0.4;
    return 4 * x * (1 - x);
  }
}
