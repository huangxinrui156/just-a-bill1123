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
  bool _obscure = true;
  bool _testing = false;
  String? _testStatus;

  @override
  void initState() {
    super.initState();
    final s = context.read<LedgerProvider>().aiSettings;
    _baseUrl = TextEditingController(text: s.baseUrl);
    _apiKey = TextEditingController(text: s.apiKey);
    _model = TextEditingController(text: s.model);
    _extra = TextEditingController(text: s.systemPromptExtra);
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    _extra.dispose();
    super.dispose();
  }

  AiSettings _draftSettings() => AiSettings(
    baseUrl: _baseUrl.text.trim(),
    apiKey: _apiKey.text.trim(),
    model: _model.text.trim(),
    systemPromptExtra: _extra.text.trim(),
  );

  Future<void> _saveAi() async {
    await context.read<LedgerProvider>().saveAiSettings(_draftSettings());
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
    var isFood = true;
    var isIncome = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('新增分类'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '分类名称'),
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
                    iconKey: isIncome ? 'salary' : (isFood ? 'food' : 'category'),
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
                      '开启「饮食」开关的分类会自动汇总至概览页第一行「当日饮食支出」大卡。',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B6560)),
                    ),
                    const SizedBox(height: 8),
                    for (final c in ledger.categories.where((c) => !c.isIncome))
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(lumiIconForKey(c.iconKey), color: Color(c.colorHex)),
                        title: Text(c.name),
                        subtitle: Text(c.isFood ? '计入饮食支出' : '计入其他支出', style: const TextStyle(fontSize: 11)),
                        value: c.isFood,
                        onChanged: (v) => ledger.saveCategory(
                          c.copyWith(isFood: v, themeKey: v ? 'food' : c.themeKey),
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
                tint: const Color(0x70E7EEF9),
                padding: const EdgeInsets.all(16),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.hub_outlined, color: lumiAccent, size: 20),
                        SizedBox(width: 8),
                        Text(
                          '二期扩展就绪：云端同步 & 远程 MCP',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: lumiInk),
                        ),
                      ],
                    ),
                    SizedBox(height: 6),
                    Text(
                      '所有账单与账户均已预留 UUID、更新时间与同步状态字段，并与内置 AI 共用统一的工具协议，后续可直接挂载远程 MCP 服务供 DSH Go 等外部 Agent 连接读写。',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF4F555E), height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
