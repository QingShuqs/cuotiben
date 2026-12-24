enum AiConversationRole { user, assistant }

class AiConversationMessage {
  const AiConversationMessage({
    required this.id,
    required this.questionId,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String questionId;
  final AiConversationRole role;
  final String content;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'questionId': questionId,
        'role': role.name,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  /// 容错解析：role 认不出来时退化为 user，时间解析失败取当前时间，
  /// 避免一个坏字段让整包追问记录都导入不了。
  static AiConversationMessage fromJson(Map<String, dynamic> json) {
    final String rawRole = json['role']?.toString() ?? '';
    final AiConversationRole role = AiConversationRole.values.firstWhere(
      (r) => r.name == rawRole,
      orElse: () => AiConversationRole.user,
    );
    return AiConversationMessage(
      id: json['id'] as String? ?? '',
      questionId: json['questionId'] as String? ?? '',
      role: role,
      content: json['content'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
