import 'package:uuid/uuid.dart';

class AiSettings {
  const AiSettings({
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.apiKey = '',
    this.model = 'deepseek-chat',
    this.systemPromptExtra = '',
  });
  final String baseUrl, apiKey, model, systemPromptExtra;

  Map<String, dynamic> toJson() => {
    'baseUrl': baseUrl, 'apiKey': apiKey, 'model': model,
    'systemPromptExtra': systemPromptExtra,
  };
  factory AiSettings.fromJson(Map<String, dynamic> json) => AiSettings(
    baseUrl: json['baseUrl'] as String? ?? const AiSettings().baseUrl,
    apiKey: json['apiKey'] as String? ?? '',
    model: json['model'] as String? ?? const AiSettings().model,
    systemPromptExtra: json['systemPromptExtra'] as String? ?? '',
  );
}

enum PendingToolActionStatus { pending, confirmed, cancelled, failed }

class PendingToolAction {
  PendingToolAction({
    String? id, required this.toolCallId, required this.toolName,
    required this.title, required this.summary, required Map<String,dynamic> arguments,
    this.status = PendingToolActionStatus.pending, this.resultMessage,
  }): id = id ?? const Uuid().v4(), arguments = Map.unmodifiable(arguments);
  final String id, toolCallId, toolName, title, summary;
  final Map<String,dynamic> arguments;
  final PendingToolActionStatus status;
  final String? resultMessage;

  PendingToolAction withStatus(PendingToolActionStatus value, [String? message]) =>
      PendingToolAction(id: id, toolCallId: toolCallId, toolName: toolName,
        title: title, summary: summary, arguments: arguments, status: value,
        resultMessage: message);
}

class ChatAttachment {
  ChatAttachment({String? id, required this.fileName, required this.mimeType,
    required this.base64Data}): id = id ?? const Uuid().v4();
  final String id, fileName, mimeType, base64Data;
}

class ChatMessage {
  ChatMessage({String? id, required this.role, required this.text,
    List<ChatAttachment> attachments = const [], List<PendingToolAction> pendingActions = const [],
    DateTime? createdAt, this.isError = false}):
    id = id ?? const Uuid().v4(), createdAt = createdAt ?? DateTime.now(),
    attachments = List.unmodifiable(attachments), pendingActions = List.unmodifiable(pendingActions) {
    if (!const {'user', 'assistant', 'system'}.contains(role)) {
      throw ArgumentError.value(role, 'role');
    }
  }
  final String id, role, text;
  final List<ChatAttachment> attachments;
  final List<PendingToolAction> pendingActions;
  final DateTime createdAt;
  final bool isError;

  ChatMessage withActions(List<PendingToolAction> actions) => ChatMessage(
    id: id, role: role, text: text, attachments: attachments, pendingActions: actions,
    createdAt: createdAt, isError: isError);
}
