import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';

import '../../l10n/l10n_context.dart';
import '../../models/chat.dart';
import '../../utils/haptics.dart';
import '../layout/bottom_padding.dart';
import '../layout/spring_sheet.dart';
import '../settings/settings_card.dart';
import 'message_bubble.dart';

const chatImageMaxCount = 5;
const _chatImageMaxBytes = 5 * 1024 * 1024;
const _chatImageMaxDimension = 2048.0;
const _chatImageQuality = 85;
final _chatImageExtensions = RegExp(
  r'\.(jpe?g|png|gif|webp)$',
  caseSensitive: false,
);

class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.enabled,
    required this.onChanged,
    required this.onSend,
    required this.onSendImages,
  });

  final bool enabled;
  final ValueChanged<String> onChanged;
  final void Function(ChatMessageType type, String content) onSend;
  final ValueChanged<List<ChatImageUpload>> onSendImages;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _sendText() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    widget.onChanged('');
    widget.onSend(ChatMessageType.text, text);
  }

  void _openImageSource() {
    FocusManager.instance.primaryFocus?.unfocus();
    HapticsHelper.selection();
    showSpringBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.only(bottom: BottomPadding.of(context)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const HugeIcon(icon: HugeIcons.strokeRoundedImage01),
                title: Text(context.t('chat:gallery')),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_pick(ImageSource.gallery));
                },
              ),
              ListTile(
                leading: const HugeIcon(icon: HugeIcons.strokeRoundedCamera01),
                title: Text(context.t('chat:camera')),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_pick(ImageSource.camera));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pick(ImageSource source) async {
    final picker = ImagePicker();
    List<XFile> picked;
    try {
      picked = source == ImageSource.gallery
          ? await picker.pickMultiImage(
              limit: chatImageMaxCount,
              maxWidth: _chatImageMaxDimension,
              maxHeight: _chatImageMaxDimension,
              imageQuality: _chatImageQuality,
            )
          : [
              ?await picker.pickImage(
                source: ImageSource.camera,
                maxWidth: _chatImageMaxDimension,
                maxHeight: _chatImageMaxDimension,
                imageQuality: _chatImageQuality,
              ),
            ];
    } catch (_) {
      _toast('chat:imagePickError');
      return;
    }
    if (picked.isEmpty || !mounted) return;
    if (picked.length > chatImageMaxCount) {
      _toast('chat:imageLimit');
      picked = picked.sublist(0, chatImageMaxCount);
    }
    final uploads = <ChatImageUpload>[];
    for (final file in picked) {
      final upload = await _prepare(file);
      if (upload != null) uploads.add(upload);
    }
    if (uploads.isEmpty || !mounted) return;
    widget.onSendImages(uploads);
  }

  Future<ChatImageUpload?> _prepare(XFile file) async {
    final name = file.name;
    if (!_chatImageExtensions.hasMatch(name)) {
      _toast('feed:screenshotTypeInvalid', {'name': name});
      return null;
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > _chatImageMaxBytes) {
      _toast('feed:screenshotTooLarge', {'name': name});
      return null;
    }
    int? width;
    int? height;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      width = frame.image.width;
      height = frame.image.height;
      frame.image.dispose();
      codec.dispose();
    } catch (_) {}
    return ChatImageUpload(
      bytes: bytes,
      filename: name,
      mimeType: file.mimeType ?? _mimeFor(name),
      width: width,
      height: height,
    );
  }

  String? _mimeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => null,
    };
  }

  void _toast(String key, [Map<String, Object?> params = const {}]) {
    if (!mounted) return;
    HapticsHelper.error();
    showSettingsToast(context, context.t(key, params), error: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!widget.enabled) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            context.t('chat:deletedUserComposer'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return Material(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          8,
          8,
          8,
          MediaQuery.viewInsetsOf(context).bottom > 0
              ? 8
              : BottomPadding.of(context, minimum: 8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: context.t('chat:sticker'),
              onPressed: () =>
                  widget.onSend(ChatMessageType.sticker, chatStickerId),
              icon: Image.asset(chatStickerAsset, width: 26, height: 26),
            ),
            IconButton(
              tooltip: context.t('chat:attachImage'),
              onPressed: _openImageSource,
              icon: const HugeIcon(icon: HugeIcons.strokeRoundedImage01),
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                maxLength: chatMessageMaxLength,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (value) {
                  widget.onChanged(value);
                  setState(() {});
                },
                decoration: InputDecoration(
                  hintText: context.t('chat:placeholder'),
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: context.t('chat:send'),
              onPressed: _controller.text.trim().isEmpty ? null : _sendText,
              icon: const HugeIcon(icon: HugeIcons.strokeRoundedSent, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}
