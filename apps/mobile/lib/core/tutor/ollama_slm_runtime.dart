import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'local_slm_engine.dart';

/// Runtime SLM que conecta directamente con una instancia local de **Ollama**.
///
/// Permite ejecutar y auditar inferencias de IA 100% locales en modelos abiertos
/// (e.g. `llama3.2`, `gemma2`, `phi3`, `mistral`) en tiempo real sin llamar a APIs externas.
///
/// Las peticiones HTTP son visibles directamente en la terminal donde corre `ollama serve`
/// y en los logs de depuración (`debugPrint`) para el desarrollador.
class OllamaSlmRuntime implements SlmRuntime {
  final Dio _dio;
  final String hostUrl;
  final String modelName;
  final Duration timeout;

  bool _isLoaded = false;
  String? _activeModel;

  OllamaSlmRuntime({
    String? hostUrl,
    String? modelName,
    Duration? timeout,
    Dio? dio,
  }) : hostUrl = hostUrl ?? _resolveDefaultHost(),
       modelName = modelName ?? _resolveDefaultModel(),
       timeout = timeout ?? const Duration(seconds: 45),
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 4),
               receiveTimeout: timeout ?? const Duration(seconds: 45),
               headers: {'Content-Type': 'application/json'},
             ),
           );

  static const String _envOllamaUrl = String.fromEnvironment('OLLAMA_BASE_URL');
  static const String _envOllamaModel = String.fromEnvironment('OLLAMA_MODEL');

  /// Modelo a usar: `OLLAMA_MODEL` vía `--dart-define` o `llama3.2` por defecto.
  static String _resolveDefaultModel() =>
      _envOllamaModel.isNotEmpty ? _envOllamaModel : 'llama3.2';

  /// Resuelve la dirección local adecuada:
  /// - Si se define `OLLAMA_BASE_URL` vía `--dart-define`, usa ese valor (ideal para celular físico o túnel).
  /// - En Android Emulator: `10.0.2.2:11434` apunta al localhost de la máquina host.
  /// - En Windows / Linux / macOS / Web / iOS: `127.0.0.1:11434`.
  static String _resolveDefaultHost() {
    if (_envOllamaUrl.isNotEmpty) return _envOllamaUrl;
    if (kIsWeb) return 'http://localhost:11434';
    if (Platform.isAndroid) return 'http://10.0.2.2:11434';
    return 'http://127.0.0.1:11434';
  }

  @override
  bool get isLoaded => _isLoaded;

  String? get activeModel => _activeModel;

  @override
  Future<void> loadModel(String modelPath) async {
    _logDevBanner('CONECTANDO CON MOTOR SLM LOCAL (OLLAMA)');
    debugPrint('[OllamaRuntime] Verificando servidor Ollama en: $hostUrl');
    debugPrint('[OllamaRuntime] Modelo solicitado: $modelName');

    try {
      final response = await _dio.get(
        '$hostUrl/api/tags',
        options: Options(responseType: ResponseType.json),
      );

      if (response.statusCode == 200) {
        _isLoaded = true;
        _activeModel = modelName;
        final data = response.data;
        final models = (data is Map && data['models'] is List)
            ? (data['models'] as List)
                  .map((m) => m is Map ? m['name']?.toString() : '')
                  .where((s) => s != null && s.isNotEmpty)
                  .join(', ')
            : 'desconocidos';

        debugPrint('[OllamaRuntime] Servidor Ollama ONLINE en $hostUrl');
        debugPrint('[OllamaRuntime] Modelos disponibles en el host: $models');
        debugPrint(
          '[OllamaRuntime] Inferencia local activada para: $modelName',
        );
      } else {
        _isLoaded = false;
        debugPrint(
          '[OllamaRuntime] Servidor respondió con código ${response.statusCode}. Fallback activado.',
        );
      }
    } catch (e) {
      _isLoaded = false;
      debugPrint(
        '[OllamaRuntime] No se pudo contactar con Ollama en $hostUrl.',
      );
      debugPrint(
        '[OllamaRuntime] Causa: $e. Se utilizará el motor de reglas determinista local.',
      );
    }
  }

  @override
  Future<String> generateResponse(String prompt) async {
    final sw = Stopwatch()..start();

    _logDevBanner('PETICIÓN INFERENCIA IA LOCAL (OLLAMA)');
    debugPrint('  Endpoint: $hostUrl/api/chat');
    debugPrint('  Modelo: $modelName');
    debugPrint('  Prompt: $prompt');
    debugPrint('────────────────────────────────────────────────────────────');

    try {
      final response = await _dio.post(
        '$hostUrl/api/chat',
        data: {
          'model': modelName,
          'messages': [
            {
              'role': 'system',
              'content':
                  'Eres un tutor pedagógico y experto en aerófonos andinos (Quena, Zampoña y Tarka) '
                  'de la academia Aliento Andino. Responde en español de forma concisa, cálida y pedagógica '
                  'en un máximo de 2 o 3 oraciones.',
            },
            {'role': 'user', 'content': prompt},
          ],
          'stream': false,
        },
      );

      sw.stop();

      if (response.statusCode == 200 && response.data is Map) {
        final data = response.data as Map;
        final message = data['message'];
        final content = message is Map ? message['content']?.toString() : null;

        debugPrint('  Código HTTP: ${response.statusCode}');
        debugPrint('  Latencia local: ${sw.elapsedMilliseconds} ms');
        debugPrint('  Tokens generados: ${data['eval_count'] ?? 'N/A'}');
        debugPrint('  Respuesta IA: $content');
        debugPrint(
          '────────────────────────────────────────────────────────────',
        );

        if (content != null && content.trim().isNotEmpty) {
          return content.trim();
        }
      }

      throw Exception('Respuesta vacía o formato inválido de Ollama');
    } catch (e) {
      sw.stop();
      debugPrint(
        '[OllamaRuntime] Error durante la inferencia local (${sw.elapsedMilliseconds} ms): $e',
      );
      debugPrint('[OllamaRuntime] Conmutando a fallback pedagógico on-device.');
      rethrow;
    }
  }

  @override
  void dispose() {
    _isLoaded = false;
    _activeModel = null;
  }

  void _logDevBanner(String title) {
    debugPrint(
      '\n============================================================',
    );
    debugPrint('  [LOCAL AI / OLLAMA] $title');
    debugPrint('============================================================');
  }
}
