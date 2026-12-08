import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/presence.dart';
import '../services/chat_socket.dart';
import '../services/presence_service.dart';

class PresenceController extends ChangeNotifier {
  PresenceController(this._service, this._socket) {
    _subscription = _socket.presence.listen(_onUpdate);
  }

  final PresenceService _service;
  final ChatSocket _socket;
  late final StreamSubscription<PresenceUpdateEvent> _subscription;
  final _states = <String, PresenceState>{};
  final _refs = <String, int>{};
  final _pending = <String>{};
  bool _scheduled = false;

  PresenceState? of(String? userId) => userId == null ? null : _states[userId];

  void seed(String userId, PresenceState state) {
    if (_refs.containsKey(userId) && _states.containsKey(userId)) return;
    if (_states[userId] == state) return;
    _states[userId] = state;
    notifyListeners();
  }

  void watch(Iterable<String> userIds) {
    final added = <String>[];
    for (final id in userIds.toSet()) {
      final count = _refs[id] ?? 0;
      _refs[id] = count + 1;
      if (count == 0) added.add(id);
    }
    if (added.isEmpty) return;
    _socket.subscribe(added);
    if (!_socket.connected) _fetch(added);
  }

  void unwatch(Iterable<String> userIds) {
    final removed = <String>[];
    for (final id in userIds.toSet()) {
      final count = _refs[id];
      if (count == null) continue;
      if (count <= 1) {
        _refs.remove(id);
        removed.add(id);
      } else {
        _refs[id] = count - 1;
      }
    }
    if (removed.isNotEmpty) _socket.unsubscribe(removed);
  }

  void refreshAll() {
    _states.clear();
    notifyListeners();
    final watched = _refs.keys.toList();
    if (watched.isEmpty) return;
    _socket
      ..unsubscribe(watched)
      ..subscribe(watched);
    _fetch(watched);
  }

  void reset() {
    _states.clear();
    _refs.clear();
    _pending.clear();
    notifyListeners();
  }

  void _fetch(Iterable<String> ids) {
    _pending.addAll(ids);
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() async {
      _scheduled = false;
      final batch = _pending.take(PresenceService.maxIds).toList();
      _pending.removeAll(batch);
      if (_pending.isNotEmpty) _fetch(const []);
      if (batch.isEmpty) return;
      try {
        final result = await _service.presences(batch);
        if (result.isEmpty) return;
        _states.addAll(result);
        notifyListeners();
      } catch (_) {}
    });
  }

  void _onUpdate(PresenceUpdateEvent event) {
    if (_states[event.userId] == event.state) return;
    _states[event.userId] = event.state;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
