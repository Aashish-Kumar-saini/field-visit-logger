enum VisitOutcome {
  successful('Successful'),
  followUpRequired('Follow-up Required'),
  notInterested('Not Interested'),
  shopClosed('Shop Closed');

  const VisitOutcome(this.label);

  final String label;
}

enum SyncStatus { pending, syncing, synced, failed }

class VisitModel {
  const VisitModel({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.createdAt,
    this.syncStatus = SyncStatus.pending,
    this.retryCount = 0,
    this.lastAttemptAt,
    this.nextRetryAt,
  });

  factory VisitModel.fromMap(Map<String, Object?> row) => VisitModel(
    id: row['id'] as String,
    shopName: row['shop_name'] as String,
    outcome: VisitOutcome.values.byName(row['outcome'] as String),
    note: row['note'] as String,
    createdAt: _date(row['created_at'])!,
    syncStatus: SyncStatus.values.byName(row['sync_status'] as String),
    retryCount: row['retry_count'] as int,
    lastAttemptAt: _date(row['last_attempt_at']),
    nextRetryAt: _date(row['next_retry_at']),
  );

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String note;
  final DateTime createdAt;
  final SyncStatus syncStatus;
  final int retryCount;
  final DateTime? lastAttemptAt;
  final DateTime? nextRetryAt;

  Map<String, Object?> toMap() => {
    'id': id,
    'shop_name': shopName,
    'outcome': outcome.name,
    'note': note,
    'created_at': createdAt.millisecondsSinceEpoch,
    ...syncColumns(),
  };

  Map<String, Object?> syncColumns() => {
    'sync_status': syncStatus.name,
    'retry_count': retryCount,
    'last_attempt_at': lastAttemptAt?.millisecondsSinceEpoch,
    'next_retry_at': nextRetryAt?.millisecondsSinceEpoch,
  };

  VisitModel copyWith({
    SyncStatus? syncStatus,
    int? retryCount,
    DateTime? lastAttemptAt,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
  }) => VisitModel(
    id: id,
    shopName: shopName,
    outcome: outcome,
    note: note,
    createdAt: createdAt,
    syncStatus: syncStatus ?? this.syncStatus,
    retryCount: retryCount ?? this.retryCount,
    lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
    nextRetryAt: clearNextRetryAt ? null : nextRetryAt ?? this.nextRetryAt,
  );

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int);
}
