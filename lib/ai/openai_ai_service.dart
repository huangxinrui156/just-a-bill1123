import 'dart:convert';
import 'package:http/http.dart' as http;
import '../data/models/models.dart';

typedef ChatJson = Map<String,dynamic>;

abstract interface class AiServiceClient {
  Future<ChatJson> complete(AiSettings settings,List<ChatJson> messages,{List<ChatJson> tools=const []});
}

class OpenAiAiService implements AiServiceClient {
  OpenAiAiService({this.client});
  final http.Client? client;

  static String systemPrompt(AiSettings settings,DateTime today){
    final date=today.toLocal().toIso8601String().split('T').first;
    return '你是琉璃账本中的琉璃 AI 记账助手。今天是 $date。'
      '请先调用 list_accounts_and_categories 核对账户及分类，编辑或删除账单前先调用 query_transactions 核实记录。'
      '不要猜测 ID。信息不明确时请用户澄清。任何新增、修改、删除或储蓄调整都必须调用对应的操作工具。'
      '生成确认卡后请提醒用户轻点卡片上的[确认执行]。等待确认时不能声称已经执行。'
      '\n${settings.systemPromptExtra}';
  }

  static ChatJson messageContent(ChatMessage message) {
    final text=[
      if(message.text.isNotEmpty)message.text,
      for(final a in message.pendingActions) '【${a.title} · ${a.status.name}】${a.summary}',
    ].join('\n');
    if(message.attachments.isEmpty) return {'role':message.role,'content':text};
    return {'role':message.role,'content':[
      if(text.isNotEmpty){'type':'text','text':text},
      for(final a in message.attachments){'type':'image_url','image_url':{'url':'data:${a.mimeType};base64,${a.base64Data}'}},
    ]};
  }

  @override
  Future<ChatJson> complete(AiSettings settings,List<ChatJson> messages,{List<ChatJson> tools=const []}) async {
    final base=Uri.parse(settings.baseUrl.trim());
    if(!{'http','https'}.contains(base.scheme) || base.host.isEmpty) throw const FormatException('AI 服务地址无效');
    final uri=base.replace(path:"${base.path.replaceFirst(RegExp(r'/+$'),'')}/chat/completions");
    final headers={'Content-Type':'application/json',if(settings.apiKey.trim().isNotEmpty)'Authorization':'Bearer ${settings.apiKey.trim()}'};
    final body=utf8.encode(jsonEncode({'model':settings.model,'messages':messages,if(tools.isNotEmpty)'tools':tools,'stream':false}));
    final response=await (client?.post(uri,headers:headers,body:body) ?? http.post(uri,headers:headers,body:body))
      .timeout(const Duration(seconds:60));
    if(response.statusCode<200 || response.statusCode>=300) throw StateError('AI 服务返回 HTTP ${response.statusCode}');
    final data=jsonDecode(utf8.decode(response.bodyBytes)) as ChatJson;
    final choices=data['choices'] as List?;
    if(choices==null || choices.isEmpty) throw const FormatException('AI 服务未返回回复');
    return (choices.first as ChatJson)['message'] as ChatJson;
  }
  Future<(bool,String)> testConnection(AiSettings settings) async {
    try {
      await complete(settings,[{'role':'user','content':'请回复 OK'}]);
      return (true,'连接成功');
    } catch(e){ return (false,e.toString()); }
  }
}
