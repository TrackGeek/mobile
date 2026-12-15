import 'package:flutter/material.dart';

import '../../l10n/l10n_context.dart';
import '../../models/api_exception.dart';
import '../../services/report_service.dart';
import '../layout/bottom_padding.dart';
import '../settings/settings_card.dart';

const _reasonKeys = {
  ReportReason.spam: 'Spam',
  ReportReason.harassment: 'Harassment',
  ReportReason.hateSpeech: 'HateSpeech',
  ReportReason.inappropriate: 'Inappropriate',
  ReportReason.other: 'Other',
};

String reportTargetLabel(BuildContext context, ReportTargetType type) =>
    context.t(switch (type) {
      ReportTargetType.user => 'report:targets.User',
      ReportTargetType.message => 'report:targets.Message',
      ReportTargetType.comment => 'report:targets.Comment',
    });

Future<void> showReportSheet(
  BuildContext context, {
  required ReportService service,
  required ReportTargetType targetType,
  required String targetId,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _ReportSheet(
      service: service,
      targetType: targetType,
      targetId: targetId,
      messengerContext: context,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.service,
    required this.targetType,
    required this.targetId,
    required this.messengerContext,
  });

  final ReportService service;
  final ReportTargetType targetType;
  final String targetId;
  final BuildContext messengerContext;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _details = TextEditingController();
  ReportReason? _reason;
  bool _sending = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _sending = true);
    final messenger = widget.messengerContext;
    String? errorKey;
    try {
      await widget.service.report(
        targetType: widget.targetType,
        targetId: widget.targetId,
        reason: reason,
        details: _details.text,
      );
    } on ApiException catch (error) {
      errorKey = error.serverCode == 'REPORT_ALREADY_EXISTS'
          ? 'report:alreadyReported'
          : 'report:error';
    } catch (_) {
      errorKey = 'report:error';
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (!messenger.mounted) return;
    showSettingsToast(
      messenger,
      messenger.t(errorKey ?? 'report:success'),
      error: errorKey != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + BottomPadding.of(context),
      ),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reportTargetLabel(context, widget.targetType),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              context.t('report:description'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              context.t('report:reasonLabel'),
              style: theme.textTheme.labelLarge,
            ),
            RadioGroup<ReportReason>(
              groupValue: _reason,
              onChanged: (value) => setState(() => _reason = value),
              child: Column(
                children: [
                  for (final entry in _reasonKeys.entries)
                    RadioListTile<ReportReason>(
                      value: entry.key,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(context.t('report:reasons.${entry.value}')),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              minLines: 2,
              maxLines: 5,
              maxLength: ReportService.detailsMaxLength,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.t('report:detailsLabel'),
                hintText: context.t('report:detailsPlaceholder'),
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _reason == null || _sending ? null : _submit,
                child: _sending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.t('common:send')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
