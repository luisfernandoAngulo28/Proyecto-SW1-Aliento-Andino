import { Component, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { HttpClient } from '@angular/common/http';
import { LucideBot, LucideSend, LucideX } from '@lucide/angular';
import { firstValueFrom, timeout } from 'rxjs';

// Modelo de Ollama usado por el agente de soporte (debe existir en `ollama list`).
const OLLAMA_MODEL = 'qwen2.5:7b-instruct';

interface ChatMessage {
  role: 'user' | 'assistant';
  text: string;
  isLocal: boolean;
  time: string;
}

@Component({
  selector: 'app-support-agent-widget',
  standalone: true,
  imports: [CommonModule, FormsModule, LucideBot, LucideSend, LucideX],
  template: `
    <!-- Floating toggle button -->
    <button
      class="support-fab"
      (click)="toggleOpen()"
      [attr.aria-label]="
        isOpen() ? 'Cerrar agente de soporte' : 'Abrir agente de soporte con IA Local'
      "
      title="Soporte con IA Local (Ollama)"
    >
      @if (isOpen()) {
        <svg lucideX [size]="24"></svg>
      } @else {
        <svg lucideBot [size]="26"></svg>
      }
    </button>

    <!-- Support Chat Window -->
    @if (isOpen()) {
      <div class="chat-window">
        <!-- Header -->
        <div class="chat-header">
          <div class="header-info">
            <div class="bot-avatar">
              <svg lucideBot [size]="20"></svg>
            </div>
            <div>
              <div class="title-row">
                <span class="bot-title">Soporte IA Local</span>
                <span class="ollama-badge">Ollama / Local</span>
              </div>
              <span class="bot-subtitle">Inferencia On-Device / Host</span>
            </div>
          </div>
          <button class="close-btn" (click)="toggleOpen()" title="Cerrar">
            <svg lucideX [size]="18"></svg>
          </button>
        </div>

        <!-- Messages Area -->
        <div class="chat-body">
          @for (msg of messages(); track $index) {
            <div class="message-row" [class.user]="msg.role === 'user'">
              <div class="message-bubble" [class.user-bubble]="msg.role === 'user'">
                <p class="message-text">{{ msg.text }}</p>
                <div class="message-meta">
                  <span>{{ msg.time }}</span>
                  @if (msg.role === 'assistant') {
                    <span class="local-tag">• IA Local</span>
                  }
                </div>
              </div>
            </div>
          }

          @if (isLoading()) {
            <div class="message-row">
              <div class="message-bubble loading-bubble">
                <div class="dots-spinner"><span></span><span></span><span></span></div>
                <span class="loading-label">Generando con IA Local...</span>
              </div>
            </div>
          }
        </div>

        <!-- Quick Suggestions -->
        <div class="suggestions-row">
          @for (s of suggestions; track s) {
            <button class="suggestion-chip" (click)="sendQuery(s)">
              {{ s }}
            </button>
          }
        </div>

        <!-- Input Bar -->
        <form class="chat-input-bar" (ngSubmit)="sendCurrentInput()">
          <input
            type="text"
            [(ngModel)]="currentInput"
            name="query"
            placeholder="Pregunta sobre la plataforma, lecciones o afinación..."
            [disabled]="isLoading()"
          />
          <button
            type="submit"
            [disabled]="!currentInput.trim() || isLoading()"
            aria-label="Enviar"
          >
            <svg lucideSend [size]="18"></svg>
          </button>
        </form>
      </div>
    }
  `,
  styles: [
    `
      .support-fab {
        position: fixed;
        bottom: 24px;
        right: 24px;
        width: 56px;
        height: 56px;
        border-radius: 50%;
        background: linear-gradient(135deg, #0284c7 0%, #06b6d4 100%);
        color: white;
        border: none;
        box-shadow: 0 4px 14px rgba(2, 132, 199, 0.4);
        display: flex;
        align-items: center;
        justify-content: center;
        cursor: pointer;
        z-index: 1000;
        transition:
          transform 0.2s,
          box-shadow 0.2s;
      }

      .support-fab:hover {
        transform: scale(1.06);
        box-shadow: 0 6px 20px rgba(2, 132, 199, 0.55);
      }

      .chat-window {
        position: fixed;
        bottom: 92px;
        right: 24px;
        width: 380px;
        max-width: calc(100vw - 48px);
        height: 520px;
        max-height: calc(100vh - 120px);
        background: var(--bg-surface, #ffffff);
        color: var(--text-primary, #0f172a);
        border: 1px solid var(--border-color, #e2e8f0);
        border-radius: 16px;
        box-shadow: 0 10px 30px rgba(0, 0, 0, 0.15);
        display: flex;
        flex-direction: column;
        z-index: 1000;
        overflow: hidden;
      }

      :host-context([data-theme='dark']) .chat-window {
        background: #111827;
        color: #f8fafc;
        border-color: #1f2937;
      }

      .chat-header {
        padding: 14px 16px;
        background: var(--bg-header, #f8fafc);
        border-bottom: 1px solid var(--border-color, #e2e8f0);
        display: flex;
        align-items: center;
        justify-content: space-between;
      }

      :host-context([data-theme='dark']) .chat-header {
        background: #1e293b;
        border-color: #334155;
      }

      .header-info {
        display: flex;
        align-items: center;
        gap: 10px;
      }

      .bot-avatar {
        width: 36px;
        height: 36px;
        border-radius: 8px;
        background: rgba(2, 132, 199, 0.15);
        color: #0284c7;
        display: flex;
        align-items: center;
        justify-content: center;
      }

      .title-row {
        display: flex;
        align-items: center;
        gap: 6px;
      }

      .bot-title {
        font-weight: 700;
        font-size: 14px;
      }

      .ollama-badge {
        font-size: 10px;
        background: rgba(16, 185, 129, 0.15);
        color: #059669;
        padding: 2px 6px;
        border-radius: 4px;
        font-weight: 600;
      }

      .bot-subtitle {
        font-size: 11px;
        color: #64748b;
      }

      .close-btn {
        background: transparent;
        border: none;
        color: #64748b;
        cursor: pointer;
        padding: 4px;
        border-radius: 6px;
      }

      .chat-body {
        flex: 1;
        overflow-y: auto;
        padding: 14px 16px;
        display: flex;
        flex-direction: column;
        gap: 12px;
      }

      .message-row {
        display: flex;
        justify-content: flex-start;
      }

      .message-row.user {
        justify-content: flex-end;
      }

      .message-bubble {
        max-width: 82%;
        padding: 10px 14px;
        border-radius: 14px;
        background: var(--bg-bubble, #f1f5f9);
        color: inherit;
        font-size: 13px;
        line-height: 1.45;
      }

      :host-context([data-theme='dark']) .message-bubble {
        background: #1e293b;
      }

      .user-bubble {
        background: #0284c7 !important;
        color: white !important;
        border-bottom-right-radius: 2px;
      }

      .message-text {
        margin: 0;
        white-space: pre-wrap;
      }

      .message-meta {
        font-size: 10px;
        color: #94a3b8;
        margin-top: 4px;
        display: flex;
        gap: 4px;
      }

      .user-bubble .message-meta {
        color: rgba(255, 255, 255, 0.75);
      }

      .local-tag {
        color: #10b981;
      }

      .loading-bubble {
        display: flex;
        align-items: center;
        gap: 8px;
        font-size: 12px;
        color: #64748b;
      }

      .dots-spinner {
        display: flex;
        gap: 3px;
      }

      .dots-spinner span {
        width: 5px;
        height: 5px;
        border-radius: 50%;
        background: #0284c7;
        animation: pulse 1s infinite alternate;
      }

      @keyframes pulse {
        from {
          opacity: 0.3;
          transform: scale(0.8);
        }
        to {
          opacity: 1;
          transform: scale(1.2);
        }
      }

      .suggestions-row {
        padding: 8px 12px;
        display: flex;
        gap: 6px;
        overflow-x: auto;
        border-top: 1px solid var(--border-color, #e2e8f0);
        background: var(--bg-footer, #fafafa);
      }

      :host-context([data-theme='dark']) .suggestions-row {
        background: #0f172a;
        border-color: #1e293b;
      }

      .suggestion-chip {
        white-space: nowrap;
        font-size: 11px;
        padding: 4px 10px;
        border-radius: 12px;
        background: transparent;
        border: 1px solid #0284c7;
        color: #0284c7;
        cursor: pointer;
        transition: all 0.15s;
      }

      .suggestion-chip:hover {
        background: rgba(2, 132, 199, 0.1);
      }

      .chat-input-bar {
        padding: 10px 14px;
        display: flex;
        gap: 8px;
        border-top: 1px solid var(--border-color, #e2e8f0);
        background: var(--bg-surface, #ffffff);
      }

      :host-context([data-theme='dark']) .chat-input-bar {
        background: #111827;
        border-color: #1f2937;
      }

      .chat-input-bar input {
        flex: 1;
        padding: 8px 12px;
        border-radius: 8px;
        border: 1px solid #cbd5e1;
        font-size: 13px;
        outline: none;
        background: transparent;
        color: inherit;
      }

      :host-context([data-theme='dark']) .chat-input-bar input {
        border-color: #334155;
      }

      .chat-input-bar button {
        background: #0284c7;
        color: white;
        border: none;
        border-radius: 8px;
        width: 36px;
        height: 36px;
        display: flex;
        align-items: center;
        justify-content: center;
        cursor: pointer;
      }

      .chat-input-bar button:disabled {
        opacity: 0.5;
        cursor: not-allowed;
      }
    `,
  ],
})
export class SupportAgentWidgetComponent {
  private http = inject(HttpClient);

  isOpen = signal<boolean>(false);
  isLoading = signal<boolean>(false);
  currentInput = '';

  suggestions = ['¿Cómo afino mi Quena?', '¿Cómo funciona el modo offline?', 'Soporte humano'];

  messages = signal<ChatMessage[]>([
    {
      role: 'assistant',
      text: '¡Hola! Soy el agente de soporte con IA Local de Aliento Andino. Puedo orientarte sobre afinación de aerófonos andinos (Quena, Zampoña, Tarka), administración de lecciones o soporte técnico.',
      isLocal: true,
      time: new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }),
    },
  ]);

  toggleOpen(): void {
    this.isOpen.update((v) => !v);
  }

  sendCurrentInput(): void {
    if (!this.currentInput.trim() || this.isLoading()) return;
    const text = this.currentInput.trim();
    this.currentInput = '';
    this.sendQuery(text);
  }

  async sendQuery(query: string): Promise<void> {
    const time = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    this.messages.update((list) => [...list, { role: 'user', text: query, isLocal: true, time }]);

    this.isLoading.set(true);

    // Intentar responder mediante Ollama local primero
    try {
      console.log('==================== [OLLAMA LOCAL AI WEB] ====================');
      console.log('POST http://localhost:11434/api/chat');
      console.log('Model:', OLLAMA_MODEL);
      console.log('Prompt:', query);

      const response = await firstValueFrom(
        this.http
          .post<{ message?: { content?: string } }>('http://localhost:11434/api/chat', {
            model: OLLAMA_MODEL,
            messages: [
              {
                role: 'system',
                content:
                  'Eres el agente de soporte de Aliento Andino para aerófonos andinos (Quena, Zampoña, Tarka). ' +
                  'Responde en español de forma concisa, cálida y profesional.',
              },
              { role: 'user', content: query },
            ],
            stream: false,
          })
          .pipe(timeout(45000)),
      );

      const answer = response?.message?.content?.trim();
      if (answer) {
        console.log('[OLLAMA LOCAL AI WEB] Respuesta recibida:', answer);
        console.log('================================================================');
        this.addReply(answer);
        return;
      }
    } catch (e) {
      console.warn(
        '[OLLAMA LOCAL AI WEB] Ollama no disponible en localhost:11434 o en timeout. Aplicando base de conocimiento local.',
        e,
      );
    } finally {
      this.isLoading.set(false);
    }

    // Fallback de base de conocimiento andina local
    const fallbackAnswer = this.resolveLocalKnowledge(query);
    this.addReply(fallbackAnswer);
  }

  private addReply(text: string): void {
    const time = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    this.messages.update((list) => [...list, { role: 'assistant', text, isLocal: true, time }]);
  }

  private resolveLocalKnowledge(query: string): string {
    const q = query.toLowerCase();
    if (q.includes('humano') || q.includes('contacto') || q.includes('email')) {
      return 'Puedes contactar directamente al equipo de soporte humano escribiendo a soporte@alientoandino.org. Atendemos de lunes a viernes.';
    }
    if (q.includes('quena')) {
      return 'Para la Quena, mantén un ángulo de 45° respecto a la barbilla y cubre completamente los orificios con las yemas para asegurar la primera octava (Sol4 a Sol5).';
    }
    if (q.includes('zampoña') || q.includes('siku')) {
      return 'En la Zampoña, orienta el soplo perpendicular al borde de los tubos con ataque "tu". Recuerda alternar adecuadamente entre las hileras Ira (6) y Arka (7).';
    }
    if (q.includes('tarka')) {
      return 'La Tarka requiere un ataque de aire firme para activar su sonido característico (tara). Sella bien los 6 orificios rectangulares.';
    }
    if (q.includes('offline') || q.includes('conexión') || q.includes('sin internet')) {
      return 'La app móvil almacena las lecciones en SQLite local (Drift). Puedes practicar sin internet y tus sesiones se sincronizarán al reconectar.';
    }
    return 'Entiendo tu consulta. Puedes revisar nuestras guías de digitación en el panel administrativo o consultar con soporte humano en soporte@alientoandino.org.';
  }
}
