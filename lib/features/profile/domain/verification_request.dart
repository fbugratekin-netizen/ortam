enum VerificationType { selfie, identity, university }

enum VerificationRequestStatus { pending, approved, rejected, cancelled }

class VerificationRequestRecord {
  const VerificationRequestRecord({
    required this.id,
    required this.type,
    required this.status,
    required this.createdAt,
    this.reviewerNotes,
  });
  final String id;
  final VerificationType type;
  final VerificationRequestStatus status;
  final DateTime createdAt;
  final String? reviewerNotes;
}
