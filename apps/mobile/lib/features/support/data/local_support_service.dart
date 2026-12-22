import 'dart:async';

import '../../../core/tutor/local_slm_engine.dart';
import '../../../core/tutor/ollama_slm_runtime.dart';
import '../../tutor/data/tutor_repository.dart';
import '../../tutor/offline/offline_faq_assistant.dart';

/// Un mensaje del chat con el agente de soporte accesible.
class SupportMessage {
  final String role; // 'user' | 'model'
  final String text;
  final bool isLocal;
  final TutorAction? action;
  final DateTime timestamp;

  SupportMessage({
    required this.role,
    required this.text,
    this.isLocal = true,
    this.action,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// Respuesta estructurada del agente de soporte.
class SupportReply {
  final String reply;
  final bool isLocal;
  final TutorAction? action;
  final List<String> suggestions;

  const SupportReply({
    required this.reply,
    this.isLocal = true,
    this.action,
    this.suggestions = const [],
  });
}

/// Servicio de soporte al usuario impulsado por **IA Local On-Device**.
///
/// Opera 100% en el dispositivo del usuario sin requerir conexión a internet ni
/// enviar datos fuera del terminal. Combina:
/// 1. Búsqueda semántica con embeddings livianos sobre la base de conocimiento FAQ.
/// 2. Motor determinista de reglas pedagógicas andinas ([RuleBasedTutorFallback]).
/// 3. Opcionalmente escala a la nube ([TutorRepository]) solo cuando el usuario
///    desactiva el modo local y existe conectividad activa.
class LocalSupportService {
  final OfflineFaqAssistant _faqAssistant;
  final RuleBasedTutorFallback _ruleFallback;
  final TutorRepository? _tutorRepository;
  final OllamaSlmRuntime? _ollamaRuntime;

  static const List<String> defaultSuggestions = [
    '¿Cómo calibro mi respiración?',
    'Hablar con soporte humano',
    '¿Cómo afino mi Quena o Zampoña?',
    '¿Cómo funciona el modo sin conexión?',
    '¿Cómo recupero mi contraseña?',
  ];

  LocalSupportService({
    OfflineFaqAssistant? faqAssistant,
    RuleBasedTutorFallback? ruleFallback,
    TutorRepository? tutorRepository,
    OllamaSlmRuntime? ollamaRuntime,
  }) : _faqAssistant = faqAssistant ?? OfflineFaqAssistant(),
       _ruleFallback = ruleFallback ?? const RuleBasedTutorFallback(),
       _tutorRepository = tutorRepository,
       _ollamaRuntime = ollamaRuntime ?? OllamaSlmRuntime();

  /// Procesa una consulta del usuario y genera una respuesta inmediata.
  Future<SupportReply> handleQuery(
    String query, {
    bool forceLocal = true,
    List<SupportMessage> history = const [],
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      return const SupportReply(
        reply: 'Por favor escribe tu consulta para poder ayudarte.',
        isLocal: true,
      );
    }

    final lower = cleanQuery.toLowerCase();

    // 1. Detección directa de solicitud de soporte humano
    if (lower.contains('humano') ||
        lower.contains('persona') ||
        lower.contains('contactar soporte') ||
        lower.contains('correo') ||
        lower.contains('email de soporte')) {
      return const SupportReply(
        reply:
            'Puedes contactar directamente con el equipo humano de Aliento Andino escribiendo a soporte@alientoandino.org. Atendemos consultas de lunes a viernes.',
        isLocal: true,
        action: TutorAction(
          tool: 'contact_support',
          args: {'email': 'soporte@alientoandino.org'},
        ),
        suggestions: [
          '¿Cómo calibro mi respiración?',
          '¿Cómo funciona el modo sin conexión?',
        ],
      );
    }

    // 2. Si el usuario no fuerza modo local, intentamos resolver con la nube si está disponible
    if (!forceLocal && _tutorRepository != null) {
      try {
        final tutorHistory = history
            .map((m) => TutorMessage(role: m.role, text: m.text))
            .toList(growable: false);
        final remote = await _tutorRepository.chat(
          cleanQuery,
          tutorHistory,
          currentRoute: '/support',
        );
        return SupportReply(
          reply: remote.reply,
          isLocal: false,
          action: remote.actions.isNotEmpty ? remote.actions.first : null,
          suggestions: defaultSuggestions.take(3).toList(),
        );
      } catch (_) {
        // Fallback transparente a IA Local On-Device si la red falla
      }
    }

    // 3. IA Local: Búsqueda Semántica en base de conocimiento FAQ
    final faqMatch = await _faqAssistant.bestMatch(cleanQuery);
    if (faqMatch != null &&
        faqMatch.score >= OfflineFaqAssistant.matchThreshold) {
      return SupportReply(
        reply: faqMatch.answer,
        isLocal: true,
        action: faqMatch.action,
        suggestions: _getContextualSuggestions(faqMatch.id),
      );
    }

    // 4. Inferencia con Motor de IA Local (Ollama) si el host está disponible
    final ollama = _ollamaRuntime;
    if (ollama != null) {
      try {
        if (!ollama.isLoaded) {
          await ollama.loadModel('llama3.2');
        }
        if (ollama.isLoaded) {
          final ollamaReply = await ollama.generateResponse(cleanQuery);
          if (ollamaReply.trim().isNotEmpty) {
            return SupportReply(
              reply: ollamaReply,
              isLocal: true,
              suggestions: defaultSuggestions.take(3).toList(),
            );
          }
        }
      } catch (_) {
        // Si Ollama no está activo en el host, se continúa con el fallback de reglas
      }
    }

    // 5. IA Local: Motor de reglas andinas pedagógicas si menciona aerófonos
    final isAndeanInstrument =
        lower.contains('quena') ||
        lower.contains('zampoña') ||
        lower.contains('zampona') ||
        lower.contains('siku') ||
        lower.contains('tarka') ||
        lower.contains('bisel') ||
        lower.contains('embocadura') ||
        lower.contains('orificio') ||
        lower.contains('digitacion');

    if (isAndeanInstrument) {
      final instrumentFeedback = _ruleFallback.generateFeedback(cleanQuery);
      return SupportReply(
        reply: instrumentFeedback,
        isLocal: true,
        action: const TutorAction(
          tool: 'navigate_to',
          args: {'route': '/lessons'},
        ),
        suggestions: const [
          '¿Cómo afino con el afinador?',
          '¿Cómo calibro mi respiración?',
        ],
      );
    }

    // 5. Fallback amigable local cuando no hay match directo
    return const SupportReply(
      reply:
          'No encontré una respuesta exacta en mi base local para esa consulta. '
          'Puedes probar preguntando sobre calibración de micrófono, afinación de Quena/Zampoña/Tarka, '
          'modo sin conexión o recuperación de contraseña. También puedes contactar a nuestro equipo humano en soporte@alientoandino.org.',
      isLocal: true,
      action: TutorAction(
        tool: 'contact_support',
        args: {'email': 'soporte@alientoandino.org'},
      ),
      suggestions: defaultSuggestions,
    );
  }

  List<String> _getContextualSuggestions(String matchId) {
    switch (matchId) {
      case 'registro':
      case 'recuperar_password':
        return [
          '¿Cómo me registro?',
          '¿Cómo cambio mi contraseña?',
          'Hablar con soporte humano',
        ];
      case 'calibracion_respiratoria':
        return [
          '¿Cómo uso el afinador?',
          '¿Cómo funciona el modo sin conexión?',
        ];
      case 'modo_offline':
        return ['¿Cómo guardo una lección?', '¿Dónde veo mi progreso?'];
      case 'quena_sellado_orificios':
      case 'quena_angulo_bisel':
        return ['¿Cómo afino la Quena?', '¿Cómo corrijo mi postura?'];
      default:
        return defaultSuggestions.take(3).toList();
    }
  }
}
