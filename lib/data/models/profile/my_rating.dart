/// Değerlendirme hedefi (`hedefTipi`).
enum RatingTarget { lesson, coach, facility, program }

extension RatingTargetCode on RatingTarget {
  String get code => switch (this) {
    RatingTarget.lesson => 'DERS',
    RatingTarget.coach => 'EGITMEN',
    RatingTarget.facility => 'TESIS',
    RatingTarget.program => 'PROGRAM',
  };

  static RatingTarget? parse(String? v) => switch (v) {
    'DERS' => RatingTarget.lesson,
    'EGITMEN' => RatingTarget.coach,
    'TESIS' => RatingTarget.facility,
    'PROGRAM' => RatingTarget.program,
    _ => null,
  };
}

enum RatingVisibility { published, hidden, reported }

/// Kişinin yazdığı değerlendirme (`GET degerlendirmelerim` → `BenimDegerlendirmem`).
class MyRating {
  const MyRating({
    required this.id,
    required this.target,
    required this.targetId,
    required this.score,
    this.targetName,
    this.lessonId,
    this.comment = '',
    this.anonymous = false,
    this.visibility = RatingVisibility.published,
    this.helpfulCount = 0,
    this.createdAt,
  });

  final String id;
  final RatingTarget? target;
  final String targetId;
  final String? targetName;
  final String? lessonId;
  final int score;
  final String comment;
  final bool anonymous;
  final RatingVisibility visibility;
  final int helpfulCount;
  final DateTime? createdAt;
}

/// `GET degerlendirme/{tip}/{id}/hakkim`: puanlama hakkı ve varsa mevcut değerlendirme.
class RatingEligibility {
  const RatingEligibility({required this.allowed, this.reasonCode, this.message, this.existing});

  final bool allowed;
  final String? reasonCode;
  final String? message;
  final ({String id, int score, String comment, bool anonymous})? existing;
}
