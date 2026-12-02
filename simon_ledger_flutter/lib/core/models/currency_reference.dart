class CurrencyReference {
  const CurrencyReference({
    required this.updatedAt,
    required this.source,
    required this.stale,
    required this.ratesToCny,
  });

  final DateTime? updatedAt;
  final String source;
  final bool stale;
  final Map<String, double> ratesToCny;

  factory CurrencyReference.fromJson(Object? json) {
    final map = json is Map ? json : const {};
    return CurrencyReference(
      updatedAt: DateTime.tryParse(map['updatedAt']?.toString() ?? ''),
      source: map['source']?.toString() ?? '',
      stale: map['stale'] == true,
      ratesToCny: {
        for (final entry
            in (map['ratesToCny'] is Map ? map['ratesToCny'] as Map : const {})
                .entries)
          if (entry.value is num)
            entry.key.toString(): (entry.value as num).toDouble(),
      },
    );
  }
}
