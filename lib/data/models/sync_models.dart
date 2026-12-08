import 'dart:convert';

enum CloudSyncPhase { idle, syncing, success, offline, error }

class CloudSyncSettings {
  final bool enabled;
  final String serverUrl;
  final String syncToken;
  final String mcpToken;
  final bool autoSync;

  const CloudSyncSettings({
    this.enabled = false,
    this.serverUrl = '',
    this.syncToken = '',
    this.mcpToken = '',
    this.autoSync = true,
  });

  String get normalizedServerUrl {
    var trimmed = serverUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  bool get isReady =>
      enabled && normalizedServerUrl.isNotEmpty && syncToken.trim().isNotEmpty;

  bool get canExportMcp =>
      normalizedServerUrl.isNotEmpty && mcpToken.trim().isNotEmpty;

  String buildMcpStandardUrl() => '$normalizedServerUrl/mcp';

  String buildMcpDirectUrl() =>
      '$normalizedServerUrl/mcp/${Uri.encodeComponent(mcpToken.trim())}';

  String buildMcpJsonConfig() => const JsonEncoder.withIndent('  ').convert({
    'mcpServers': {
      'lumi-ledger': {
        'url': buildMcpStandardUrl(),
        'headers': {'Authorization': 'Bearer ${mcpToken.trim()}'},
      },
    },
  });

  CloudSyncSettings copyWith({
    bool? enabled,
    String? serverUrl,
    String? syncToken,
    String? mcpToken,
    bool? autoSync,
  }) => CloudSyncSettings(
    enabled: enabled ?? this.enabled,
    serverUrl: serverUrl ?? this.serverUrl,
    syncToken: syncToken ?? this.syncToken,
    mcpToken: mcpToken ?? this.mcpToken,
    autoSync: autoSync ?? this.autoSync,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'serverUrl': serverUrl,
    'syncToken': syncToken,
    'mcpToken': mcpToken,
    'autoSync': autoSync,
  };

  factory CloudSyncSettings.fromJson(Map<String, dynamic> map) =>
      CloudSyncSettings(
        enabled: map['enabled'] as bool? ?? false,
        serverUrl: map['serverUrl'] as String? ?? '',
        syncToken: map['syncToken'] as String? ?? '',
        mcpToken: map['mcpToken'] as String? ?? '',
        autoSync: map['autoSync'] as bool? ?? true,
      );
}

class SyncOp {
  final String opId;
  final String opType;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  SyncOp({
    required this.opId,
    required this.opType,
    required this.payload,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'opId': opId,
    'opType': opType,
    'payload': payload,
    'createdAt': createdAt.toIso8601String(),
  };

  Map<String, dynamic> toDbMap() => {
    'op_id': opId,
    'op_type': opType,
    'payload': jsonEncode(payload),
    'created_at': createdAt.toIso8601String(),
  };

  factory SyncOp.fromDbMap(Map<String, dynamic> map) => SyncOp(
    opId: map['op_id'] as String,
    opType: map['op_type'] as String,
    payload: Map<String, dynamic>.from(
      jsonDecode(map['payload'] as String) as Map,
    ),
    createdAt: DateTime.parse(map['created_at'] as String),
  );
}

class SyncConflictItem {
  final String opId;
  final String opType;
  final Map<String, dynamic> payload;
  final String error;
  final DateTime rejectedAt;

  const SyncConflictItem({
    required this.opId,
    required this.opType,
    required this.payload,
    required this.error,
    required this.rejectedAt,
  });

  Map<String, dynamic> toJson() => {
    'opId': opId,
    'opType': opType,
    'payload': payload,
    'error': error,
    'rejectedAt': rejectedAt.toIso8601String(),
  };

  factory SyncConflictItem.fromJson(Map<String, dynamic> map) => SyncConflictItem(
    opId: map['opId'] as String,
    opType: map['opType'] as String,
    payload: Map<String, dynamic>.from(map['payload'] as Map),
    error: map['error'] as String,
    rejectedAt: DateTime.parse(map['rejectedAt'] as String),
  );
}

class CloudConnectionResult {
  final bool ok;
  final String message;
  final int? serverSeq;

  const CloudConnectionResult({
    required this.ok,
    required this.message,
    this.serverSeq,
  });
}
