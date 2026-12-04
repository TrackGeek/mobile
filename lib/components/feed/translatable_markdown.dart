import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../l10n/l10n_context.dart';
import '../../services/translation_service.dart';
import '../../utils/haptics.dart';
import 'feed_markdown.dart';

class TranslatableMarkdown extends StatefulWidget {
  const TranslatableMarkdown({super.key, required this.data});

  final String data;

  @override
  State<TranslatableMarkdown> createState() => _TranslatableMarkdownState();
}

class _TranslatableMarkdownState extends State<TranslatableMarkdown> {
  TranslationResult? _result;
  bool _showTranslation = false;
  String? _loadedKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(TranslatableMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) _load();
  }

  Future<void> _load() async {
    final language = L10nScope.of(context).language;
    final key = '$language\u0000${widget.data}';
    if (key == _loadedKey) return;
    _loadedKey = key;
    setState(() {
      _result = null;
      _showTranslation = false;
    });
    final result = await TranslationService.instance.translate(
      widget.data,
      language,
    );
    if (!mounted || _loadedKey != key) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MarkdownBody(
          data: _showTranslation && result != null ? result.text : widget.data,
          styleSheet: feedMarkdownStyleSheet(theme),
        ),
        if (result != null)
          InkWell(
            onTap: () {
              HapticsHelper.light();
              setState(() => _showTranslation = !_showTranslation);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.translate_rounded,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    context.t(
                      _showTranslation
                          ? 'common:showOriginal'
                          : 'common:translate',
                    ),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
