import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../tutor/data/tutor_repository.dart';
import '../../data/local_support_service.dart';

/// Pantalla del **Agente de Soporte y Ayuda Accesible** de Aliento Andino.
///
/// Diseñada con foco estricto en accesibilidad (WCAG 2.1 AA / Ley de Fitts):
/// - Elementos interactivos con áreas táctiles mínimas de 48x48 px (52 px en acciones primarias).
/// - Anotaciones [Semantics] completas en todos los controles y mensajes para lectores de pantalla.
/// - Anuncios por voz automáticos vía [SemanticsService.sendAnnouncement] al recibir respuestas.
/// - Inferencia de **IA Local On-Device** con opción de modo sin conexión y privacidad total.
class SupportAgentScreen extends StatefulWidget {
  final LocalSupportService? service;

  const SupportAgentScreen({super.key, this.service});

  @override
  State<SupportAgentScreen> createState() => _SupportAgentScreenState();
}

class _SupportAgentScreenState extends State<SupportAgentScreen> {
  late final LocalSupportService _service;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocusNode = FocusNode();

  final List<SupportMessage> _messages = [];
  bool _isLoading = false;
  bool _forceLocalMode = true; // Por defecto: 100% IA Local en el dispositivo
  List<String> _suggestions = LocalSupportService.defaultSuggestions;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? LocalSupportService();

    // Mensaje de bienvenida inicial accesible
    _messages.add(
      SupportMessage(
        role: 'model',
        text:
            '¡Hola! Soy tu agente de soporte y ayuda accesible. Estoy procesando tus consultas con IA Local en tu dispositivo para garantizar rapidez y privacidad total. ¿En qué puedo orientarte hoy?',
        isLocal: true,
      ),
    );
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _announce(String message) {
    if (!mounted) return;
    try {
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        TextDirection.ltr,
      );
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleSubmitted(String text) async {
    final query = text.trim();
    if (query.isEmpty || _isLoading) return;

    setState(() {
      _messages.add(SupportMessage(role: 'user', text: query));
      _isLoading = true;
    });
    _inputController.clear();
    _scrollToBottom();

    try {
      final reply = await _service.handleQuery(
        query,
        forceLocal: _forceLocalMode,
        history: _messages,
      );

      if (!mounted) return;

      setState(() {
        _messages.add(
          SupportMessage(
            role: 'model',
            text: reply.reply,
            isLocal: reply.isLocal,
            action: reply.action,
          ),
        );
        _isLoading = false;
        if (reply.suggestions.isNotEmpty) {
          _suggestions = reply.suggestions;
        }
      });

      // Anunciar de inmediato a lectores de pantalla (TalkBack / VoiceOver)
      _announce('Respuesta del agente de soporte: ${reply.reply}');

      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          SupportMessage(
            role: 'model',
            text:
                'Ocurrió un inconveniente al procesar la respuesta. Por favor intenta reformular tu pregunta.',
            isLocal: true,
          ),
        );
        _isLoading = false;
      });
      _scrollToBottom();
    }
  }

  void _clearChat() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Limpiar conversación?'),
        content: const Text(
          'Se reiniciará el historial de mensajes del agente de soporte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() {
                _messages.clear();
                _messages.add(
                  SupportMessage(
                    role: 'model',
                    text:
                        'Conversación reiniciada. ¿En qué más puedo ayudarte con la app o tus aerófonos andinos?',
                    isLocal: _forceLocalMode,
                  ),
                );
                _suggestions = LocalSupportService.defaultSuggestions;
              });
              _announce('Conversación de soporte reiniciada.');
            },
            child: const Text('Limpiar'),
          ),
        ],
      ),
    );
  }

  void _executeAction(TutorAction action) {
    if (action.tool == 'navigate_to') {
      final route = action.args['route'] as String?;
      if (route != null && route.isNotEmpty) {
        context.push(route);
      }
    } else if (action.tool == 'contact_support') {
      final email =
          action.args['email'] as String? ?? 'soporte@alientoandino.org';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Escribe a nuestro equipo: $email'),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Cerrar', onPressed: () {}),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Agente de Soporte'),
        centerTitle: false,
        actions: [
          // Selector de modo de IA (Local vs Nube) con área táctil accesible >= 48px
          Semantics(
            label: _forceLocalMode
                ? 'Modo IA Local On-Device activado. Toca para permitir conexión en la nube.'
                : 'Modo IA Nube activado. Toca para forzar procesamiento local.',
            button: true,
            child: Tooltip(
              message: _forceLocalMode
                  ? 'IA Local On-Device (Privado y Offline)'
                  : 'IA Nube (Gemini)',
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  setState(() {
                    _forceLocalMode = !_forceLocalMode;
                  });
                  final modeText = _forceLocalMode
                      ? 'Cambiado a modo IA Local On-Device sin conexión'
                      : 'Cambiado a modo IA con conexión en la nube';
                  _announce(modeText);
                },
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _forceLocalMode
                            ? Icons.offline_bolt_rounded
                            : Icons.cloud_done_rounded,
                        size: 20,
                        color: _forceLocalMode ? AppTheme.success : cs.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _forceLocalMode ? 'Local' : 'Nube',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _forceLocalMode
                              ? AppTheme.success
                              : cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Semantics(
            label: 'Limpiar historial de conversación',
            button: true,
            child: IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Limpiar conversación',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: _clearChat,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Banner informativo de accesibilidad y privacidad
            _buildAccessibilityHeader(cs),

            // Historial de mensajes
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return _buildMessageBubble(msg, cs);
                },
              ),
            ),

            if (_isLoading)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _forceLocalMode
                          ? 'Consultando IA Local On-Device...'
                          : 'Procesando consulta...',
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

            // Chips accesibles de preguntas rápidas
            _buildSuggestionsBar(cs),

            // Barra de entrada accesible (Ley de Fitts)
            _buildInputBar(cs),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessibilityHeader(ColorScheme cs) {
    return Semantics(
      container: true,
      label: _forceLocalMode
          ? 'IA Local On-Device activada. Tus preguntas se procesan localmente sin enviar datos a internet.'
          : 'Modo conectado. Respuestas avanzadas con Gemini.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
        child: Row(
          children: [
            Icon(
              _forceLocalMode
                  ? Icons.verified_user_rounded
                  : Icons.cloud_queue_rounded,
              size: 18,
              color: _forceLocalMode ? AppTheme.success : cs.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _forceLocalMode
                    ? 'Inferencia 100% Local (On-Device) · Privacidad total'
                    : 'Modo Nube (Gemini) · Conectado',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(SupportMessage msg, ColorScheme cs) {
    final isUser = msg.role == 'user';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        container: true,
        label: isUser
            ? 'Tú dijiste: ${msg.text}'
            : 'El agente de soporte respondió: ${msg.text}',
        child: Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.84,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isUser ? cs.primary : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isUser ? 16 : 4),
                bottomRight: Radius.circular(isUser ? 4 : 16),
              ),
              border: isUser
                  ? null
                  : Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isUser) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.support_agent_rounded,
                        size: 16,
                        color: cs.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        msg.isLocal ? 'Agente Local' : 'Agente Nube',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: msg.isLocal ? AppTheme.success : cs.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  msg.text,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: isUser ? cs.onPrimary : cs.onSurface,
                  ),
                ),
                if (msg.action != null) ...[
                  const SizedBox(height: 10),
                  _buildActionButton(msg.action!, cs),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(TutorAction action, ColorScheme cs) {
    String label = 'Ver más';
    IconData icon = Icons.arrow_forward_rounded;

    if (action.tool == 'navigate_to') {
      final route = action.args['route'] as String? ?? '';
      if (route == '/calibration') {
        label = 'Ir a Calibración';
        icon = Icons.mic_rounded;
      } else if (route == '/lessons') {
        label = 'Explorar Lecciones';
        icon = Icons.music_note_rounded;
      } else if (route == '/progress') {
        label = 'Ver Mi Progreso';
        icon = Icons.bar_chart_rounded;
      } else {
        label = 'Ir a la pantalla';
      }
    } else if (action.tool == 'contact_support') {
      label = 'Escribir a soporte';
      icon = Icons.email_outlined;
    }

    return Semantics(
      button: true,
      label: 'Acción sugerida: $label',
      child: OutlinedButton.icon(
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: () => _executeAction(action),
      ),
    );
  }

  Widget _buildSuggestionsBar(ColorScheme cs) {
    if (_suggestions.isEmpty) return const SizedBox.shrink();

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _suggestions.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final text = _suggestions[index];
          return Semantics(
            button: true,
            label: 'Pregunta rápida accesible: $text',
            child: ActionChip(
              label: Text(text),
              avatar: const Icon(Icons.help_outline_rounded, size: 16),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              onPressed: () => _handleSubmitted(text),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInputBar(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              textField: true,
              label:
                  'Campo de texto: escribe tu consulta para el agente de soporte',
              hint: 'Escribe tu consulta aquí',
              child: TextField(
                controller: _inputController,
                focusNode: _inputFocusNode,
                textInputAction: TextInputAction.send,
                onSubmitted: _handleSubmitted,
                decoration: InputDecoration(
                  hintText: 'Pregunta sobre la app o aerófonos...',
                  hintStyle: TextStyle(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                  filled: true,
                  fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Botón de envío accesible con área táctil >= 52px (Ley de Fitts)
          Semantics(
            button: true,
            label: 'Enviar consulta al agente de soporte',
            child: SizedBox(
              width: 52,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: EdgeInsets.zero,
                ),
                onPressed: _isLoading
                    ? null
                    : () => _handleSubmitted(_inputController.text),
                child: const Icon(Icons.send_rounded, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
