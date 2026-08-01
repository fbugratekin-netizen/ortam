enum AppNotificationKind {
  general,
  system,
  eventReminder,
  friendRequest,
  planJoinRequest,
}

enum NotificationActionState { none, pending, accepted, declined }

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAtEpoch,
    this.isRead = false,
    this.kind = AppNotificationKind.general,
    this.isPersistent = false,
    this.countdownTargetEpoch,
    this.actionRoute,
    this.requestId,
    this.actorUserId,
    this.actorName,
    this.referenceId,
    this.actionState = NotificationActionState.none,
  });

  final String id;
  final String title;
  final String body;
  final int createdAtEpoch;
  final bool isRead;
  final AppNotificationKind kind;
  final bool isPersistent;
  final int? countdownTargetEpoch;
  final String? actionRoute;
  final String? requestId;
  final String? actorUserId;
  final String? actorName;
  final String? referenceId;
  final NotificationActionState actionState;

  bool get hasCountdown =>
      countdownTargetEpoch != null && countdownTargetEpoch! > 0;

  bool get hasPendingAction =>
      actionState == NotificationActionState.pending && requestId != null;

  AppNotification copyWith({
    bool? isRead,
    String? title,
    String? body,
    AppNotificationKind? kind,
    bool? isPersistent,
    int? countdownTargetEpoch,
    String? actionRoute,
    bool clearActionRoute = false,
    String? requestId,
    String? actorUserId,
    String? actorName,
    String? referenceId,
    NotificationActionState? actionState,
  }) {
    return AppNotification(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      createdAtEpoch: createdAtEpoch,
      isRead: isRead ?? this.isRead,
      kind: kind ?? this.kind,
      isPersistent: isPersistent ?? this.isPersistent,
      countdownTargetEpoch: countdownTargetEpoch ?? this.countdownTargetEpoch,
      actionRoute: clearActionRoute ? null : actionRoute ?? this.actionRoute,
      requestId: requestId ?? this.requestId,
      actorUserId: actorUserId ?? this.actorUserId,
      actorName: actorName ?? this.actorName,
      referenceId: referenceId ?? this.referenceId,
      actionState: actionState ?? this.actionState,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'createdAtEpoch': createdAtEpoch,
        'isRead': isRead,
        'kind': kind.name,
        'isPersistent': isPersistent,
        'countdownTargetEpoch': countdownTargetEpoch,
        'actionRoute': actionRoute,
        'requestId': requestId,
        'actorUserId': actorUserId,
        'actorName': actorName,
        'referenceId': referenceId,
        'actionState': actionState.name,
      };

  factory AppNotification.fromJson(Map<String, Object?> json) {
    final rawKind = _string(json['kind']) ?? AppNotificationKind.general.name;
    final rawActionState =
        _string(json['actionState']) ?? NotificationActionState.none.name;
    final kind = AppNotificationKind.values.firstWhere(
      (item) => item.name == rawKind,
      orElse: () => AppNotificationKind.general,
    );
    return AppNotification(
      id: _string(json['id']) ?? '',
      title: _string(json['title']) ?? 'Bildirim',
      body: _string(json['body']) ?? '',
      createdAtEpoch: _integer(json['createdAtEpoch']) ?? 0,
      isRead: _boolean(json['isRead']),
      kind: kind,
      isPersistent: _boolean(json['isPersistent']),
      countdownTargetEpoch: _integer(json['countdownTargetEpoch']),
      actionRoute: _safeRoute(_string(json['actionRoute'])),
      requestId: _string(json['requestId']),
      actorUserId: _string(json['actorUserId']),
      actorName: _string(json['actorName']),
      referenceId: _string(json['referenceId']),
      actionState: NotificationActionState.values.firstWhere(
        (item) => item.name == rawActionState,
        orElse: () => NotificationActionState.none,
      ),
    );
  }

  static String? _string(Object? value) {
    if (value == null || value is Map || value is Iterable) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int? _integer(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static bool _boolean(Object? value) =>
      value == true || value == 1 || value?.toString().toLowerCase() == 'true';

  static String? _safeRoute(String? value) {
    if (value == null || !value.startsWith('/') || value.startsWith('//')) {
      return null;
    }
    const exact = {'/events', '/friends', '/community/open', '/university'};
    const prefixes = {'/plan/', '/chat/room/', '/user/', '/campus-post/'};
    if (exact.contains(value) || prefixes.any(value.startsWith)) return value;
    return null;
  }
}
