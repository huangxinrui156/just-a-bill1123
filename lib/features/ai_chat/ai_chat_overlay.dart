import 'dart:convert';
import 'dart:ui';

import 'package:image_picker/image_picker.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ai_chat_provider.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/card_theme_registry.dart';
import '../../theme/lumi_theme.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../../widgets/glass/notched_ticket.dart';
import '../settings/settings_page.dart';

Future<void> showAiChatOverlay(BuildContext context) {
  final ledger = context.read<LedgerProvider>();
  final chat = context.read<AiChatProvider>();
  return Navigator.of(context).push<void>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: ledger),
          ChangeNotifierProvider.value(value: chat),
        ],
        child: const AiChatOverlay(),
      ),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
        child: child,
      ),
    ),
  );
}

class AiChatOverlay extends StatefulWidget {
  const AiChatOverlay({super.key});

  @override
  State<AiChatOverlay> createState() => _AiChatOverlayState();
}

class _AiChatOverlayState extends State<AiChatOverlay> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const _prompts = [
    '中午吃牛肉面 28 元走微信',
    '帮我查一下今天和这周饮食花了多少',
    '把今天最后一笔消费改成 35 元',
    '把 500 元存入川西旅行基金',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pickImage(AiChatProvider chat) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        imageQuality: 85,
      );
      if (picked == null) {
        return;
      }
      final bytes = await picked.readAsBytes();
      final lower = picked.name.toLowerCase();
      final mime = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
      chat.addAttachment(
        ChatAttachment(
          fileName: picked.name,
          mimeType: mime,
          base64Data: base64Encode(bytes),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('图片读取失败：$e')));
      }
    }
  }

  Future<void> _send(AiChatProvider chat, [String? preset]) async {
    final text = preset ?? _input.text;
    if (text.trim().isEmpty && chat.pendingAttachments.isEmpty) {
      return;
    }
    if (preset == null) {
      _input.clear();
    }
    await chat.sendMessage(text);
    if (mounted && _scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final chat = context.watch<AiChatProvider>();
    final missingKey = ledger.aiSettings.apiKey.trim().isEmpty;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 7.5, sigmaY: 7.5),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x18FFFFFF),
                    Color(0x26F6F8FC),
                    Color(0x32EEF2F8),
                  ],
                ),
              ),
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: LumiGlassSurface(
                        radius: 26,
                        tint: const Color(0x52FFFFFF),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: lumiCalendarAccent.withValues(alpha: .16),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.auto_awesome_rounded, color: lumiCalendarAccent, size: 17),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '琉璃 AI 助手',
                                    style: TextStyle(
                                      color: lumiInk,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => showSettingsPage(context),
                                    child: Text(
                                      missingKey ? '未配置 Key · 点击设置' : ledger.aiSettings.model,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: missingKey ? const Color(0xFFB33925) : const Color(0xFF4F5762),
                                        fontWeight: missingKey ? FontWeight.w600 : FontWeight.w400,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: '设置',
                              onPressed: () => showSettingsPage(context),
                              icon: const Icon(Icons.settings_outlined, color: lumiInk, size: 20),
                            ),
                            IconButton(
                              tooltip: '清空对话',
                              onPressed: chat.messages.isEmpty ? null : chat.clearMessages,
                              icon: const Icon(Icons.delete_sweep_outlined, color: lumiInk, size: 20),
                            ),
                            IconButton(
                              tooltip: '关闭浮层',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.close_rounded, color: lumiInk, size: 22),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (missingKey)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: LumiGlassSurface(
                          radius: 18,
                          tint: const Color(0x78FFF5EF),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              const Icon(Icons.key_rounded, color: Color(0xFFC25838), size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  '配置 OpenAI / DeepSeek / Gemini API Key 后即可对话记账与改账单',
                                  style: TextStyle(fontSize: 12, color: lumiInk),
                                ),
                              ),
                              TextButton(
                                onPressed: () => showSettingsPage(context),
                                child: const Text('去设置'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      child: chat.messages.isEmpty
                          ? ListView(
                              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
                              children: [
                                LumiGlassSurface(
                                  radius: 26,
                                  tint: const Color(0x88FFFFFF),
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '你好！我是你的透明玻璃记账搭档',
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          color: lumiInk,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      const Text(
                                        '你可以直接跟我聊消费、上传支付截图或小票，我会先整理出票据确认卡，经你轻点「确认执行」后再写入账本。',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF4F545C),
                                          height: 1.5,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: _prompts
                                            .map(
                                              (p) => ActionChip(
                                                backgroundColor: const Color(0xB8FFFFFF),
                                                label: Text(p, style: const TextStyle(fontSize: 12.5)),
                                                onPressed: () => _send(chat, p),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              itemCount: chat.messages.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, index) => _ChatMessageTile(
                                message: chat.messages[index],
                                onConfirm: (actionId) => chat.confirmAction(chat.messages[index].id, actionId),
                                onCancel: (actionId) => chat.cancelAction(chat.messages[index].id, actionId),
                              ),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (chat.pendingAttachments.isNotEmpty)
                            SizedBox(
                              height: 66,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: chat.pendingAttachments.length,
                                separatorBuilder: (_, _) => const SizedBox(width: 8),
                                itemBuilder: (context, i) {
                                  final att = chat.pendingAttachments[i];
                                  return Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image.memory(
                                          base64Decode(att.base64Data),
                                          width: 60,
                                          height: 60,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      Positioned(
                                        right: 0,
                                        top: 0,
                                        child: InkWell(
                                          onTap: () => chat.removeAttachment(att.id),
                                          child: Container(
                                            padding: const EdgeInsets.all(2),
                                            decoration: const BoxDecoration(
                                              color: Colors.black54,
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.close, size: 14, color: Colors.white),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          LumiGlassSurface(
                            radius: 28,
                            tint: const Color(0x90FFFFFF),
                            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: '上传小票或支付截图',
                                  onPressed: chat.isSending ? null : () => _pickImage(chat),
                                  icon: const Icon(Icons.add_photo_alternate_outlined, color: lumiInk),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: _input,
                                    minLines: 1,
                                    maxLines: 4,
                                    textInputAction: TextInputAction.send,
                                    onSubmitted: (_) => _send(chat),
                                    decoration: const InputDecoration(
                                      hintText: '说说你花了什么，或发截图让我记账...',
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    shape: const CircleBorder(),
                                    padding: const EdgeInsets.all(11),
                                    backgroundColor: lumiCalendarAccent,
                                  ),
                                  onPressed: chat.isSending ? null : () => _send(chat),
                                  child: chat.isSending
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 20),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ),
          ),
        ],
      ),
    );
  }
}

class _ChatMessageTile extends StatelessWidget {
  const _ChatMessageTile({
    required this.message,
    required this.onConfirm,
    required this.onCancel,
  });
  final ChatMessage message;
  final ValueChanged<String> onConfirm, onCancel;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .84),
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (message.attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  children: message.attachments
                      .map(
                        (att) => ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            base64Decode(att.base64Data),
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            if (message.text.isNotEmpty)
              LumiGlassSurface(
                radius: 20,
                tint: isUser
                    ? const Color(0x90CBE0F8)
                    : (message.isError ? const Color(0x94FCE4E2) : const Color(0x8EFFFFFF)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Text(
                  message.text,
                  style: const TextStyle(color: lumiInk, fontSize: 14, height: 1.45),
                ),
              ),
            for (final action in message.pendingActions)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  height: action.status == PendingToolActionStatus.pending ? 142 : 112,
                  child: NotchedTicketCard(
                    theme: ticketThemeFor('transfer'),
                    dividerFraction: .60,
                    top: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.receipt_long_rounded, size: 16, color: lumiAccent),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  action.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: lumiInk,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            action.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF4F545C)),
                          ),
                        ],
                      ),
                    ),
                    bottom: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: action.status == PendingToolActionStatus.pending
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () => onCancel(action.id),
                                  child: const Text('取消'),
                                ),
                                const SizedBox(width: 6),
                                FilledButton(
                                  onPressed: () => onConfirm(action.id),
                                  child: const Text('确认执行'),
                                ),
                              ],
                            )
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                action.resultMessage ?? action.status.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: action.status == PendingToolActionStatus.confirmed
                                      ? const Color(0xFF287D57)
                                      : const Color(0xFF7B736C),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
