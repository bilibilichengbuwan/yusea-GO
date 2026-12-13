import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fllama_cpp/fllama_cpp.dart' as fllama;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class LocalModelRepo {
  const LocalModelRepo({
    required this.id,
    required this.name,
    this.description = '',
    this.downloads = 0,
    this.likes = 0,
    this.files = const [],
  });

  final String id;
  final String name;
  final String description;
  final int downloads;
  final int likes;
  final List<LocalModelFile> files;

  LocalModelRepo copyWith({List<LocalModelFile>? files}) => LocalModelRepo(
    id: id,
    name: name,
    description: description,
    downloads: downloads,
    likes: likes,
    files: files ?? this.files,
  );
}

class LocalModelFile {
  const LocalModelFile({required this.repoId, required this.path, required this.sizeBytes, this.sha256});

  final String repoId;
  final String path;
  final int sizeBytes;
  final String? sha256;

  String get fileName => path.split('/').last;
  bool get isMmproj => fileName.toLowerCase().contains('mmproj');
  bool get isModel => path.toLowerCase().endsWith('.gguf') && !isMmproj && !fileName.toLowerCase().contains('imatrix');

  Uri get downloadUri =>
      Uri.https('modelscope.cn', '/api/v1/models/$repoId/repo', {'Revision': 'master', 'FilePath': path});
}

class InstalledLocalModel {
  const InstalledLocalModel({
    required this.id,
    required this.repoId,
    required this.fileName,
    required this.localPath,
    required this.sizeBytes,
    required this.downloadedAt,
    this.sha256,
    this.mmprojPath,
  });

  final String id;
  final String repoId;
  final String fileName;
  final String localPath;
  final int sizeBytes;
  final DateTime downloadedAt;
  final String? sha256;
  final String? mmprojPath;

  String get displayName => fileName.replaceAll(RegExp(r'\.gguf$', caseSensitive: false), '');
  String get modelId => displayName.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');

  Map<String, Object?> toJson() => {
    'id': id,
    'repoId': repoId,
    'fileName': fileName,
    'localPath': localPath,
    'sizeBytes': sizeBytes,
    'downloadedAt': downloadedAt.toIso8601String(),
    'sha256': sha256,
    'mmprojPath': mmprojPath,
  };

  factory InstalledLocalModel.fromJson(Map<String, Object?> json) => InstalledLocalModel(
    id: json['id'] as String? ?? '',
    repoId: json['repoId'] as String? ?? '',
    fileName: json['fileName'] as String? ?? '',
    localPath: json['localPath'] as String? ?? '',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    downloadedAt: DateTime.tryParse(json['downloadedAt'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    sha256: json['sha256'] as String?,
    mmprojPath: json['mmprojPath'] as String?,
  );
}

class LocalInferenceSettings {
  const LocalInferenceSettings({
    this.contextSize = 4096,
    this.maxTokens = 512,
    this.temperature = 0.7,
    this.gpuLayers = 0,
  });

  final int contextSize;
  final int maxTokens;
  final double temperature;
  final int gpuLayers;

  LocalInferenceSettings copyWith({int? contextSize, int? maxTokens, double? temperature, int? gpuLayers}) =>
      LocalInferenceSettings(
        contextSize: contextSize ?? this.contextSize,
        maxTokens: maxTokens ?? this.maxTokens,
        temperature: temperature ?? this.temperature,
        gpuLayers: gpuLayers ?? this.gpuLayers,
      );
}

class LocalChatMessage {
  const LocalChatMessage({required this.role, required this.content});

  final String role;
  final String content;
}

class LocalInferenceEvent {
  const LocalInferenceEvent({this.delta = '', this.openAiJson = '', this.done = false, this.error});

  final String delta;
  final String openAiJson;
  final bool done;
  final String? error;
}

class ModelScopeClient {
  ModelScopeClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const recommendedRepos = [
    'Qwen/Qwen3-0.6B-GGUF',
    'Qwen/Qwen3-1.7B-GGUF',
    'Qwen/Qwen3-4B-GGUF',
    'Qwen/Qwen2.5-3B-Instruct-GGUF',
    'Qwen/Qwen2.5-7B-Instruct-GGUF',
    'unsloth/Qwen3-4B-GGUF',
    'bartowski/Qwen3-4B-GGUF',
    'unsloth/DeepSeek-R1-Distill-Qwen-7B-GGUF',
  ];

  Future<List<LocalModelRepo>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.contains('/')) {
      final files = await listFiles(trimmed);
      return [LocalModelRepo(id: trimmed, name: trimmed.split('/').last, files: files)];
    }
    final repos = <LocalModelRepo>[];
    final seen = <String>{};
    Future<void> addFrom(Uri uri) async {
      final response = await _client
          .get(uri, headers: {'accept': 'application/json'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      final decoded = jsonDecode(response.body);
      for (final repo in _parseRepos(decoded)) {
        if (seen.add(repo.id)) repos.add(repo);
      }
    }

    await addFrom(
      Uri.https('modelscope.cn', '/openapi/v1/models', {
        'search': trimmed.isEmpty ? 'GGUF' : trimmed,
        'sort': 'downloads',
        'page_size': '30',
        'filter.task': 'text-generation',
      }),
    );
    if (repos.isEmpty) {
      await addFrom(
        Uri.https('modelscope.cn', '/api/v1/models', {
          'PageSize': '30',
          'PageNumber': '1',
          'Name': trimmed.isEmpty ? 'GGUF' : trimmed,
        }),
      );
    }
    final withFiles = <LocalModelRepo>[];
    for (final repo in repos.take(12)) {
      try {
        final files = await listFiles(repo.id);
        if (files.any((f) => f.isModel)) withFiles.add(repo.copyWith(files: files));
      } catch (_) {
        // Search results can include repos without public GGUF files.
      }
    }
    return withFiles;
  }

  Future<List<LocalModelRepo>> recommended() async {
    final repos = <LocalModelRepo>[];
    for (final id in recommendedRepos) {
      try {
        final files = await listFiles(id);
        if (files.any((f) => f.isModel)) {
          repos.add(LocalModelRepo(id: id, name: id.split('/').last, files: files));
        }
      } catch (_) {
        // A recommended repo can move; the rest of the list still works.
      }
    }
    return repos;
  }

  Future<List<LocalModelFile>> listFiles(String repoId) async {
    final uri = Uri.https('modelscope.cn', '/api/v1/models/$repoId/repo/files', {
      'Revision': 'master',
      'Recursive': 'true',
    });
    final response = await _client
        .get(uri, headers: {'accept': 'application/json'})
        .timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('ModelScope HTTP ${response.statusCode}', uri: uri);
    }
    final decoded = jsonDecode(response.body);
    _currentRepoId = repoId;
    final files = _findFiles(decoded);
    return [
      for (final file in files)
        if (file.path.toLowerCase().endsWith('.gguf')) file,
    ]..sort((a, b) => a.sizeBytes.compareTo(b.sizeBytes));
  }

  List<LocalModelRepo> _parseRepos(Object? decoded) {
    final items = _findModelItems(decoded);
    return [
      for (final item in items)
        if (_repoId(item) != null)
          LocalModelRepo(
            id: _repoId(item)!,
            name: _string(item['name'] ?? item['Name'] ?? item['ChineseName'] ?? _repoId(item)!.split('/').last),
            description: _string(item['description'] ?? item['Description']),
            downloads: _int(item['downloads'] ?? item['Downloads']),
            likes: _int(item['likes'] ?? item['Stars'] ?? item['likes_count']),
          ),
    ];
  }

  List<Map<String, Object?>> _findModelItems(Object? value) {
    if (value is List) {
      return [
        for (final item in value)
          if (item is Map) item.cast<String, Object?>(),
      ];
    }
    if (value is Map) {
      final map = value.cast<String, Object?>();
      for (final key in ['data', 'Data', 'models', 'Models', 'items', 'results']) {
        final found = _findModelItems(map[key]);
        if (found.isNotEmpty) return found;
      }
      if (_repoId(map) != null) return [map];
    }
    return const [];
  }

  String? _repoId(Map<String, Object?> item) {
    final direct = _string(item['id'] ?? item['Id'] ?? item['model_id'] ?? item['ModelId']);
    if (direct.contains('/')) return direct;
    final path = _string(item['path'] ?? item['Path']);
    final name = _string(item['name'] ?? item['Name']);
    if (path.isNotEmpty && name.isNotEmpty) return '$path/$name';
    final owner = _string(item['owner'] ?? item['Owner'] ?? item['namespace'] ?? item['Namespace']);
    if (owner.isNotEmpty && name.isNotEmpty) return '$owner/$name';
    return null;
  }

  List<LocalModelFile> _findFiles(Object? value) {
    final files = <LocalModelFile>[];
    void visit(Object? node, String repoId) {
      if (node is List) {
        for (final item in node) {
          visit(item, repoId);
        }
      } else if (node is Map) {
        final map = node.cast<String, Object?>();
        final path = _string(map['Path'] ?? map['path'] ?? map['FilePath'] ?? map['file_path']);
        if (path.isNotEmpty) {
          files.add(
            LocalModelFile(
              repoId: repoId,
              path: path,
              sizeBytes: _int(map['Size'] ?? map['size'] ?? map['FileSize']),
              sha256: _string(map['Sha256'] ?? map['sha256'] ?? map['SHA256']).isEmpty
                  ? null
                  : _string(map['Sha256'] ?? map['sha256'] ?? map['SHA256']),
            ),
          );
        }
        for (final child in map.values) {
          visit(child, repoId);
        }
      }
    }

    // Repo id is embedded in the request path; recover it from the first file's
    // download context by letting the caller pass through listFiles' repo id via
    // a wrapper below. This helper is only called there, so read it from a
    // thread-local style field set by listFiles.
    visit(value, _currentRepoId);
    return files;
  }

  String _currentRepoId = '';

  String _string(Object? value) => value is String ? value : value?.toString() ?? '';
  int _int(Object? value) => value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;
}

class LocalModelStore {
  LocalModelStore({ModelScopeClient? client}) : _client = http.Client(), _modelScope = client ?? ModelScopeClient();

  final http.Client _client;
  final ModelScopeClient _modelScope;

  Future<Directory> modelsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/yusea_models');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _registryFile() async => File('${(await modelsDir()).path}/registry.json');

  Future<List<InstalledLocalModel>> loadRegistry() async {
    final file = await _registryFile();
    if (!await file.exists()) return const [];
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const [];
      final models = [
        for (final item in decoded)
          if (item is Map) InstalledLocalModel.fromJson(item.cast<String, Object?>()),
      ];
      final existing = <InstalledLocalModel>[];
      for (final model in models) {
        if (await File(model.localPath).exists()) existing.add(model);
      }
      return existing;
    } on FormatException {
      return const [];
    }
  }

  Future<void> saveRegistry(List<InstalledLocalModel> models) async {
    final file = await _registryFile();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode([for (final model in models) model.toJson()]));
    await tmp.rename(file.path);
  }

  Future<InstalledLocalModel> download(
    LocalModelFile file, {
    required void Function(int received, int total) onProgress,
    required bool Function() isCancelled,
  }) async {
    final dir = await modelsDir();
    final safeRepo = file.repoId.replaceAll('/', '__');
    final target = File('${dir.path}/${safeRepo}__${file.fileName}');
    final part = File('${target.path}.part');
    var received = await part.exists() ? await part.length() : 0;
    final digestSink = _DigestSink();
    final hashInput = sha256.startChunkedConversion(digestSink);
    if (received > 0) {
      await for (final chunk in part.openRead()) {
        hashInput.add(chunk);
      }
    }

    final request = http.Request('GET', file.downloadUri)
      ..headers['accept'] = 'application/octet-stream'
      ..headers['user-agent'] = 'yusea-GO/1.0';
    if (received > 0) request.headers['range'] = 'bytes=$received-';
    final response = await _client.send(request);
    if (response.statusCode == 416 && received > 0) {
      // The part file is already complete; fall through to verification.
    } else if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('ModelScope HTTP ${response.statusCode}', uri: file.downloadUri);
    } else {
      final append = received > 0 && response.statusCode == 206;
      if (!append && received > 0) {
        received = 0;
        await part.writeAsBytes(const [], flush: true);
        // Hash state cannot be rewound; restart hashing from the new stream.
        return download(file, onProgress: onProgress, isCancelled: isCancelled);
      }
      final total = file.sizeBytes > 0 ? file.sizeBytes : received + (response.contentLength ?? 0);
      final sink = part.openWrite(mode: append ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in response.stream) {
          if (isCancelled()) {
            await sink.flush();
            await sink.close();
            hashInput.close();
            throw const _DownloadPaused();
          }
          sink.add(chunk);
          hashInput.add(chunk);
          received += chunk.length;
          onProgress(received, total);
        }
        await sink.flush();
        await sink.close();
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {}
        rethrow;
      }
    }
    hashInput.close();
    final digest = digestSink.value?.toString();
    final length = await part.length();
    if (file.sizeBytes > 0 && length != file.sizeBytes) {
      throw StateError('文件大小不一致：$length / ${file.sizeBytes}');
    }
    final header = await part.openRead(0, 4).fold<List<int>>(<int>[], (a, b) => a..addAll(b));
    if (header.length < 4 || String.fromCharCodes(header.take(4)) != 'GGUF') {
      throw StateError('下载内容不是 GGUF 模型文件');
    }
    if (file.sha256 != null && digest != null && file.sha256!.toLowerCase() != digest.toLowerCase()) {
      throw StateError('SHA-256 校验失败');
    }
    if (await target.exists()) await target.delete();
    await part.rename(target.path);
    return InstalledLocalModel(
      id: '${file.repoId}:${file.path}',
      repoId: file.repoId,
      fileName: file.fileName,
      localPath: target.path,
      sizeBytes: length,
      downloadedAt: DateTime.now(),
      sha256: digest,
    );
  }

  Future<void> deletePart(LocalModelFile file) async {
    final dir = await modelsDir();
    final safeRepo = file.repoId.replaceAll('/', '__');
    final part = File('${dir.path}/${safeRepo}__${file.fileName}.part');
    if (await part.exists()) await part.delete();
  }

  Future<void> deleteInstalled(InstalledLocalModel model) async {
    final file = File(model.localPath);
    if (await file.exists()) await file.delete();
    final part = File('${model.localPath}.part');
    if (await part.exists()) await part.delete();
  }

  ModelScopeClient get modelScope => _modelScope;
}

class _DownloadPaused implements Exception {
  const _DownloadPaused();
}

bool isDownloadPaused(Object error) => error is _DownloadPaused;

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

class LocalInferenceEngine {
  int? _requestId;
  InstalledLocalModel? _loaded;
  int? _trainedContext;

  InstalledLocalModel? get loaded => _loaded;
  int? get trainedContext => _trainedContext;
  bool get busy => _requestId != null;

  Future<void> load(InstalledLocalModel model) async {
    final file = File(model.localPath);
    if (!await file.exists()) throw StateError('模型文件不存在');
    _trainedContext = fllama.fllamaTrainedContextLength(model.localPath);
    await fllama.fllamaTokenize(fllama.FllamaTokenizeRequest(input: 'yusea-GO', modelPath: model.localPath));
    _loaded = model;
  }

  void unload() {
    cancel();
    _loaded = null;
    _trainedContext = null;
  }

  void cancel() {
    final id = _requestId;
    if (id != null) fllama.fllamaCancelInference(id);
    _requestId = null;
  }

  Stream<LocalInferenceEvent> generate({
    required InstalledLocalModel model,
    required List<LocalChatMessage> messages,
    required LocalInferenceSettings settings,
  }) {
    final controller = StreamController<LocalInferenceEvent>();
    var previous = '';
    var completed = false;
    final contextSize = _trainedContext == null
        ? settings.contextSize
        : settings.contextSize.clamp(512, _trainedContext!);
    final request = fllama.OpenAiRequest(
      modelPath: model.localPath,
      mmprojPath: model.mmprojPath,
      messages: [
        for (final message in messages)
          fllama.Message(switch (message.role) {
            'system' => fllama.Role.system,
            'assistant' => fllama.Role.assistant,
            'tool' => fllama.Role.tool,
            _ => fllama.Role.user,
          }, message.content),
      ],
      contextSize: contextSize,
      maxTokens: settings.maxTokens,
      temperature: settings.temperature,
      numGpuLayers: settings.gpuLayers,
    );
    unawaited(
      fllama
          .fllamaChat(request, (response, openAiJson, done, error) {
            if (completed) return;
            final delta = _delta(previous, response);
            previous = response;
            if (delta.isNotEmpty || openAiJson.isNotEmpty || done) {
              controller.add(
                LocalInferenceEvent(delta: delta, openAiJson: openAiJson, done: done, error: error?.message),
              );
            }
            if (done) {
              completed = true;
              _requestId = null;
              unawaited(controller.close());
            }
          })
          .then((id) {
            _requestId = id;
            controller.onCancel = cancel;
          })
          .catchError((Object error) {
            if (!completed) {
              controller.add(LocalInferenceEvent(done: true, error: error.toString()));
              unawaited(controller.close());
            }
          }),
    );
    return controller.stream;
  }

  String _delta(String previous, String next) {
    if (next.startsWith(previous)) return next.substring(previous.length);
    var common = 0;
    final limit = previous.length < next.length ? previous.length : next.length;
    while (common < limit && previous.codeUnitAt(common) == next.codeUnitAt(common)) {
      common++;
    }
    return next.substring(common);
  }
}

class LocalModelServer {
  LocalModelServer({required this.engine, required this.settings, required this.model});

  final LocalInferenceEngine engine;
  final LocalInferenceSettings Function() settings;
  final InstalledLocalModel? Function() model;

  HttpServer? _server;
  int? get port => _server?.port;
  bool get running => _server != null;

  Future<int> start() async {
    if (_server != null) return _server!.port;
    try {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 18765);
    } on SocketException {
      _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    unawaited(_serve());
    return _server!.port;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _serve() async {
    final server = _server;
    if (server == null) return;
    await for (final request in server) {
      unawaited(_handle(request));
    }
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method == 'GET' && request.uri.path == '/v1/models') {
        final current = model();
        await _json(request, {
          'object': 'list',
          'data': [
            if (current != null) {'id': current.modelId, 'object': 'model', 'created': 0, 'owned_by': 'yusea-local'},
          ],
        });
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/v1/chat/completions') {
        await _chat(request);
        return;
      }
      await _json(request, {
        'error': {'message': 'not found', 'type': 'invalid_request_error'},
      }, status: 404);
    } catch (error) {
      try {
        await _json(request, {
          'error': {'message': error.toString(), 'type': 'server_error'},
        }, status: 500);
      } catch (_) {}
    }
  }

  Future<void> _chat(HttpRequest request) async {
    final current = model();
    if (current == null) {
      await _json(request, {
        'error': {'message': 'no local model loaded', 'type': 'invalid_request_error'},
      }, status: 400);
      return;
    }
    final body = await utf8.decoder.bind(request).join();
    final decoded = jsonDecode(body);
    if (decoded is! Map) throw const FormatException('request body must be an object');
    final map = decoded.cast<String, Object?>();
    final stream = map['stream'] == true;
    final messages = _messages(map['messages']);
    final baseSettings = settings();
    final effective = baseSettings.copyWith(
      maxTokens: (map['max_tokens'] as num?)?.toInt() ?? baseSettings.maxTokens,
      temperature: (map['temperature'] as num?)?.toDouble() ?? baseSettings.temperature,
    );
    final events = engine.generate(model: current, messages: messages, settings: effective);
    if (stream) {
      request.response.headers.contentType = ContentType('text', 'event-stream', charset: 'utf-8');
      request.response.headers.set('cache-control', 'no-cache');
      await for (final event in events) {
        if (event.error != null) {
          request.response.write(
            'data: ${jsonEncode({
              'error': {'message': event.error},
            })}\n\n',
          );
          break;
        }
        if (event.openAiJson.isNotEmpty && _looksLikeChunk(event.openAiJson)) {
          request.response.write('data: ${event.openAiJson}\n\n');
        } else if (event.delta.isNotEmpty) {
          request.response.write('data: ${jsonEncode(_chunk(current, event.delta))}\n\n');
        }
        await request.response.flush();
      }
      request.response.write('data: [DONE]\n\n');
      await request.response.close();
      return;
    }
    final buffer = StringBuffer();
    String? finalJson;
    await for (final event in events) {
      if (event.error != null) throw StateError(event.error!);
      buffer.write(event.delta);
      if (event.openAiJson.isNotEmpty) finalJson = event.openAiJson;
    }
    final parsed = finalJson == null ? null : _tryJson(finalJson);
    if (parsed != null && parsed['choices'] is List) {
      parsed['model'] = current.modelId;
      await _json(request, parsed);
      return;
    }
    await _json(request, {
      'id': 'chatcmpl-yusea-${DateTime.now().millisecondsSinceEpoch}',
      'object': 'chat.completion',
      'created': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'model': current.modelId,
      'choices': [
        {
          'index': 0,
          'message': {'role': 'assistant', 'content': buffer.toString()},
          'finish_reason': 'stop',
        },
      ],
      'usage': {'prompt_tokens': 0, 'completion_tokens': 0, 'total_tokens': 0},
    });
  }

  Map<String, Object?> _chunk(InstalledLocalModel model, String delta) => {
    'id': 'chatcmpl-yusea-${DateTime.now().millisecondsSinceEpoch}',
    'object': 'chat.completion.chunk',
    'created': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    'model': model.modelId,
    'choices': [
      {
        'index': 0,
        'delta': {'role': 'assistant', 'content': delta},
        'finish_reason': null,
      },
    ],
  };

  List<LocalChatMessage> _messages(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          LocalChatMessage(role: item['role']?.toString() ?? 'user', content: _contentText(item['content'])),
    ];
  }

  String _contentText(Object? content) {
    if (content is String) return content;
    if (content is List) {
      final buffer = StringBuffer();
      for (final part in content) {
        if (part is Map && part['type'] == 'text') buffer.write(part['text']?.toString() ?? '');
      }
      return buffer.toString();
    }
    return '';
  }

  bool _looksLikeChunk(String json) {
    final parsed = _tryJson(json);
    return parsed != null && parsed['choices'] is List;
  }

  Map<String, Object?>? _tryJson(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<void> _json(HttpRequest request, Map<String, Object?> body, {int status = 200}) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  }
}
