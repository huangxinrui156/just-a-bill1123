import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../ai/ledger_tool_executor.dart';
import '../ai/openai_ai_service.dart';
import '../data/models/models.dart';
import 'ledger_provider.dart';

class AiChatProvider extends ChangeNotifier {
  AiChatProvider(this.ledger,{AiServiceClient? client,LedgerToolExecutor? executor}):
    _client=client??OpenAiAiService(),_executor=executor??LedgerToolExecutor(ledger);
  final LedgerProvider ledger;
  final AiServiceClient _client;
  final LedgerToolExecutor _executor;
  final List<ChatMessage> _messages=[];
  final List<ChatAttachment> _attachments=[];
  final Set<String> _confirming={};
  List<ChatMessage> get messages=>List.unmodifiable(_messages);
  List<ChatAttachment> get pendingAttachments=>List.unmodifiable(_attachments);
  bool _sending=false;
  bool get isSending=>_sending;

  void addAttachment(ChatAttachment attachment){
    _attachments.add(attachment);
    notifyListeners();
  }
  void removeAttachment(String id){
    _attachments.removeWhere((a)=>a.id==id);
    notifyListeners();
  }
  void clearMessages(){
    _messages.clear();
    _attachments.clear();
    notifyListeners();
  }

  Future<void> sendMessage(String text) async {
    if(_sending || (text.trim().isEmpty && _attachments.isEmpty)) return;
    _sending=true;
    _messages.add(ChatMessage(role:'user',text:text.trim(),attachments:_attachments));
    _attachments.clear();
    notifyListeners();
    final settings=ledger.aiSettings;
    if (settings.apiKey.trim().isEmpty && _client is OpenAiAiService) {
      _messages.add(ChatMessage(
        role:'assistant',
        text:'还没有配置 AI 接口密钥哦～请先轻点右上角设置图标或上方「去设置」，填入 DeepSeek / OpenAI / Gemini 等 API Key 后就能开始对话记账和修改账单啦。',
      ));
      _sending=false;
      notifyListeners();
      return;
    }
    final cards=<PendingToolAction>[];
    final fragments=<String>[];
    var error=false;
    try {
      final history=<ChatJson>[
        {'role':'system','content':OpenAiAiService.systemPrompt(settings,DateTime.now())},
        ..._messages.where((m)=>!m.isError || m.pendingActions.isNotEmpty).map(OpenAiAiService.messageContent),
      ];
      for(var step=0;step<6;step++){
        final reply=await _client.complete(settings,history,tools:LedgerToolExecutor.tools);
        final content=reply['content'] as String?;
        if(content!=null && content.trim().isNotEmpty) fragments.add(content.trim());
        final calls=reply['tool_calls'] as List? ?? [];
        if(calls.isEmpty) break;
        history.add({...reply,'role':'assistant'});
        for(final item in calls){
          final call=item as ChatJson;
          final id=call['id'] as String;
          String result;
          try {
            final function=call['function'] as ChatJson;
            final name=function['name'] as String;
            final args=jsonDecode(function['arguments'] as String) as ChatJson;
            if(_executor.isMutating(name)){
              if(!cards.any((a)=>a.toolCallId==id))cards.add(_executor.previewAction(id,name,args));
              result='已生成操作确认卡，等待用户确认执行';
            } else {
              result=jsonEncode(await _executor.executeReadOnly(name,args));
            }
          } catch(e){result=jsonEncode({'error':e.toString()});}
          history.add({'role':'tool','tool_call_id':id,'content':result});
        }
        if(step==5) fragments.add('已达到本轮工具调用上限。');
      }
      if(cards.isNotEmpty && !fragments.any((s)=>s.contains('确认执行'))) fragments.add('请核对卡片并轻点[确认执行]。');
    } catch(e){
      error=true;
      fragments.add('请求失败：$e');
      if(cards.isNotEmpty) fragments.add('已生成的卡片仍可核对并确认。');
    } finally {
      _messages.add(ChatMessage(role:'assistant',text:fragments.join('\n'),pendingActions:cards,isError:error));
      _sending=false;
      notifyListeners();
    }
  }

  PendingToolAction? _pending(String messageId,String actionId) =>
    _messages.where((m)=>m.id==messageId).firstOrNull?.pendingActions.where((a)=>
      a.id==actionId && a.status==PendingToolActionStatus.pending).firstOrNull;

  void _replace(String messageId,PendingToolAction action){
    final index=_messages.indexWhere((m)=>m.id==messageId);
    final message=_messages[index];
    _messages[index]=message.withActions([for(final a in message.pendingActions) a.id==action.id?action:a]);
    notifyListeners();
  }
  Future<void> confirmAction(String messageId,String actionId) async {
    final action=_pending(messageId,actionId);
    if(action==null || !_confirming.add(actionId)) return;
    try {
      final result=await _executor.executeConfirmedAction(action);
      _replace(messageId,action.withStatus(PendingToolActionStatus.confirmed,result));
    } catch(e){
      _replace(messageId,action.withStatus(PendingToolActionStatus.failed,e.toString()));
    } finally { _confirming.remove(actionId); }
  }
  void cancelAction(String messageId,String actionId){
    final action=_pending(messageId,actionId);
    if(action!=null && !_confirming.contains(actionId)){
      _replace(messageId,action.withStatus(PendingToolActionStatus.cancelled,'已取消'));
    }
  }
}
