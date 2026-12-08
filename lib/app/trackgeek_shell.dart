import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../controllers/chat_controller.dart';
import '../controllers/session_controller.dart';
import 'dataxamas.dart';
import 'scrollable_tab.dart';
import '../components/layout/adaptive_navigation.dart';
import '../components/onboarding/product_tour.dart';
import '../controllers/tour_controller.dart';
import '../l10n/l10n_context.dart';
import '../models/media_type.dart';
import '../pages/home_page.dart';
import '../pages/media_detail_page.dart';
import '../pages/messages_page.dart';
import '../pages/notifications_page.dart';
import '../pages/profile_page.dart';
import '../pages/search_page.dart';
import '../pages/settings_page.dart';
import '../pages/shop_page.dart';
import '../services/activity_service.dart';
import '../services/api_client.dart';
import '../services/changelog_service.dart';
import '../services/comment_service.dart';
import '../services/favorite_service.dart';
import '../services/game_service.dart';
import '../services/list_service.dart';
import '../services/media_detail_service.dart';
import '../services/notification_alerts.dart';
import '../services/notification_service.dart';
import '../services/person_service.dart';
import '../services/progress_service.dart';
import '../services/report_service.dart';
import '../services/review_service.dart';
import '../services/search_service.dart';
import '../services/settings_service.dart';
import '../services/genre_service.dart';
import '../services/shop_service.dart';
import '../services/user_service.dart';
import '../utils/numbers.dart';

class TrackGeekShell extends StatefulWidget {
  const TrackGeekShell({
    super.key,
    required this.search,
    required this.details,
    required this.people,
    required this.favorites,
    required this.progress,
    required this.activities,
    required this.api,
    required this.session,
    required this.settings,
    required this.users,
    required this.reviews,
    required this.lists,
    required this.comments,
    required this.games,
    required this.genres,
    required this.shop,
    required this.notifications,
    required this.chat,
    required this.reports,
  });

  final SearchGateway search;
  final MediaDetailService details;
  final PersonService people;
  final FavoriteService favorites;
  final ProgressService progress;
  final ActivityService activities;
  final ApiClient api;
  final SessionController session;
  final SettingsService settings;
  final UserService users;
  final ReviewService reviews;
  final ListService lists;
  final CommentService comments;
  final GameService games;
  final GenreService genres;
  final ShopService shop;
  final NotificationService notifications;
  final ChatController chat;
  final ReportService reports;

  @override
  State<TrackGeekShell> createState() => _TrackGeekShellState();
}

class _TrackGeekShellState extends State<TrackGeekShell>
    with WidgetsBindingObserver {
  static const _profileTab = 4;
  static const _idleTimeout = Duration(minutes: 5);
  static const _tabScreens = [
    '/home',
    '/search',
    '/notifications',
    '/messages',
    '/profile',
  ];

  int _tab = 0;
  final List<GlobalKey> _pageKeys = List.generate(5, (_) => GlobalKey());
  int _unread = 0;
  Timer? _poll;
  Timer? _idle;
  bool _foreground = true;
  bool _touring = false;

  ChatController get _chat => widget.chat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    dataxamas.root(_tabScreens[_tab]);
    _poll = Timer.periodic(NotificationAlerts.checkInterval, (_) {
      _refreshUnread();
    });
    _markActive();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshUnread();
      unawaited(_chat.load());
      _showIntro();
    });
  }

  void _markActive() {
    _idle?.cancel();
    if (!_foreground) return;
    _chat.socket.setActive(true);
    _idle = Timer(_idleTimeout, () => _chat.socket.setActive(false));
  }

  Future<void> _showIntro() async {
    await _showChangelog();
    if (!mounted) return;
    await TourController.instance.startIfNew(widget.session.user);
    TourController.instance.addListener(_onTourChanged);
    unawaited(_runTour());
  }

  void _onTourChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _runTour());
  }

  Future<void> _runTour() async {
    final tour = TourController.instance;
    final stage = tour.stage;
    if (_touring || !mounted) return;
    if (stage == null || stage == TourStage.done) return;
    if (stage == TourStage.details || !widget.session.loggedIn) return;
    _touring = true;
    try {
      Navigator.of(context).popUntil((route) => route.isFirst);
      switch (stage) {
        case TourStage.welcome:
          final start = await showTourWelcome(context);
          await (start ? tour.go(TourStage.feed) : tour.finish());
        case TourStage.feed:
          await _tourStage(stage, tab: 0, next: TourStage.profile);
        case TourStage.profile:
          await _tourStage(stage, tab: _profileTab, next: TourStage.search);
        case TourStage.search:
          await _tourStage(stage, tab: 1, next: TourStage.details);
        case TourStage.details:
        case TourStage.done:
          break;
      }
    } finally {
      _touring = false;
    }
    if (mounted && tour.stage != stage) unawaited(_runTour());
  }

  Future<void> _tourStage(
    TourStage stage, {
    required int tab,
    required TourStage next,
  }) async {
    if (_tab != tab) _selectTab(tab);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    final finished = await showTourStage(context, stage);
    await (finished
        ? TourController.instance.go(next)
        : TourController.instance.finish());
  }

  Future<void> _showChangelog() async {
    final service = ChangelogService();
    final changes = await service.pendingChanges(
      language: L10nScope.of(context).language,
    );
    if (changes == null || !mounted) return;
    unawaited(service.markSeen());
    FocusManager.instance.primaryFocus?.unfocus();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(context.t('app:changelog.title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final change in changes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Icon(
                          Icons.circle,
                          size: 6,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(change)),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.t('app:changelog.close')),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _idle?.cancel();
    TourController.instance.removeListener(_onTourChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _markActive();
      _refreshUnread();
      unawaited(_chat.load());
      return;
    }
    _foreground = false;
    _idle?.cancel();
    _chat.socket.setActive(false);
  }

  Future<void> _refreshUnread() async {
    try {
      final count = await widget.notifications.unreadCount(
        language: L10nScope.of(context).language,
      );
      if (!mounted) return;
      setState(() => _unread = count);
      unawaited(NotificationAlerts.markSeen(count));
    } catch (_) {
      // badge keeps last value
    }
  }

  void _selectTab(int index) {
    setState(() => _tab = index);
    // Opening your own profile from a pushed page switches the tab underneath.
    dataxamas.root(
      _tabScreens[index],
      visible: ModalRoute.isCurrentOf(context) ?? true,
    );
  }

  void _openShop() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/shop'),
        builder: (_) => ShopPage(
          shop: widget.shop,
          session: widget.session,
          onOpenSettings: _openSettings,
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    final previousTitleLanguage = widget.session.user?.animeMangaTitleLanguage;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/settings'),
        builder: (_) => SettingsPage(
          session: widget.session,
          settings: widget.settings,
          auth: widget.session.authService,
          passkeySource: widget.session.passkeySource,
          onChatPresenceChanged: widget.chat.presence.refreshAll,
        ),
      ),
    );
    if (mounted &&
        previousTitleLanguage != widget.session.user?.animeMangaTitleLanguage) {
      setState(() {
        for (var index = 0; index < _pageKeys.length; index++) {
          _pageKeys[index] = GlobalKey();
        }
      });
    }
  }

  void _openUser(String username) {
    if (username == widget.session.user?.username) {
      _selectTab(_profileTab);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/user'),
        builder: (_) => ProfilePage(
          session: widget.session,
          users: widget.users,
          progress: widget.progress,
          favorites: widget.favorites,
          reviews: widget.reviews,
          lists: widget.lists,
          comments: widget.comments,
          games: widget.games,
          activities: widget.activities,
          details: widget.details,
          people: widget.people,
          api: widget.api,
          chat: widget.chat,
          reports: widget.reports,
          username: username,
          onOpenSettings: _openSettings,
        ),
      ),
    );
  }

  void _openMedia(MediaType type, String id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/${type.slug}'),
        builder: (_) => mediaDetailPage(
          type: type,
          id: id,
          details: widget.details,
          env: (
            api: widget.api,
            session: widget.session,
            details: widget.details,
            people: widget.people,
            favorites: widget.favorites,
            progress: widget.progress,
            onOpenUser: _openUser,
            onOpenGenre: _openGenre,
            onOpenSettings: _openSettings,
          ),
        ),
      ),
    );
  }

  void _openGenre(MediaType type, String genre) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/genre'),
        builder: (_) => SearchPage(
          search: widget.search,
          details: widget.details,
          people: widget.people,
          favorites: widget.favorites,
          session: widget.session,
          users: widget.users,
          genres: widget.genres,
          api: widget.api,
          initialKind: MediaSearchKind(type),
          initialFilters: {'genres': genre},
          onOpenUser: _openUser,
          onOpenSettings: _openSettings,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _markActive(),
      child: AdaptiveNavigation(
        selectedIndex: _tab,
        onSelected: (index) {
          if (index == _tab) {
            (_pageKeys[index].currentState as ScrollableTab?)?.scrollToTop();
            return;
          }
          _selectTab(index);
        },
        body: IndexedStack(
          index: _tab,
          children: [
            HomePage(
              key: _pageKeys[0],
              progress: widget.progress,
              details: widget.details,
              people: widget.people,
              favorites: widget.favorites,
              activities: widget.activities,
              api: widget.api,
              session: widget.session,
              onOpenProfile: () => _selectTab(_profileTab),
              onOpenUserProfile: _openUser,
              onOpenGenre: _openGenre,
              onOpenSettings: _openSettings,
            ),
            SearchPage(
              key: _pageKeys[1],
              search: widget.search,
              details: widget.details,
              people: widget.people,
              favorites: widget.favorites,
              session: widget.session,
              users: widget.users,
              genres: widget.genres,
              api: widget.api,
              onOpenUser: _openUser,
              onOpenSettings: _openSettings,
            ),
            NotificationsPage(
              key: _pageKeys[2],
              notifications: widget.notifications,
              onOpenUser: _openUser,
              onOpenMedia: _openMedia,
              onUnreadChanged: (count) {
                setState(() => _unread = count);
                unawaited(NotificationAlerts.markSeen(count));
              },
            ),
            MessagesPage(
              key: _pageKeys[3],
              chat: widget.chat,
              reports: widget.reports,
              onOpenUser: _openUser,
            ),
            ProfilePage(
              key: _pageKeys[4],
              session: widget.session,
              users: widget.users,
              progress: widget.progress,
              favorites: widget.favorites,
              reviews: widget.reviews,
              lists: widget.lists,
              comments: widget.comments,
              games: widget.games,
              activities: widget.activities,
              details: widget.details,
              people: widget.people,
              api: widget.api,
              chat: widget.chat,
              reports: widget.reports,
              onOpenShop: _openShop,
              onOpenSettings: _openSettings,
            ),
          ],
        ),
        destinations: [
          NavigationDestination(
            icon: const HugeIcon(icon: HugeIcons.strokeRoundedHome01),
            label: context.t('app:tabs.home'),
          ),
          NavigationDestination(
            icon: const HugeIcon(icon: HugeIcons.strokeRoundedSearch01),
            label: context.t('app:tabs.search'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text(_unread.humanizedCount()),
              child: const HugeIcon(
                icon: HugeIcons.strokeRoundedNotification01,
              ),
            ),
            label: context.t('common:notifications'),
          ),
          NavigationDestination(
            icon: ListenableBuilder(
              listenable: _chat,
              builder: (context, _) {
                final unread = _chat.unreadTotal;
                return Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread.humanizedCount()),
                  child: const HugeIcon(icon: HugeIcons.strokeRoundedMessage01),
                );
              },
            ),
            label: context.t('chat:title'),
          ),
          NavigationDestination(
            icon: const HugeIcon(icon: HugeIcons.strokeRoundedUser),
            label: context.t('common:profile'),
          ),
        ],
      ),
    );
  }
}
