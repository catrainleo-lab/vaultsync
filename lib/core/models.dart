import 'ids.dart';

/// Une entrée du coffre : un identifiant de site / service.
class VaultEntry {
  final String id;
  final String title;
  final String username;
  final String password;
  final String url;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  const VaultEntry({
    required this.id,
    required this.title,
    required this.username,
    required this.password,
    required this.url,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  factory VaultEntry.create({
    required String title,
    String username = '',
    String password = '',
    String url = '',
    String notes = '',
  }) {
    final now = DateTime.now().toUtc();
    return VaultEntry(
      id: newId(),
      title: title,
      username: username,
      password: password,
      url: url,
      notes: notes,
      createdAt: now,
      updatedAt: now,
    );
  }

  VaultEntry copyWith({
    String? title,
    String? username,
    String? password,
    String? url,
    String? notes,
  }) {
    return VaultEntry(
      id: id,
      title: title ?? this.title,
      username: username ?? this.username,
      password: password ?? this.password,
      url: url ?? this.url,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'username': username,
        'password': password,
        'url': url,
        'notes': notes,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  static VaultEntry fromJson(Map<String, dynamic> json) => VaultEntry(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? '',
        username: (json['username'] as String?) ?? '',
        password: (json['password'] as String?) ?? '',
        url: (json['url'] as String?) ?? '',
        notes: (json['notes'] as String?) ?? '',
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          (json['createdAt'] as num?)?.toInt() ?? 0,
          isUtc: true,
        ),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['updatedAt'] as num?)?.toInt() ?? 0,
          isUtc: true,
        ),
      );
}

/// Contenu en clair du coffre (jamais stocké tel quel sur disque).
class VaultData {
  final List<VaultEntry> entries;
  final DateTime updatedAt;

  const VaultData({required this.entries, required this.updatedAt});

  VaultData.initial()
      : entries = [],
        updatedAt = DateTime.now().toUtc();

  Map<String, dynamic> toPayload() => {
        'check': 'vaultsync-ok',
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  static VaultData fromPayload(Map<String, dynamic> payload) {
    final check = payload['check'];
    if (check != 'vaultsync-ok') {
      throw const FormatException('Coffre invalide (signature interne absente).');
    }
    final rawEntries = (payload['entries'] as List?) ?? const [];
    return VaultData(
      entries: rawEntries
          .map((e) => VaultEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (payload['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
    );
  }

  /// Fusionne deux coffres : union des entrées, la version la plus récente
  /// gagne, entrée par entrée (fusion déterministe, sans perte).
  static VaultData merge(VaultData a, VaultData b) {
    final byId = <String, VaultEntry>{};
    for (final e in [...a.entries, ...b.entries]) {
      final existing = byId[e.id];
      if (existing == null || e.updatedAt.isAfter(existing.updatedAt)) {
        byId[e.id] = e;
      }
    }
    final entries = byId.values.toList()
      ..sort((x, y) => x.title.toLowerCase().compareTo(y.title.toLowerCase()));
    var newest = a.updatedAt.isAfter(b.updatedAt) ? a.updatedAt : b.updatedAt;
    for (final e in entries) {
      if (e.updatedAt.isAfter(newest)) newest = e.updatedAt;
    }
    return VaultData(entries: entries, updatedAt: newest);
  }
}
