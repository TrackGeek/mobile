import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../constants/timezones.dart';
import '../../controllers/session_controller.dart';
import '../../l10n/l10n_context.dart';
import '../../l10n/trackgeek_localizations.dart';
import '../../models/media_type.dart';
import '../../services/settings_service.dart';
import '../../utils/content_types.dart';
import 'settings_card.dart';
import '../../utils/haptics.dart';
import '../../utils/adaptive_sheet_route.dart';
import '../layout/bottom_padding.dart';
import '../layout/spring_sheet.dart';

const _typeIcons = {
  MediaType.movie: HugeIcons.strokeRoundedClapperboard,
  MediaType.tv: HugeIcons.strokeRoundedTvMinimalPlay,
  MediaType.game: HugeIcons.strokeRoundedGameController01,
  MediaType.anime: HugeIcons.strokeRoundedMountain,
  MediaType.manga: HugeIcons.strokeRoundedLibraryBig,
  MediaType.book: HugeIcons.strokeRoundedBook01,
};

const _typeLabels = {
  MediaType.movie: 'common:types.movie_other',
  MediaType.tv: 'common:types.tv_other',
  MediaType.game: 'common:types.game_other',
  MediaType.anime: 'common:types.anime_other',
  MediaType.manga: 'common:types.manga_other',
  MediaType.book: 'common:types.book_other',
};

const _typeApiNames = {
  MediaType.movie: 'Movie',
  MediaType.tv: 'TVShow',
  MediaType.game: 'Game',
  MediaType.anime: 'Anime',
  MediaType.manga: 'Manga',
  MediaType.book: 'Book',
};

class PreferencesSection extends StatefulWidget {
  const PreferencesSection({
    super.key,
    required this.session,
    required this.settings,
    this.onChatPresenceChanged,
  });

  final SessionController session;
  final SettingsService settings;
  final VoidCallback? onChatPresenceChanged;

  @override
  State<PreferencesSection> createState() => _PreferencesSectionState();
}

class _PreferencesSectionState extends State<PreferencesSection> {
  bool _pending = false;
  String? _language;
  String? _timezone;

  @override
  void initState() {
    super.initState();
    _language =
        widget.session.user?.language ?? L10nScope.read(context).language;
    _timezone = widget.session.user?.timezone;
    if (_timezone == null) _detectTimezone();
  }

  Future<void> _detectTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      if (mounted && _timezone == null) {
        setState(() => _timezone = info.identifier);
      }
    } catch (_) {}
  }

  Future<bool> _patch(Map<String, Object?> fields) async {
    setState(() => _pending = true);
    try {
      await widget.settings.updateProfile(fields);
      await widget.session.refresh();
      if (mounted) {
        showSettingsToast(context, context.t('settings:save.success'));
      }
      return true;
    } catch (e) {
      if (mounted) {
        showSettingsToast(
          context,
          settingsErrorText(context, e, 'settings:save.error'),
          error: true,
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _setLanguage(String language) async {
    final previous = _language;
    setState(() => _language = language);
    final saved = await _patch({'language': language});
    if (!mounted) return;
    if (!saved) {
      setState(() => _language = previous);
      return;
    }
    await L10nScope.read(context).setAccountLanguage(language);
  }

  Future<void> _setShowChatPresence(bool value) async {
    final saved = await _patch({'showChatPresence': value});
    if (saved) widget.onChatPresenceChanged?.call();
  }

  Future<void> _toggleType(MediaType type, bool enabled) async {
    final current = visibleMediaTypes(widget.session.user);
    final next = enabled ? ({...current, type}) : (current..remove(type));
    if (next.isEmpty) return;
    final ordered = [
      for (final t in MediaType.values)
        if (next.contains(t)) _typeApiNames[t]!,
    ];
    await _patch({'contentTypes': ordered});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = visibleMediaTypes(widget.session.user);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          icon: HugeIcons.strokeRoundedSettings01,
          title: context.t('settings:preferences.title'),
          description: context.t('settings:preferences.description'),
          children: [
            SettingsFieldLabel(context.t('common:language')),
            const SizedBox(height: 6),
            _SelectTile(
              value: context.t(
                'common:languages.${(_language ?? '').replaceAll('-', '')}',
              ),
              placeholder: context.t(
                'settings:preferences.language.placeholder',
              ),
              enabled: !_pending,
              onTap: () => _pickLanguage(context),
            ),
            const SizedBox(height: 16),
            SettingsFieldLabel(
              context.t('settings:preferences.timezone.title'),
            ),
            const SizedBox(height: 6),
            _SelectTile(
              value: _timezone,
              placeholder: context.t(
                'settings:preferences.timezone.placeholder',
              ),
              enabled: !_pending,
              onTap: () => _pickTimezone(context),
            ),
            const SizedBox(height: 16),
            SettingsFieldLabel(
              context.t('settings:preferences.defaultSearchType.title'),
            ),
            const SizedBox(height: 6),
            _SelectTile(
              value: context.t(_typeLabels[_currentSearchType]!),
              placeholder: context.t(
                'settings:preferences.defaultSearchType.title',
              ),
              enabled: !_pending,
              onTap: () => _pickSearchType(context),
            ),
            const SizedBox(height: 16),
            SettingsFieldLabel(
              context.t('settings:preferences.animeMangaTitleLanguage.title'),
            ),
            const SizedBox(height: 6),
            _SelectTile(
              value: _titleLanguageLabel(
                context,
                widget.session.user?.animeMangaTitleLanguage ?? 'romaji',
              ),
              placeholder: context.t(
                'settings:preferences.animeMangaTitleLanguage.title',
              ),
              enabled: !_pending,
              onTap: () => _pickTitleLanguage(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SettingsCard(
          icon: HugeIcons.strokeRoundedLayers01,
          title: context.t('settings:contentTypes.title'),
          description: context.t('settings:contentTypes.description'),
          children: [
            for (final type in MediaType.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    HugeIcon(
                      icon: _typeIcons[type]!,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(context.t(_typeLabels[type]!))),
                    Switch(
                      value: visible.contains(type),
                      onChanged:
                          _pending ||
                              (visible.contains(type) && visible.length == 1)
                          ? null
                          : (value) {
                              HapticsHelper.light();
                              _toggleType(type, value);
                            },
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SettingsCard(
          icon: HugeIcons.strokeRoundedLockKey,
          title: context.t('settings:preferences.privacy.title'),
          description: context.t('settings:preferences.privacy.description'),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: widget.session.user?.showChatPresence ?? true,
              onChanged: _pending
                  ? null
                  : (value) {
                      HapticsHelper.light();
                      _setShowChatPresence(value);
                    },
              title: Text(
                context.t('settings:preferences.showChatPresence.title'),
              ),
              subtitle: Text(
                context.t('settings:preferences.showChatPresence.description'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _titleLanguageLabel(BuildContext context, String language) =>
      context.t(
        language == 'english'
            ? 'common:languages.enUS'
            : 'settings:preferences.animeMangaTitleLanguage.$language',
      );

  MediaType get _currentSearchType =>
      mediaTypeFromApiName(widget.session.user?.defaultSearchType ?? 'Movie') ??
      MediaType.movie;

  void _pickSearchType(BuildContext context) {
    final current = _currentSearchType;
    FocusManager.instance.primaryFocus?.unfocus();
    showSpringBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.only(bottom: BottomPadding.of(context)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final type in MediaType.values)
                ListTile(
                  leading: HugeIcon(icon: _typeIcons[type]!, size: 20),
                  title: Text(context.t(_typeLabels[type]!)),
                  selected: type == current,
                  trailing: type == current
                      ? Icon(
                          Icons.check,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    HapticsHelper.selection();
                    Navigator.of(sheetContext).pop();
                    if (type != current) {
                      _patch({'defaultSearchType': _typeApiNames[type]!});
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickTitleLanguage(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    showSpringBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.only(bottom: BottomPadding.of(context)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final language in ['romaji', 'native', 'english'])
                ListTile(
                  title: Text(_titleLanguageLabel(context, language)),
                  selected:
                      language ==
                      (widget.session.user?.animeMangaTitleLanguage ??
                          'romaji'),
                  trailing:
                      language ==
                          (widget.session.user?.animeMangaTitleLanguage ??
                              'romaji')
                      ? Icon(
                          Icons.check,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    HapticsHelper.selection();
                    Navigator.of(sheetContext).pop();
                    _patch({'animeMangaTitleLanguage': language});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickLanguage(BuildContext context) {
    final languages = [...TrackGeekLocalizations.supportedLanguages]
      ..sort(
        (a, b) => context
            .t('common:languages.${a.replaceAll('-', '')}')
            .compareTo(context.t('common:languages.${b.replaceAll('-', '')}')),
      );
    FocusManager.instance.primaryFocus?.unfocus();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return ListView(
          padding: EdgeInsets.only(bottom: BottomPadding.of(context)),
          shrinkWrap: true,
          children: [
            for (final lang in languages)
              ListTile(
                title: Text(
                  context.t('common:languages.${lang.replaceAll('-', '')}'),
                ),
                trailing: lang == _language
                    ? Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () {
                  HapticsHelper.selection();
                  Navigator.of(sheetContext).pop();
                  _setLanguage(lang);
                },
              ),
          ],
        );
      },
    );
  }

  void _pickTimezone(BuildContext context) {
    final groups = <String, List<String>>{
      context.t('common:continents.Africa'): Timezones.africa,
      context.t('common:continents.America'): Timezones.america,
      context.t('common:continents.Asia'): Timezones.asia,
      context.t('common:continents.Europe'): Timezones.europe,
      context.t('common:continents.Pacific'): Timezones.pacific,
    };
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push<void>(
      Builder(
        builder: (sheetContext) {
          return SafeArea(
            child: ListView(
              children: [
                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      entry.key,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final zone in entry.value)
                    ListTile(
                      dense: true,
                      title: Text(zone),
                      trailing: zone == _timezone
                          ? Icon(
                              Icons.check,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                      onTap: () {
                        HapticsHelper.selection();
                        Navigator.of(sheetContext).pop();
                        setState(() => _timezone = zone);
                        _patch({'timezone': zone});
                      },
                    ),
                ],
              ],
            ),
          );
        },
      ).asAdaptiveSheetRoute<void>(),
    );
  }
}

class _SelectTile extends StatelessWidget {
  const _SelectTile({
    required this.value,
    required this.placeholder,
    required this.enabled,
    required this.onTap,
  });

  final String? value;
  final String placeholder;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value ?? placeholder,
                overflow: TextOverflow.ellipsis,
                style: value == null
                    ? TextStyle(color: theme.colorScheme.onSurfaceVariant)
                    : null,
              ),
            ),
            HugeIcon(
              icon: HugeIcons.strokeRoundedArrowDown01,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
