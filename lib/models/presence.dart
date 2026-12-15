enum PresenceStatus { online, away, offline }

sealed class PresenceState {
  const PresenceState();

  static PresenceState? tryParse(Object? json) {
    if (json is! Map) return null;
    if (json['hidden'] == true) return const HiddenPresence();
    final status = switch (json['status']) {
      'online' => PresenceStatus.online,
      'away' => PresenceStatus.away,
      'offline' => PresenceStatus.offline,
      _ => null,
    };
    if (status == null) return null;
    final lastSeen = json['lastSeenAt'];
    return VisiblePresence(
      status,
      lastSeen is String ? DateTime.tryParse(lastSeen)?.toLocal() : null,
    );
  }

  bool get isAvailable => switch (this) {
    VisiblePresence(:final status) => status != PresenceStatus.offline,
    HiddenPresence() => false,
  };
}

final class VisiblePresence extends PresenceState {
  const VisiblePresence(this.status, [this.lastSeenAt]);

  final PresenceStatus status;
  final DateTime? lastSeenAt;

  @override
  bool operator ==(Object other) =>
      other is VisiblePresence &&
      other.status == status &&
      other.lastSeenAt == lastSeenAt;

  @override
  int get hashCode => Object.hash(status, lastSeenAt);
}

final class HiddenPresence extends PresenceState {
  const HiddenPresence();

  @override
  bool operator ==(Object other) => other is HiddenPresence;

  @override
  int get hashCode => 0;
}
