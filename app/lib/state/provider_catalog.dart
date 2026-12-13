import 'providers_state.dart';

enum YuseaProviderProtocol { openai, responses, anthropic, gemini }

extension YuseaProviderProtocolX on YuseaProviderProtocol {
  ProviderApi get engineApi => switch (this) {
    YuseaProviderProtocol.openai || YuseaProviderProtocol.gemini => ProviderApi.openaiCompletions,
    YuseaProviderProtocol.responses => ProviderApi.openaiResponses,
    YuseaProviderProtocol.anthropic => ProviderApi.anthropicMessages,
  };

  String get label => switch (this) {
    YuseaProviderProtocol.openai => 'OpenAI',
    YuseaProviderProtocol.responses => 'Responses',
    YuseaProviderProtocol.anthropic => 'Anthropic',
    YuseaProviderProtocol.gemini => 'Gemini',
  };
}

class ProviderPreset {
  const ProviderPreset({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.protocol,
    required this.models,
    this.requiresKey = true,
    this.local = false,
    this.tags = const [],
    this.note,
  });

  final String id;
  final String name;
  final String baseUrl;
  final YuseaProviderProtocol protocol;
  final List<String> models;
  final bool requiresKey;
  final bool local;
  final List<String> tags;
  final String? note;

  String get host => Uri.tryParse(baseUrl)?.host ?? baseUrl;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final haystack = [id, name, baseUrl, host, protocol.label, ...models, ...tags].join(' ').toLowerCase();
    return q.split(RegExp(r'\s+')).every(haystack.contains);
  }

  ProviderDraft toDraft({String apiKey = ''}) => ProviderDraft(
    name: name,
    api: protocol.engineApi,
    baseUrl: normalizeBaseUrl(baseUrl, protocol.engineApi),
    apiKey: apiKey,
    models: [for (final model in models) ProviderModelSpec(id: model)],
  );
}

const providerPresets = <ProviderPreset>[
  ProviderPreset(
    id: 'deepseek',
    name: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['deepseek-chat', 'deepseek-reasoner'],
    tags: ['深度求索', 'reasoning'],
  ),
  ProviderPreset(
    id: 'openai',
    name: 'OpenAI',
    baseUrl: 'https://api.openai.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o', 'gpt-4o-mini', 'o3-mini'],
    tags: ['chatgpt'],
  ),
  ProviderPreset(
    id: 'openai-responses',
    name: 'OpenAI Responses',
    baseUrl: 'https://api.openai.com/v1',
    protocol: YuseaProviderProtocol.responses,
    models: ['gpt-4o', 'gpt-4o-mini', 'o3-mini'],
    tags: ['responses'],
  ),
  ProviderPreset(
    id: 'anthropic',
    name: 'Anthropic Claude',
    baseUrl: 'https://api.anthropic.com',
    protocol: YuseaProviderProtocol.anthropic,
    models: ['claude-sonnet-4-5', 'claude-3-5-sonnet-latest', 'claude-3-5-haiku-latest'],
    tags: ['claude'],
  ),
  ProviderPreset(
    id: 'google-gemini',
    name: 'Google Gemini',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai/',
    protocol: YuseaProviderProtocol.gemini,
    models: ['gemini-2.5-flash', 'gemini-2.5-pro', 'gemini-2.0-flash'],
    tags: ['google', 'gemini'],
  ),
  ProviderPreset(
    id: 'qwen-dashscope',
    name: '通义千问 DashScope',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['qwen-plus', 'qwen-max', 'qwen-turbo', 'qwen3-235b-a22b'],
    tags: ['阿里', 'qwen'],
  ),
  ProviderPreset(
    id: 'qwen-intl',
    name: 'Qwen International',
    baseUrl: 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['qwen-plus', 'qwen-max', 'qwen-turbo'],
    tags: ['alibaba', 'qwen'],
  ),
  ProviderPreset(
    id: 'zhipu',
    name: '智谱 GLM',
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    protocol: YuseaProviderProtocol.openai,
    models: ['glm-4-plus', 'glm-4-air', 'glm-4-flash', 'glm-4.5'],
    tags: ['glm', 'bigmodel'],
  ),
  ProviderPreset(
    id: 'kimi',
    name: 'Kimi 月之暗面',
    baseUrl: 'https://api.moonshot.cn/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['moonshot-v1-8k', 'moonshot-v1-32k', 'moonshot-v1-128k', 'kimi-k2-0711-preview'],
    tags: ['moonshot'],
  ),
  ProviderPreset(
    id: 'kimi-intl',
    name: 'Moonshot AI',
    baseUrl: 'https://api.moonshot.ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['moonshot-v1-8k', 'moonshot-v1-32k', 'moonshot-v1-128k'],
    tags: ['kimi'],
  ),
  ProviderPreset(
    id: 'doubao',
    name: '豆包 火山方舟',
    baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
    protocol: YuseaProviderProtocol.openai,
    models: ['doubao-seed-1-6-250615', 'doubao-1-5-pro-32k-250115', 'doubao-1-5-lite-32k-250115'],
    tags: ['字节', 'ark'],
  ),
  ProviderPreset(
    id: 'siliconflow',
    name: '硅基流动 SiliconFlow',
    baseUrl: 'https://api.siliconflow.cn/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['deepseek-ai/DeepSeek-V3', 'deepseek-ai/DeepSeek-R1', 'Qwen/Qwen2.5-72B-Instruct'],
    tags: ['聚合'],
  ),
  ProviderPreset(
    id: 'openrouter',
    name: 'OpenRouter',
    baseUrl: 'https://openrouter.ai/api/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['openai/gpt-4o-mini', 'anthropic/claude-3.5-sonnet', 'deepseek/deepseek-chat'],
    tags: ['聚合', 'gateway'],
  ),
  ProviderPreset(
    id: 'groq',
    name: 'Groq',
    baseUrl: 'https://api.groq.com/openai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant', 'openai/gpt-oss-120b'],
    tags: ['fast'],
  ),
  ProviderPreset(
    id: 'together',
    name: 'Together AI',
    baseUrl: 'https://api.together.xyz/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama/Llama-3.3-70B-Instruct-Turbo', 'deepseek-ai/DeepSeek-V3', 'Qwen/Qwen2.5-72B-Instruct-Turbo'],
  ),
  ProviderPreset(
    id: 'mistral',
    name: 'Mistral AI',
    baseUrl: 'https://api.mistral.ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['mistral-large-latest', 'mistral-small-latest', 'codestral-latest'],
  ),
  ProviderPreset(
    id: 'xai',
    name: 'xAI Grok',
    baseUrl: 'https://api.x.ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['grok-4', 'grok-3', 'grok-3-mini'],
    tags: ['grok'],
  ),
  ProviderPreset(
    id: 'baidu-qianfan',
    name: '百度千帆',
    baseUrl: 'https://qianfan.baidubce.com/v2',
    protocol: YuseaProviderProtocol.openai,
    models: ['ernie-4.0-8k', 'ernie-3.5-8k', 'ernie-speed-8k'],
    tags: ['文心', 'ernie'],
  ),
  ProviderPreset(
    id: 'tencent-hunyuan',
    name: '腾讯混元',
    baseUrl: 'https://api.hunyuan.cloud.tencent.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['hunyuan-turbo', 'hunyuan-standard', 'hunyuan-lite'],
    tags: ['hunyuan'],
  ),
  ProviderPreset(
    id: 'iflytek-spark',
    name: '讯飞星火',
    baseUrl: 'https://spark-api-open.xf-yun.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['4.0Ultra', 'generalv3.5', 'lite'],
    tags: ['spark'],
  ),
  ProviderPreset(
    id: 'minimax',
    name: 'MiniMax',
    baseUrl: 'https://api.minimax.chat/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['MiniMax-Text-01', 'abab6.5s-chat', 'MiniMax-M1'],
  ),
  ProviderPreset(
    id: 'stepfun',
    name: '阶跃星辰 StepFun',
    baseUrl: 'https://api.stepfun.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['step-2-16k', 'step-1-8k', 'step-1-32k'],
  ),
  ProviderPreset(
    id: 'yi',
    name: '零一万物 Yi',
    baseUrl: 'https://api.lingyiwanwu.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['yi-large', 'yi-medium', 'yi-lightning'],
  ),
  ProviderPreset(
    id: 'baichuan',
    name: '百川智能',
    baseUrl: 'https://api.baichuan-ai.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['Baichuan4', 'Baichuan3-Turbo', 'Baichuan2-Turbo'],
  ),
  ProviderPreset(
    id: 'modelbest',
    name: '面壁智能 ModelBest',
    baseUrl: 'https://api.modelbest.cn/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['MiniCPM3-4B', 'MiniCPM-V-2_6'],
    tags: ['minicpm'],
  ),
  ProviderPreset(
    id: 'sensenova',
    name: '商汤 SenseNova',
    baseUrl: 'https://api.sensenova.cn/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['SenseChat-5', 'SenseChat-Turbo'],
  ),
  ProviderPreset(
    id: 'sambanova',
    name: 'SambaNova',
    baseUrl: 'https://api.sambanova.ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['Meta-Llama-3.3-70B-Instruct', 'Meta-Llama-3.1-8B-Instruct'],
  ),
  ProviderPreset(
    id: 'cerebras',
    name: 'Cerebras',
    baseUrl: 'https://api.cerebras.ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['llama-3.3-70b', 'llama3.1-8b', 'qwen-3-32b'],
  ),
  ProviderPreset(
    id: 'fireworks',
    name: 'Fireworks AI',
    baseUrl: 'https://api.fireworks.ai/inference/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['accounts/fireworks/models/llama-v3p3-70b-instruct', 'accounts/fireworks/models/deepseek-v3'],
  ),
  ProviderPreset(
    id: 'perplexity',
    name: 'Perplexity',
    baseUrl: 'https://api.perplexity.ai',
    protocol: YuseaProviderProtocol.openai,
    models: ['sonar', 'sonar-pro', 'sonar-reasoning-pro'],
    tags: ['search'],
  ),
  ProviderPreset(
    id: 'cohere',
    name: 'Cohere',
    baseUrl: 'https://api.cohere.ai/compatibility/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['command-r-plus', 'command-r', 'command-a-03-2025'],
  ),
  ProviderPreset(
    id: 'ai21',
    name: 'AI21 Labs',
    baseUrl: 'https://api.ai21.com/studio/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['jamba-large', 'jamba-mini'],
  ),
  ProviderPreset(
    id: 'nvidia-nim',
    name: 'NVIDIA NIM',
    baseUrl: 'https://integrate.api.nvidia.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta/llama-3.3-70b-instruct', 'deepseek-ai/deepseek-r1', 'qwen/qwen2.5-72b-instruct'],
  ),
  ProviderPreset(
    id: 'huggingface',
    name: 'Hugging Face',
    baseUrl: 'https://router.huggingface.co/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama/Llama-3.3-70B-Instruct', 'deepseek-ai/DeepSeek-V3-0324'],
  ),
  ProviderPreset(
    id: 'replicate',
    name: 'Replicate',
    baseUrl: 'https://api.replicate.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta/meta-llama-3.1-70b-instruct', 'openai/gpt-4o-mini'],
  ),
  ProviderPreset(
    id: 'novita',
    name: 'Novita AI',
    baseUrl: 'https://api.novita.ai/v3/openai',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama/llama-3.3-70b-instruct', 'deepseek/deepseek-v3-0324'],
  ),
  ProviderPreset(
    id: 'deepinfra',
    name: 'DeepInfra',
    baseUrl: 'https://api.deepinfra.com/v1/openai',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama/Meta-Llama-3.1-70B-Instruct', 'deepseek-ai/DeepSeek-V3'],
  ),
  ProviderPreset(
    id: 'hyperbolic',
    name: 'Hyperbolic',
    baseUrl: 'https://api.hyperbolic.xyz/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama/Meta-Llama-3.1-70B-Instruct', 'deepseek-ai/DeepSeek-V3'],
  ),
  ProviderPreset(
    id: 'nebius',
    name: 'Nebius AI Studio',
    baseUrl: 'https://api.studio.nebius.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama/Meta-Llama-3.1-70B-Instruct', 'deepseek-ai/DeepSeek-V3'],
  ),
  ProviderPreset(
    id: 'lepton',
    name: 'Lepton AI',
    baseUrl: 'https://api.lepton.ai/api/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['llama3-8b', 'llama3-70b'],
  ),
  ProviderPreset(
    id: 'octoai',
    name: 'OctoAI',
    baseUrl: 'https://text.octoai.run/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['meta-llama-3.1-70b-instruct', 'meta-llama-3.1-8b-instruct'],
  ),
  ProviderPreset(
    id: 'azure-openai',
    name: 'Azure OpenAI',
    baseUrl: 'https://YOUR-RESOURCE.openai.azure.com/openai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o', 'gpt-4o-mini'],
    note: '把 YOUR-RESOURCE 换成自己的 Azure 资源名',
  ),
  ProviderPreset(
    id: 'vertex-ai',
    name: 'Google Vertex AI',
    baseUrl: 'https://aiplatform.googleapis.com/v1/projects/YOUR_PROJECT/locations/us-central1/endpoints/openapi',
    protocol: YuseaProviderProtocol.openai,
    models: ['google/gemini-2.5-flash', 'google/gemini-2.5-pro'],
    note: '把 YOUR_PROJECT 换成自己的 Google Cloud 项目',
  ),
  ProviderPreset(
    id: 'cloudflare-workers-ai',
    name: 'Cloudflare Workers AI',
    baseUrl: 'https://api.cloudflare.com/client/v4/accounts/YOUR_ACCOUNT_ID/ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['@cf/meta/llama-3.1-8b-instruct', '@cf/deepseek-ai/deepseek-r1-distill-qwen-32b'],
    note: '把 YOUR_ACCOUNT_ID 换成 Cloudflare 账号 ID',
  ),
  ProviderPreset(
    id: 'github-models',
    name: 'GitHub Models',
    baseUrl: 'https://models.github.ai/inference',
    protocol: YuseaProviderProtocol.openai,
    models: ['openai/gpt-4o-mini', 'meta/llama-3.3-70b-instruct'],
  ),
  ProviderPreset(
    id: 'vercel-gateway',
    name: 'Vercel AI Gateway',
    baseUrl: 'https://ai-gateway.vercel.sh/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['openai/gpt-4o-mini', 'anthropic/claude-3.5-sonnet'],
  ),
  ProviderPreset(
    id: 'poe',
    name: 'Poe',
    baseUrl: 'https://api.poe.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['GPT-4o-Mini', 'Claude-3.5-Sonnet'],
  ),
  ProviderPreset(
    id: '302ai',
    name: '302.AI',
    baseUrl: 'https://api.302.ai/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini', 'deepseek-chat'],
    tags: ['聚合'],
  ),
  ProviderPreset(
    id: 'api2d',
    name: 'API2D',
    baseUrl: 'https://openai.api2d.net/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini', 'gpt-4o'],
    tags: ['聚合'],
  ),
  ProviderPreset(
    id: 'ohmygpt',
    name: 'OhMyGPT',
    baseUrl: 'https://api.ohmygpt.com/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini', 'deepseek-chat'],
    tags: ['聚合'],
  ),
  ProviderPreset(
    id: 'closeai',
    name: 'CloseAI',
    baseUrl: 'https://api.openai-proxy.org/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini', 'gpt-4o'],
    tags: ['聚合'],
  ),
  ProviderPreset(
    id: 'chatanywhere',
    name: 'ChatAnywhere',
    baseUrl: 'https://api.chatanywhere.tech/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini', 'deepseek-chat'],
    tags: ['聚合'],
  ),
  ProviderPreset(
    id: 'ollama',
    name: 'Ollama 本地',
    baseUrl: 'http://127.0.0.1:11434/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['llama3.1', 'qwen2.5', 'deepseek-r1'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'lm-studio',
    name: 'LM Studio 本地',
    baseUrl: 'http://127.0.0.1:1234/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'vllm',
    name: 'vLLM 本地',
    baseUrl: 'http://127.0.0.1:8000/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'llama-cpp',
    name: 'llama.cpp Server',
    baseUrl: 'http://127.0.0.1:8080/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'jan',
    name: 'Jan 本地',
    baseUrl: 'http://127.0.0.1:1337/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'gpt4all',
    name: 'GPT4All 本地',
    baseUrl: 'http://127.0.0.1:4891/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'textgen-webui',
    name: 'Text Generation WebUI',
    baseUrl: 'http://127.0.0.1:5000/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'koboldcpp',
    name: 'KoboldCpp 本地',
    baseUrl: 'http://127.0.0.1:5001/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['local-model'],
    requiresKey: false,
    local: true,
  ),
  ProviderPreset(
    id: 'one-api',
    name: 'One API 自建',
    baseUrl: 'http://127.0.0.1:3000/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini'],
    local: true,
    tags: ['self-hosted'],
  ),
  ProviderPreset(
    id: 'new-api',
    name: 'New API 自建',
    baseUrl: 'http://127.0.0.1:3000/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['gpt-4o-mini'],
    local: true,
    tags: ['self-hosted'],
  ),
  ProviderPreset(
    id: 'yusea-local',
    name: 'yusea-GO 本地模型',
    baseUrl: 'http://127.0.0.1:18765/v1',
    protocol: YuseaProviderProtocol.openai,
    models: ['yusea-local'],
    requiresKey: false,
    local: true,
    tags: ['gguf', 'modelscope'],
  ),
];

List<ProviderPreset> searchProviderPresets(String query) => [
  for (final preset in providerPresets)
    if (preset.matches(query)) preset,
];

ProviderPreset? providerPresetById(String id) {
  for (final preset in providerPresets) {
    if (preset.id == id) return preset;
  }
  return null;
}
