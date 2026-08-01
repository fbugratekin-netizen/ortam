enum OrtamCallType { audio, video }

enum OrtamCallStatus {
  creating,
  ringing,
  connecting,
  connected,
  rejected,
  missed,
  busy,
  cancelled,
  ended,
  failed,
}

class OrtamCallSession {
  const OrtamCallSession({
    required this.id,
    required this.roomId,
    required this.peerName,
    required this.type,
    required this.status,
    required this.createdAtEpoch,
    this.connectedAtEpoch,
    this.endedAtEpoch,
    this.providerSessionId,
    this.joinToken,
    this.joinUrl,
    this.isDemo = false,
    this.failureMessage,
  });

  final String id;
  final String roomId;
  final String peerName;
  final OrtamCallType type;
  final OrtamCallStatus status;
  final int createdAtEpoch;
  final int? connectedAtEpoch;
  final int? endedAtEpoch;
  final String? providerSessionId;
  final String? joinToken;
  final String? joinUrl;
  final bool isDemo;
  final String? failureMessage;

  OrtamCallSession copyWith({
    OrtamCallStatus? status,
    int? connectedAtEpoch,
    int? endedAtEpoch,
    String? providerSessionId,
    String? joinToken,
    String? joinUrl,
    bool? isDemo,
    String? failureMessage,
  }) {
    return OrtamCallSession(
      id: id,
      roomId: roomId,
      peerName: peerName,
      type: type,
      status: status ?? this.status,
      createdAtEpoch: createdAtEpoch,
      connectedAtEpoch: connectedAtEpoch ?? this.connectedAtEpoch,
      endedAtEpoch: endedAtEpoch ?? this.endedAtEpoch,
      providerSessionId: providerSessionId ?? this.providerSessionId,
      joinToken: joinToken ?? this.joinToken,
      joinUrl: joinUrl ?? this.joinUrl,
      isDemo: isDemo ?? this.isDemo,
      failureMessage: failureMessage ?? this.failureMessage,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'roomId': roomId,
        'peerName': peerName,
        'type': type.name,
        'status': status.name,
        'createdAtEpoch': createdAtEpoch,
        'connectedAtEpoch': connectedAtEpoch,
        'endedAtEpoch': endedAtEpoch,
        'providerSessionId': providerSessionId,
        'joinToken': joinToken,
        'joinUrl': joinUrl,
        'isDemo': isDemo,
        'failureMessage': failureMessage,
      };

  factory OrtamCallSession.fromJson(Map<String, Object?> json) {
    final typeName = json['type'] as String? ?? OrtamCallType.audio.name;
    final statusName = json['status'] as String? ?? OrtamCallStatus.failed.name;
    return OrtamCallSession(
      id: json['id'] as String? ?? '',
      roomId: json['roomId'] as String? ?? '',
      peerName: json['peerName'] as String? ?? 'Kullanıcı',
      type: OrtamCallType.values.firstWhere(
        (item) => item.name == typeName,
        orElse: () => OrtamCallType.audio,
      ),
      status: OrtamCallStatus.values.firstWhere(
        (item) => item.name == statusName,
        orElse: () => OrtamCallStatus.failed,
      ),
      createdAtEpoch: (json['createdAtEpoch'] as num?)?.toInt() ?? 0,
      connectedAtEpoch: (json['connectedAtEpoch'] as num?)?.toInt(),
      endedAtEpoch: (json['endedAtEpoch'] as num?)?.toInt(),
      providerSessionId: json['providerSessionId'] as String?,
      joinToken: json['joinToken'] as String?,
      joinUrl: json['joinUrl'] as String?,
      isDemo: json['isDemo'] as bool? ?? false,
      failureMessage: json['failureMessage'] as String?,
    );
  }
}
