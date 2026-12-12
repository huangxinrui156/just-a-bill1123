import '../../theme/ledger_icons.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:lumi_ledger/ai/openai_ai_service.dart';
import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/lumi_theme.dart';
import '../../widgets/glass/ambient_backdrop.dart';
import '../../widgets/glass/lumi_glass.dart';

Future<void> showSettingsPage(BuildContext context) {
  final ledger = context.read<LedgerProvider>();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ChangeNotifierProvider.value(
        value: ledger,
        child: const SettingsPage(),
      ),
    ),
  );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late TextEditingController _baseUrl, _apiKey, _model, _extra;
  late TextEditingController _cloudUrl, _syncToken, _mcpToken;
  bool _cloudEnabled = false;
  bool _autoSync = true;
  bool _obscure = true;
  bool _obscureCloud = true;
  bool _testing = false;
  bool _testingCloud = false;
  String? _testStatus;
  String? _cloudTestStatus;

  @override
  void initState() {
    super.initState();
    final provider = context.read<LedgerProvider>();
    final s = provider.aiSettings;
    _baseUrl = TextEditingController(text: s.baseUrl);
    _apiKey = TextEditingController(text: s.apiKey);
    _model = TextEditingController(text: s.model);
    _extra = TextEditingController(text: s.systemPromptExtra);

    final cs = provider.cloudSettings;
    _cloudEnabled = cs.enabled;
    _autoSync = cs.autoSync;
    _cloudUrl = TextEditingController(text: cs.serverUrl);
    _syncToken = TextEditingController(text: cs.syncToken);
    _mcpToken = TextEditingController(text: cs.mcpToken);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    _extra.dispose();
    _cloudUrl.dispose();
    _syncToken.dispose();
    _mcpToken.dispose();
    super.dispose();
  }

  CloudSyncSettings _draftCloudSettings() => CloudSyncSettings(
    enabled: _cloudEnabled,
    serverUrl: _cloudUrl.text.trim(),
    syncToken: _syncToken.text.trim(),
    mcpToken: _mcpToken.text.trim(),
    autoSync: _autoSync,
  );

  Future<bool> _trySave(Future<void> Function() save) async {
    try {
      await save();
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法保存到安全存储，请解锁设备后重试')),
        );
      }
      return false;
    }
  }

  Future<void> _saveCloud() async {
    if (!await _trySave(() => context.read<LedgerProvider>().saveCloudSyncSettings(_draftCloudSettings()))) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('云同步与 MCP 配置已保存')));
    }
  }

  Future<void> _testCloud() async {
    if (_testingCloud) return;
    setState(() {
      _testingCloud = true;
      _cloudTestStatus = '正在连接云端...';
    });
    final res = await context.read<LedgerProvider>().testCloudConnection(_draftCloudSettings());
    if (mounted) {
      setState(() {
        _testingCloud = false;
        _cloudTestStatus = res.message;
      });
    }
  }

  Future<void> _syncNow() async {
    final ledger = context.read<LedgerProvider>();
    if (!await _trySave(() => ledger.saveCloudSyncSettings(_draftCloudSettings()))) return;
    final out = await ledger.syncNow(silent: false);
    if (mounted) {
      setState(() {
        _cloudTestStatus = out.ok
            ? (out.message ?? '已同步至最新（序列 #${out.serverSeq}）')
            : (out.message ?? '同步未完成');
      });
    }
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已复制$label')));
    }
  }

  AiSettings _draftSettings() => AiSettings(
    baseUrl: _baseUrl.text.trim(),
    apiKey: _apiKey.text.trim(),
    model: _model.text.trim(),
    systemPromptExtra: _extra.text.trim(),
  );

  Future<void> _saveAi() async {
    if (!await _trySave(() => context.read<LedgerProvider>().saveAiSettings(_draftSettings()))) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('AI 配置已保存')));
    }
  }

  Future<void> _testAi() async {
    if (_testing) {
      return;
    }
    setState(() {
      _testing = true;
      _testStatus = '正在测试连接...';
    });
    final (ok, msg) = await OpenAiAiService().testConnection(_draftSettings());
    if (mounted) {
      setState(() {
        _testing = false;
        _testStatus = ok ? '连接成功：$msg' : '连接失败：$msg';
      });
    }
  }

  void _applyPreset(String url, String model) {
    setState(() {
      _baseUrl.text = url;
      _model.text = model;
    });
  }

  Future<void> _addCategory(BuildContext context) async {
    final nameCtrl = TextEditingController();
    String? selectedIcon;
    var isFood = true;
    var isIncome = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          scrollable: true,
          title: const Text('新增分类'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '分类名称'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(selectedIcon == null ? Icons.auto_awesome_rounded
                    : ledgerIcons[selectedIcon]!.icon, color: lumiOverviewAccent),
                title: Text(ledgerIcons[selectedIcon]?.label ?? '自动匹配图标'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final key = await _pickLedgerIcon(ctx);
                  if (key != null && ctx.mounted) {
                    setLocal(() => selectedIcon = key.isEmpty ? null : key);
                  }
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('收入分类'),
                value: isIncome,
                onChanged: (v) => setLocal(() {
                  isIncome = v;
                  if (v) {
                    isFood = false;
                  }
                }),
              ),
              if (!isIncome)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('计入「当日饮食支出」'),
                  value: isFood,
                  onChanged: (v) => setLocal(() => isFood = v),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) {
                  return;
                }
                await context.read<LedgerProvider>().saveCategory(
                  Category(
                    name: name,
                    isFood: isFood,
                    isIncome: isIncome,
                    iconKey: selectedIcon != null ? 'lumi:$selectedIcon' : isIncome ? 'salary' : (isFood ? 'food' : 'category'),
                    themeKey: isIncome ? 'salary' : (isFood ? 'food' : 'other'),
                    sortOrder: 99,
                  ),
                );
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportJson() async {
    final exported = await context.read<LedgerProvider>().repository.storage.exportAllAsJson();
    final jsonText = const JsonEncoder.withIndent('  ').convert(exported);
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已将全部账本 JSON 复制到剪贴板')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFF788EA2),
      body: AmbientBackdrop.wallet(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            children: [
              Row(
                children: [
                  LumiGlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    label: '返回',
                    color: Colors.white,
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    '设置与 AI 配置',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LumiGlassSurface(
                radius: 24,
                tint: const Color(0x88FFFFFF),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '内置 AI 接口 (OpenAI 兼容协议)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: lumiInk),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ActionChip(
                          label: const Text('DeepSeek'),
                          onPressed: () => _applyPreset('https://api.deepseek.com/v1', 'deepseek-chat'),
                        ),
                        ActionChip(
                          label: const Text('OpenAI'),
                          onPressed: () => _applyPreset('https://api.openai.com/v1', 'gpt-4o-mini'),
                        ),
                        ActionChip(
                          label: const Text('Gemini 兼容'),
                          onPressed: () => _applyPreset(
                            'https://generativelanguage.googleapis.com/v1beta/openai',
                            'gemini-2.5-flash',
                          ),
                        ),
                        ActionChip(
                          label: const Text('硅基流动'),
                          onPressed: () => _applyPreset(
                            'https://api.siliconflow.cn/v1',
                            'Qwen/Qwen2.5-72B-Instruct',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _baseUrl,
                      decoration: const InputDecoration(
                        labelText: 'Base URL',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _apiKey,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _model,
                      decoration: const InputDecoration(
                        labelText: 'Model',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _extra,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: '附加偏好提示词 (可选)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: _saveAi,
                            child: const Text('保存配置'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: _testing ? null : _testAi,
                          child: Text(_testing ? '测试中...' : '测试连接'),
                        ),
                      ],
                    ),
                    if (_testStatus != null) ...[
                      const SizedBox(height: 8),
                      Text(_testStatus!, style: const TextStyle(fontSize: 12, color: lumiInk)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LumiGlassSurface(
                radius: 24,
                tint: const Color(0x88FFFFFF),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '消费分类与「饮食」归类',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: lumiInk),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _addCategory(context),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('新增'),
                        ),
                      ],
                    ),
                    const Text(
                      '点击左侧图标可更换样式。开启右侧开关，将该分类计入当日饮食支出。',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B6560)),
                    ),
                    const SizedBox(height: 8),
                    for (final c in ledger.categories.where((c) => !c.isIncome))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: IconButton(
                          tooltip: '更换图标',
                          icon: Icon(categoryIcon(c), color: Color(c.colorHex)),
                          onPressed: () async {
                            final key = await _pickLedgerIcon(context);
                            if (key == null || !context.mounted) return;
                            final fallback = DefaultCategories.all().where((item) => item.id == c.id).firstOrNull?.iconKey;
                            await ledger.saveCategory(c.copyWith(iconKey: key.isEmpty
                                ? fallback ?? (c.isFood ? 'food' : 'category')
                                : 'lumi:$key'));
                          },
                        ),
                        title: Text(c.name),
                        subtitle: Text(c.isFood ? '计入饮食支出' : '计入其他支出', style: const TextStyle(fontSize: 11)),
                        onTap: () => ledger.saveCategory(
                          c.copyWith(isFood: !c.isFood, themeKey: !c.isFood ? 'food' : c.themeKey),
                        ),
                        trailing: Switch(
                          value: c.isFood,
                          onChanged: (v) => ledger.saveCategory(
                            c.copyWith(isFood: v, themeKey: v ? 'food' : c.themeKey),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LumiGlassSurface(
                radius: 24,
                tint: const Color(0x88FFFFFF),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '演示数据与备份',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: lumiInk),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('清空演示数据？'),
                                content: const Text('将移除初始预置的演示账单、账户和目标，你手动或 AI 记下的真实账单会完整保留。'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('取消'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('确认清空'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true && context.mounted) {
                              await ledger.clearDemoData();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('已清空演示数据，你的真实记录已保留')),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                          label: const Text('一键清空演示数据'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await ledger.reseedDemoData();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('已重新生成 30 天演示账单')),
                              );
                            }
                          },
                          icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                          label: const Text('重新生成演示数据'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _exportJson,
                          icon: const Icon(Icons.copy_all_rounded, size: 18),
                          label: const Text('复制账本 JSON'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LumiGlassSurface(
                radius: 24,
                tint: const Color(0x88FFFFFF),
                padding: const EdgeInsets.all(16),
                child: Builder(
                  builder: (context) {
                    final draftCloud = _draftCloudSettings();
                    final phaseLabel = switch (ledger.syncPhase) {
                      CloudSyncPhase.syncing => '正在同步...',
                      CloudSyncPhase.success => '已同步',
                      CloudSyncPhase.offline => '离线暂存 (${ledger.pendingSyncOpCount})',
                      CloudSyncPhase.error => '同步受阻',
                      CloudSyncPhase.idle => ledger.pendingSyncOpCount > 0
                          ? '待同步 (${ledger.pendingSyncOpCount})'
                          : (_cloudEnabled ? '就绪' : '未启用'),
                    };
                    final phaseColor = switch (ledger.syncPhase) {
                      CloudSyncPhase.success => const Color(0xFF287D57),
                      CloudSyncPhase.offline => const Color(0xFFAA7324),
                      CloudSyncPhase.error => const Color(0xFFC24638),
                      _ => lumiAccent,
                    };
                    final lastAt = ledger.lastSyncedAt;
                    final lastAtText = lastAt == null
                        ? '尚未同步'
                        : '${lastAt.month}/${lastAt.day} ${lastAt.hour.toString().padLeft(2, '0')}:${lastAt.minute.toString().padLeft(2, '0')}';

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.hub_outlined, color: lumiAccent, size: 20),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                '云端同步 & 远程 MCP',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: lumiInk),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: phaseColor.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                phaseLabel,
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: phaseColor),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '上次同步：$lastAtText · 待上传变更：${ledger.pendingSyncOpCount} 条',
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF5D636B)),
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('开启云端同步'),
                          subtitle: const Text('离线可正常记账，联网后自动同步（演示数据绝不上传）', style: TextStyle(fontSize: 11)),
                          value: _cloudEnabled,
                          onChanged: (v) => setState(() => _cloudEnabled = v),
                        ),
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('全自动无感同步'),
                          subtitle: const Text('打开 App、切回前台或记账后自动静默同步', style: TextStyle(fontSize: 11)),
                          value: _autoSync,
                          onChanged: (v) => setState(() => _autoSync = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _cloudUrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Cloudflare Worker 地址',
                            hintText: 'https://lumi-ledger-cloud.<你的子域>.workers.dev',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _syncToken,
                          obscureText: _obscureCloud,
                          decoration: InputDecoration(
                            labelText: '手机同步密钥 (SYNC_TOKEN)',
                            isDense: true,
                            suffixIcon: IconButton(
                              onPressed: () => setState(() => _obscureCloud = !_obscureCloud),
                              icon: Icon(_obscureCloud ? Icons.visibility : Icons.visibility_off),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _mcpToken,
                          obscureText: _obscureCloud,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: '外部 AI MCP 密钥 (MCP_TOKEN)',
                            hintText: '供 DSH Go / Dot / Muse 接入（可留空只用同步）',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton(onPressed: _saveCloud, child: const Text('保存配置')),
                            OutlinedButton(
                              onPressed: _testingCloud ? null : _testCloud,
                              child: Text(_testingCloud ? '连接中...' : '测试连接'),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: ledger.syncPhase == CloudSyncPhase.syncing ? null : _syncNow,
                              icon: const Icon(Icons.sync_rounded, size: 17),
                              label: const Text('立即同步'),
                            ),
                          ],
                        ),
                        if (_cloudTestStatus != null || ledger.lastSyncError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _cloudTestStatus ?? ledger.lastSyncError!,
                            style: const TextStyle(fontSize: 12, color: lumiInk),
                          ),
                        ],
                        if (ledger.syncConflicts.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0x1AC24638),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0x40C24638)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '待处理冲突 (${ledger.syncConflicts.length})',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFA23327),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final conflict in ledger.syncConflicts)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${conflict.opType}：${conflict.error}',
                                            style: const TextStyle(fontSize: 11.5, color: lumiInk),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => ledger.retrySyncConflict(conflict.opId),
                                          child: const Text('重试'),
                                        ),
                                        TextButton(
                                          onPressed: () => ledger.dismissSyncConflict(conflict.opId),
                                          child: const Text('忽略'),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (draftCloud.canExportMcp) ...[
                          const Divider(height: 22),
                          const Text(
                            '外部 AI（DSH Go / Dot / Muse）接入配置',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: lumiInk),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '支持 Header 的客户端请复制标准 MCP 配置；仅支持单个网址的手机端 AI 请直接粘贴免 Header 专属地址。',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF5D636B), height: 1.4),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _copyText(draftCloud.buildMcpJsonConfig(), '标准 MCP JSON 配置'),
                                icon: const Icon(Icons.code_rounded, size: 17),
                                label: const Text('复制标准 MCP 配置'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _copyText(draftCloud.buildMcpDirectUrl(), '免 Header 专属地址'),
                                icon: const Icon(Icons.link_rounded, size: 17),
                                label: const Text('复制免 Header 地址'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> _pickLedgerIcon(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * .65,
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.auto_awesome_rounded),
            title: const Text('自动匹配图标'),
            onTap: () => Navigator.pop(ctx, ''),
          ),
          Expanded(
            child: GridView.extent(
              maxCrossAxisExtent: 92,
              mainAxisExtent: 76,
              padding: const EdgeInsets.all(8),
              children: [
                for (final entry in ledgerIcons.entries)
                  InkWell(
                    onTap: () => Navigator.pop(ctx, entry.key),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(entry.value.icon, size: 25, color: lumiOverviewAccent),
                      const SizedBox(height: 5),
                      Text(entry.value.label, maxLines: 1, style: const TextStyle(fontSize: 12)),
                    ]),
                  ),
              ],
            ),
          ),
        ]),
      ),
    ),
  );
}
