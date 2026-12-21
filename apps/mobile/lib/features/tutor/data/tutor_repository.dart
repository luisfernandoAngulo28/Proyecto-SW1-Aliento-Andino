import 'package:dio/dio.dart';

import '../../../core/connectivity/connectivity_service.dart';
import '../../../core/network/api_client.dart';
import '../offline/offline_faq_assistant.dart';

/// Un mensaje de la conversación con el tutor.
class TutorMessage {
  final String role; // 'user' | 'model'
  final String text;
  final List<TutorAction> actions;

  const TutorMessage({
    required this.role,
    required this.text,
    this.actions = const [],
  });

  Map<String, dynamic> toJson() => {'role': role, 'text': text};
}

/// Una acción de UI que el cliente debe ejecutar (navegar, resaltar, etc.).
class TutorAction {
  final String tool;
  final Map<String, dynamic> args;
  const TutorAction({required this.tool, required this.args});

  factory TutorAction.fromJson(Map<String, dynamic> json) => TutorAction(
    tool: (json['tool'] as String?) ?? '',
    args: (json['args'] as Map<String, dynamic>?) ?? const {},
  );
}

/// Respuesta del agente: texto + acciones.
class TutorReply {
  final String reply;
  final List<TutorAction> actions;
  const TutorReply({required this.reply, required this.actions});

  factory TutorReply.fromJson(Map<String, dynamic> json) => TutorReply(
    reply: (json['reply'] as String?) ?? '',
    actions: ((json['actions'] as List<dynamic>?) ?? const [])
        .map((e) => TutorAction.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// Repositorio del agente tutor de IA.
///
/// Arquitectura por capas (router): con internet usa **Gemini/Vertex** (la
/// nube, para lo avanzado); sin internet —o si la nube falla— responde con el
/// **asistente FAQ offline** ([OfflineFaqAssistant]). Así Vivi *siempre*
/// responde algo y da lo mejor cuando hay conexión.
class TutorRepository {
  final ApiClient _apiClient;
  final ConnectivityService? _connectivity;
  final OfflineFaqAssistant? _offline;

  /// Conversación persistente con Vivi durante la sesión de la app: sobrevive
  /// al cierre del chat para que el usuario pueda retomarla.
  final List<TutorMessage> conversation = [];

  TutorRepository({
    required ApiClient apiClient,
    ConnectivityService? connectivity,
    OfflineFaqAssistant? offlineAssistant,
  }) : _apiClient = apiClient,
       _connectivity = connectivity,
       _offline = offlineAssistant;

  void clearConversation() => conversation.clear();

  /// Punto de entrada: enruta entre la nube (Gemini) y el FAQ offline.
  Future<TutorReply> chat(
    String message,
    List<TutorMessage> history, {
    String? currentRoute,
  }) async {
    final online = await _isOnline();
    if (online) {
      try {
        final remote = await _chatRemote(
          message,
          history,
          currentRoute: currentRoute,
        );
        if (remote.actions.isEmpty) {
          final inferred = inferActions(message, remote.reply);
          if (inferred.isNotEmpty) {
            return TutorReply(reply: remote.reply, actions: inferred);
          }
        }
        return remote;
      } catch (_) {
        // La nube falló a mitad (timeout / red): intentamos el FAQ local.
        final local = await _offline?.bestMatch(message);
        if (local != null &&
            local.score >= OfflineFaqAssistant.matchThreshold) {
          return _replyFromFaq(local, query: message);
        }
        rethrow;
      }
    }

    // Sin conexión: responde el cerebro offline.
    final local = await _offline?.bestMatch(message);
    if (local != null && local.score >= OfflineFaqAssistant.matchThreshold) {
      return _replyFromFaq(local, query: message);
    }
    return const TutorReply(
      reply:
          'Estás sin conexión 📴. Puedo ayudarte con dudas básicas de la app '
          '(guardar lecciones, rankings, progreso, modo offline, perfil…). '
          'Para preguntas más complejas, volvé a intentar cuando tengas internet.',
      actions: [],
    );
  }

  Future<bool> _isOnline() async {
    final conn = _connectivity;
    if (conn == null) return true;
    try {
      return await conn.isOnline;
    } catch (_) {
      return true; // ante la duda, intentamos la nube
    }
  }

  TutorReply _replyFromFaq(FaqMatch m, {String? query}) {
    List<TutorAction> actions = m.action == null ? const [] : [m.action!];
    if (actions.isEmpty && query != null) {
      actions = inferActions(query, m.answer);
    }
    return TutorReply(
      reply: m.answer,
      actions: actions,
    );
  }

  /// Deduce acciones agénticas según la consulta y respuesta si no vinieron explícitas.
  static List<TutorAction> inferActions(String query, [String replyText = '']) {
    final combined = '$query $replyText'.toLowerCase();

    if (combined.contains('leccion') ||
        combined.contains('lección') ||
        combined.contains('practic') ||
        combined.contains('tocar') ||
        combined.contains('cancion') ||
        combined.contains('canción') ||
        combined.contains('quena') ||
        combined.contains('zampoña') ||
        combined.contains('zampona') ||
        combined.contains('tarka')) {
      return const [
        TutorAction(
          tool: 'navigate_to',
          args: {'route': '/lessons'},
        ),
        TutorAction(
          tool: 'highlight_element',
          args: {
            'target': 'first_lesson_card',
            'route': '/lessons',
            'hint': 'Toca aquí para abrir una lección y comenzar tu práctica.',
          },
        ),
      ];
    } else if (combined.contains('ranking') ||
        combined.contains('posicion') ||
        combined.contains('posición') ||
        combined.contains('tabla') ||
        combined.contains('podio')) {
      return const [
        TutorAction(
          tool: 'navigate_to',
          args: {'route': '/rankings'},
        ),
        TutorAction(
          tool: 'highlight_element',
          args: {
            'target': 'rankings_tabs',
            'route': '/rankings',
            'hint': 'Alterna entre el ranking semanal y global.',
          },
        ),
      ];
    } else if (combined.contains('progres') ||
        combined.contains('racha') ||
        combined.contains('estadístic') ||
        combined.contains('estadistic') ||
        combined.contains('score')) {
      return const [
        TutorAction(
          tool: 'navigate_to',
          args: {'route': '/progress'},
        ),
        TutorAction(
          tool: 'highlight_element',
          args: {
            'target': 'progress_stats',
            'route': '/progress',
            'hint': 'Revisa tus métricas clave de práctica.',
          },
        ),
      ];
    } else if (combined.contains('social') ||
        combined.contains('feed') ||
        combined.contains('publica') ||
        combined.contains('post') ||
        combined.contains('comunidad')) {
      return const [
        TutorAction(
          tool: 'navigate_to',
          args: {'route': '/social'},
        ),
        TutorAction(
          tool: 'highlight_element',
          args: {
            'target': 'create_post_button',
            'route': '/social',
            'hint': 'Publica tu avance en la comunidad.',
          },
        ),
      ];
    } else if (combined.contains('perfil') ||
        combined.contains('cuenta') ||
        combined.contains('guardad') ||
        combined.contains('grabacion') ||
        combined.contains('grabación')) {
      return const [
        TutorAction(tool: 'navigate_to', args: {'route': '/profile'}),
      ];
    } else if (combined.contains('configura') ||
        combined.contains('notifica') ||
        combined.contains('ajuste')) {
      return const [
        TutorAction(tool: 'navigate_to', args: {'route': '/settings'}),
      ];
    } else if (combined.contains('calibr') ||
        combined.contains('soplo') ||
        combined.contains('respiraci') ||
        combined.contains('micrófono') ||
        combined.contains('microfono')) {
      return const [
        TutorAction(tool: 'navigate_to', args: {'route': '/calibration'}),
      ];
    }

    return const [];
  }

  /// Llama al agente Gemini/Vertex en el backend (capa avanzada, online).
  Future<TutorReply> _chatRemote(
    String message,
    List<TutorMessage> history, {
    String? currentRoute,
  }) async {
    final response = await _apiClient.dio.post(
      '/tutor/chat',
      data: {
        'message': message,
        // Solo enviamos los últimos turnos para acotar el contexto.
        'history': history
            .take(10)
            .map((m) => m.toJson())
            .toList(growable: false),
        'current_route': ?currentRoute,
      },
      // El agente encadena varias llamadas a Gemini (razonar + acciones),
      // así que damos un timeout más amplio que el global (15s).
      options: Options(
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
      ),
    );
    return TutorReply.fromJson(response.data as Map<String, dynamic>);
  }
}
