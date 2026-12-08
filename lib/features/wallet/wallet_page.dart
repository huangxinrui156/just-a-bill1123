import 'package:lumi_ledger/data/models/models.dart';
import 'package:lumi_ledger/state/ledger_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/lumi_theme.dart';
import '../../widgets/glass/ambient_backdrop.dart';
import '../../widgets/glass/lumi_glass.dart';
import '../settings/settings_page.dart';
import '../transaction/transaction_editor_sheet.dart';

class WalletPage extends StatelessWidget {
  const WalletPage({super.key, this.onAiPressed});
  final VoidCallback? onAiPressed;

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<LedgerProvider>();
    final total = ledger.totalBalance;

    return Material(
      color: Colors.transparent,
      child: AmbientBackdrop.wallet(
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 18, 12),
                      child: Row(
                        children: [
                          const Text(
                            '钱包',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          LumiGlassIconButton(
                            icon: Icons.settings_outlined,
                            label: '设置',
                            onPressed: () => showSettingsPage(context),
                          ),
                          const SizedBox(width: 8),
                          LumiGlassIconButton(
                            icon: Icons.add,
                            label: '新增账户或目标',
                            onPressed: () => _showQuickMenu(context, ledger),
                          ),
                          const SizedBox(width: 8),
                          LumiGlassIconButton(
                            icon: Icons.smart_toy_outlined,
                            label: 'AI 记账',
                            onPressed: onAiPressed ?? () {},
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: LumiGlassSurface(
                        radius: 26,
                        tint: const Color(0x8AFFFFFF),
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  '剩余总余额',
                                  style: TextStyle(
                                    color: Color(0xFF5D6570),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0x20326CB4),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${ledger.accounts.length} 个资金账户',
                                    style: const TextStyle(
                                      color: lumiAccent,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LumiMoney(total, size: 34, color: lumiInk),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: () => showTransactionEditorSheet(context),
                                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                                  label: const Text('记一笔'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _showAccountEditor(context, ledger),
                                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 17),
                                  label: const Text('添账户'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _showGoalEditor(context, ledger),
                                  icon: const Icon(Icons.flag_outlined, size: 17),
                                  label: const Text('定目标'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
                      child: Text(
                        '资金存放',
                        style: TextStyle(
                          color: lumiInk,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    sliver: SliverGrid(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.44,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final acc = ledger.accounts[index];
                          final base = Color(acc.colorHex);
                          final share = total > 0 ? ((acc.balance / total) * 100).clamp(0, 100) : 0.0;
                          return InkWell(
                            borderRadius: BorderRadius.circular(22),
                            onTap: () => _showAccountActions(context, ledger, acc),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    base.withValues(alpha: .90),
                                    Color.lerp(base, Colors.white, .28)!,
                                  ],
                                ),
                                border: Border.all(color: Colors.white54),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x22000000),
                                    blurRadius: 12,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: .22),
                                          borderRadius: BorderRadius.circular(9),
                                        ),
                                        child: Icon(
                                          lumiIconForKey(acc.iconKey),
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          acc.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  LumiMoney(acc.balance, size: 20, color: Colors.white),
                                  const SizedBox(height: 2),
                                  Text(
                                    '占比 ${share.toStringAsFixed(0)}% · 轻点校准',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: .82),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        childCount: ledger.accounts.length,
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
                      child: Row(
                        children: [
                          const Text(
                            '目标存款',
                            style: TextStyle(
                              color: lumiInk,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => _showGoalEditor(context, ledger),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('新建目标'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (ledger.goals.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(14, 0, 14, 120),
                        child: LumiGlassSurface(
                          radius: 22,
                          tint: Color(0x78FFFFFF),
                          padding: EdgeInsets.all(20),
                          child: Center(
                            child: Text('暂未设置存款目标，点击右上角「新建目标」开始攒钱'),
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 120),
                      sliver: SliverList.separated(
                        itemCount: ledger.goals.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final goal = ledger.goals[index];
                          final current = ledger.goalCurrentAmount(goal);
                          final progress = ledger.goalProgress(goal);
                          final remain = (goal.targetAmount - current).clamp(0.0, double.infinity);
                          final badge = switch (goal.trackingMode) {
                            GoalTrackingMode.totalBalance => '总余额联动',
                            GoalTrackingMode.linkedAccount => '绑定账户',
                            GoalTrackingMode.manual => '独立存钱罐',
                          };
                          final accent = Color(goal.colorHex);

                          return InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => _showGoalEditor(context, ledger, existing: goal),
                            child: LumiGlassSurface(
                              radius: 24,
                              tint: const Color(0x88FFFFFF),
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: .15),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          lumiIconForKey(goal.iconKey),
                                          color: accent,
                                          size: 19,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              goal.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                                color: lumiInk,
                                              ),
                                            ),
                                            Text(
                                              badge,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: accent,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '${(progress * 100).toStringAsFixed(0)}%',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: lumiFigures,
                                          color: accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: LinearProgressIndicator(
                                      value: progress,
                                      minHeight: 8,
                                      backgroundColor: const Color(0x1E000000),
                                      valueColor: AlwaysStoppedAnimation(accent),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '已存 ¥${current.toStringAsFixed(0)} / 目标 ¥${goal.targetAmount.toStringAsFixed(0)} · 还差 ¥${remain.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontFeatures: lumiFigures,
                                            color: Color(0xFF595450),
                                          ),
                                        ),
                                      ),
                                      if (goal.trackingMode == GoalTrackingMode.manual)
                                        FilledButton.tonal(
                                          onPressed: () => _showDepositDialog(context, ledger, goal),
                                          child: const Text('+ 存入一笔', style: TextStyle(fontSize: 12)),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showQuickMenu(BuildContext context, LedgerProvider ledger) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('新增资金账户'),
              onTap: () {
                Navigator.pop(ctx);
                _showAccountEditor(context, ledger);
              },
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('新增存款目标'),
              onTap: () {
                Navigator.pop(ctx);
                _showGoalEditor(context, ledger);
              },
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('账户互转 / 记一笔'),
              onTap: () {
                Navigator.pop(ctx);
                showTransactionEditorSheet(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showAccountActions(BuildContext context, LedgerProvider ledger, Account acc) {
    final balCtrl = TextEditingController(text: acc.balance.toStringAsFixed(2));
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${acc.name} · 余额校准'),
        content: TextField(
          controller: balCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: '当前真实余额 (¥)', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ledger.deleteAccount(acc.id);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                }
              }
            },
            child: const Text('删除账户', style: TextStyle(color: Colors.red)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              final next = double.tryParse(balCtrl.text.trim());
              if (next == null || !next.isFinite || next < 0) {
                return;
              }
              await ledger.calibrateAccountBalance(acc.id, next);
              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
            },
            child: const Text('保存余额'),
          ),
        ],
      ),
    );
  }

  void _showAccountEditor(BuildContext context, LedgerProvider ledger) {
    final nameCtrl = TextEditingController();
    final balCtrl = TextEditingController(text: '0');
    var type = AccountType.bankCard;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('新增账户'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '账户名称（如 建行卡）'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: balCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '初始余额 (¥)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<AccountType>(
                initialValue: type,
                decoration: const InputDecoration(labelText: '账户类型'),
                items: const [
                  DropdownMenuItem(value: AccountType.wechat, child: Text('微信')),
                  DropdownMenuItem(value: AccountType.alipay, child: Text('支付宝')),
                  DropdownMenuItem(value: AccountType.bankCard, child: Text('银行卡')),
                  DropdownMenuItem(value: AccountType.cash, child: Text('现金')),
                  DropdownMenuItem(value: AccountType.other, child: Text('其他')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setLocal(() => type = v);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final bal = double.tryParse(balCtrl.text.trim()) ?? 0;
                if (name.isEmpty || bal < 0) {
                  return;
                }
                final color = switch (type) {
                  AccountType.wechat => 0xFF398C60,
                  AccountType.alipay => 0xFF2D6CC4,
                  AccountType.bankCard => 0xFF34477B,
                  AccountType.cash => 0xFF8C6E4F,
                  AccountType.other => 0xFF5D6B7D,
                };
                final iconKey = switch (type) {
                  AccountType.wechat => 'wechat',
                  AccountType.alipay => 'alipay',
                  AccountType.bankCard => 'bank',
                  AccountType.cash => 'cash',
                  AccountType.other => 'wallet',
                };
                await ledger.saveAccount(
                  Account(
                    name: name,
                    type: type,
                    balance: bal,
                    colorHex: color,
                    iconKey: iconKey,
                    sortOrder: ledger.accounts.length + 1,
                  ),
                );
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
  }

  void _showGoalEditor(BuildContext context, LedgerProvider ledger, {SavingsGoal? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final targetCtrl = TextEditingController(
      text: existing != null ? existing.targetAmount.toStringAsFixed(0) : '',
    );
    var mode = existing?.trackingMode ?? GoalTrackingMode.totalBalance;
    String? linkedId = existing?.linkedAccountId ?? ledger.accounts.firstOrNull?.id;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? '新建存款目标' : '编辑存款目标'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: '目标名称（如 换新手机）'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: targetCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '目标金额 (¥)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<GoalTrackingMode>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: '计算方式'),
                items: const [
                  DropdownMenuItem(value: GoalTrackingMode.totalBalance, child: Text('按总余额自动计算')),
                  DropdownMenuItem(value: GoalTrackingMode.linkedAccount, child: Text('绑定单个账户自动计算')),
                  DropdownMenuItem(value: GoalTrackingMode.manual, child: Text('独立存钱罐（手动存入）')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setLocal(() => mode = v);
                  }
                },
              ),
              if (mode == GoalTrackingMode.linkedAccount && ledger.accounts.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: linkedId,
                  decoration: const InputDecoration(labelText: '绑定账户'),
                  items: [
                    for (final a in ledger.accounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setLocal(() => linkedId = v),
                ),
              ],
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await ledger.deleteGoal(existing.id);
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                  }
                },
                child: const Text('删除', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final target = double.tryParse(targetCtrl.text.trim());
                if (name.isEmpty || target == null || target <= 0) {
                  return;
                }
                await ledger.saveGoal(
                  SavingsGoal(
                    id: existing?.id,
                    name: name,
                    targetAmount: target,
                    currentManualAmount: existing?.currentManualAmount ?? 0,
                    trackingMode: mode,
                    linkedAccountId: mode == GoalTrackingMode.linkedAccount ? linkedId : null,
                    colorHex: existing?.colorHex ?? 0xFF326CB4,
                    iconKey: existing?.iconKey ?? 'savings',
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

  void _showDepositDialog(BuildContext context, LedgerProvider ledger, SavingsGoal goal) {
    final amtCtrl = TextEditingController();
    String? fromId;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('存入「${goal.name}」'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '存入金额 (¥)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: fromId,
                decoration: const InputDecoration(labelText: '扣款来源（可选）'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('仅记录存入，不扣账户余额')),
                  for (final a in ledger.accounts)
                    DropdownMenuItem<String?>(value: a.id, child: Text('从 ${a.name} 划转')),
                ],
                onChanged: (v) => setLocal(() => fromId = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text.trim());
                if (amt == null || amt <= 0) {
                  return;
                }
                await ledger.depositToManualGoal(goal.id, amt, fromAccountId: fromId);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('存入'),
            ),
          ],
        ),
      ),
    );
  }
}
