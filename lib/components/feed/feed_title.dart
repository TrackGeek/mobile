import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../l10n/l10n_context.dart';

class FeedTitle extends StatefulWidget {
  const FeedTitle({
    super.key,
    required this.titleKey,
    this.values,
    this.onLinkTap,
    this.style,
    this.highlightStyle,
    this.capitalize = true,
  });

  final String titleKey;
  final Map<String, Object>? values;
  final VoidCallback? onLinkTap;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final bool capitalize;

  @override
  State<FeedTitle> createState() => _FeedTitleState();
}

class _FeedTitleState extends State<FeedTitle> {
  late final TapGestureRecognizer _linkRecognizer = TapGestureRecognizer()
    ..onTap = () => widget.onLinkTap?.call();

  @override
  void dispose() {
    _linkRecognizer.dispose();
    super.dispose();
  }

  static final _nestedT = RegExp(
    r'\$t\(([a-zA-Z]+):([^,\s]+),\s*\{"count":\s*(\d+)\}\)',
  );

  String _resolve(BuildContext context) {
    var text = context.t(widget.titleKey, widget.values ?? const {});
    text = text.replaceAllMapped(
      _nestedT,
      (m) => context.t('${m[1]}:${m[2]}', {'count': int.parse(m[3]!)}),
    );
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle =
        widget.style ??
        theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.3,
        );
    final strongStyle =
        widget.highlightStyle ??
        baseStyle?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurface,
        );

    final resolved = _resolve(context);
    final parts = RegExp(
      r'<strong>|</strong>|(?:(?!</?strong>).)+',
      dotAll: true,
    ).allMatches(resolved).map((match) => match.group(0)!);
    final spans = <InlineSpan>[];
    var bold = false;
    var capitalized = false;
    for (final part in parts) {
      if (part == '<strong>') {
        bold = true;
        continue;
      }
      if (part == '</strong>') {
        bold = false;
        continue;
      }
      if (part.isEmpty) continue;
      var text = part;
      if (!capitalized && widget.capitalize) {
        text = text[0].toUpperCase() + text.substring(1);
        capitalized = true;
      }
      if (bold) {
        spans.add(
          TextSpan(
            text: text,
            style: strongStyle,
            recognizer: widget.onLinkTap == null ? null : _linkRecognizer,
            mouseCursor: widget.onLinkTap == null
                ? MouseCursor.defer
                : SystemMouseCursors.click,
          ),
        );
      } else {
        spans.add(TextSpan(text: text, style: baseStyle));
      }
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
  }
}
