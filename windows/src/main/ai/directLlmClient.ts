// Direct HTTPS SSE / NDJSON streaming client for BYOK APIs (Anthropic, OpenAI, OpenRouter, Gemini) & Ollama (`EXP07`).

import { AIStreamEvent, ActiveAITaskHandle } from './agentHarnessAdapters';
import { BYOK_PROVIDERS } from './aiAgentRegistry';

export interface DirectChatTurn {
  role: 'user' | 'assistant';
  content: string;
}

export function parseAnthropicSSEData(jsonLine: string): AIStreamEvent[] {
  try {
    const obj = JSON.parse(jsonLine) as Record<string, unknown>;
    if (obj.type === 'content_block_delta' && obj.delta && typeof obj.delta === 'object') {
      const d = obj.delta as Record<string, unknown>;
      if (typeof d.text === 'string') return [{ type: 'assistant_delta', text: d.text }];
      if (typeof d.thinking === 'string') return [{ type: 'thinking_delta', text: d.thinking }];
    }
    if (obj.type === 'error' && obj.error && typeof obj.error === 'object') {
      const msg = (obj.error as Record<string, unknown>).message;
      if (typeof msg === 'string') return [{ type: 'turn_failed', errorMessage: msg }];
    }
  } catch {
    // Ignore malformed partial
  }
  return [];
}

export function parseOpenAISSEData(jsonLine: string): AIStreamEvent[] {
  const trimmed = jsonLine.trim();
  if (!trimmed || trimmed === '[DONE]') return [];
  try {
    const obj = JSON.parse(trimmed) as Record<string, unknown>;
    if (obj.error && typeof obj.error === 'object') {
      const msg = (obj.error as Record<string, unknown>).message;
      if (typeof msg === 'string') return [{ type: 'turn_failed', errorMessage: msg }];
    }
    const choices = Array.isArray(obj.choices) ? obj.choices : [];
    const first = choices[0] as Record<string, unknown> | undefined;
    const delta = (first?.delta && typeof first.delta === 'object' ? first.delta : null) as Record<string, unknown> | null;
    if (!delta) return [];
    const events: AIStreamEvent[] = [];
    if (typeof delta.reasoning_content === 'string' && delta.reasoning_content) {
      events.push({ type: 'thinking_delta', text: delta.reasoning_content });
    }
    if (typeof delta.content === 'string' && delta.content) {
      events.push({ type: 'assistant_delta', text: delta.content });
    }
    return events;
  } catch {
    return [];
  }
}

export function parseGeminiSSEData(jsonLine: string): AIStreamEvent[] {
  try {
    const obj = JSON.parse(jsonLine) as Record<string, unknown>;
    if (obj.error && typeof obj.error === 'object') {
      const msg = (obj.error as Record<string, unknown>).message;
      if (typeof msg === 'string' && msg) return [{ type: 'turn_failed', errorMessage: msg }];
    }
    const candidates = Array.isArray(obj.candidates) ? obj.candidates : [];
    const first = candidates[0] as Record<string, unknown> | undefined;
    const content = (first?.content && typeof first.content === 'object' ? first.content : null) as Record<string, unknown> | null;
    const parts = Array.isArray(content?.parts) ? content.parts : [];
    const events: AIStreamEvent[] = [];
    for (const part of parts) {
      if (part && typeof part === 'object' && typeof (part as Record<string, unknown>).text === 'string') {
        const text = (part as Record<string, unknown>).text as string;
        if ((part as Record<string, unknown>).thought === true) {
          events.push({ type: 'thinking_delta', text });
        } else {
          events.push({ type: 'assistant_delta', text });
        }
      }
    }
    return events;
  } catch {
    return [];
  }
}

export function parseOllamaNDJSONLine(jsonLine: string): { events: AIStreamEvent[]; done: boolean } {
  try {
    const obj = JSON.parse(jsonLine) as Record<string, unknown>;
    const done = Boolean(obj.done);
    if (typeof obj.error === 'string') {
      return { events: [{ type: 'turn_failed', errorMessage: obj.error }], done: true };
    }
    const msg = (obj.message && typeof obj.message === 'object' ? obj.message : null) as Record<string, unknown> | null;
    if (msg && typeof msg.content === 'string' && msg.content) {
      return { events: [{ type: 'assistant_delta', text: msg.content }], done };
    }
    return { events: [], done };
  } catch {
    return { events: [], done: false };
  }
}

export function startDirectLLMStream(opts: {
  providerId: string;
  modelId: string;
  systemInstructions: string;
  history: readonly DirectChatTurn[];
  apiKey: string | null;
  ollamaBaseURL: string;
  customOpenAIBaseURL: string;
  onEvent: (event: AIStreamEvent) => void;
}): ActiveAITaskHandle {
  const controller = new AbortController();

  void (async () => {
    try {
      let url: string;
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      let body: Record<string, unknown>;
      let mode: 'anthropic' | 'openai' | 'gemini' | 'ollama';

      if (opts.providerId === 'ollama:local') {
        mode = 'ollama';
        url = `${opts.ollamaBaseURL.replace(/\/+$/, '')}/api/chat`;
        const messages = [
          ...(opts.systemInstructions.trim() ? [{ role: 'system', content: opts.systemInstructions.trim() }] : []),
          ...opts.history,
        ];
        body = { model: opts.modelId, stream: true, messages };
      } else {
        if (!opts.apiKey) {
          const friendlyName = BYOK_PROVIDERS.find((p) => p.id === opts.providerId)?.displayName ?? opts.providerId;
          opts.onEvent({
            type: 'turn_failed',
            errorMessage: `Missing API key for ${friendlyName}. Configure it in Settings → AI & Agents.`,
          });
          return;
        }

        if (opts.providerId === 'byok:anthropic') {
          mode = 'anthropic';
          url = 'https://api.anthropic.com/v1/messages';
          headers['x-api-key'] = opts.apiKey;
          headers['anthropic-version'] = '2023-06-01';
          body = {
            model: opts.modelId,
            max_tokens: 4096,
            stream: true,
            messages: opts.history,
            ...(opts.systemInstructions.trim() ? { system: opts.systemInstructions.trim() } : {}),
          };
        } else if (opts.providerId === 'byok:gemini') {
          const trimmedModel = opts.modelId.trim();
          if (!trimmedModel || trimmedModel.includes('..') || /[\\/:?#]/.test(trimmedModel)) {
            opts.onEvent({
              type: 'turn_failed',
              errorMessage: `Invalid Gemini model identifier: ${opts.modelId}`,
            });
            return;
          }
          mode = 'gemini';
          url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(trimmedModel)}:streamGenerateContent?alt=sse`;
          headers['x-goog-api-key'] = opts.apiKey;
          body = {
            contents: opts.history.map((t) => ({
              role: t.role === 'assistant' ? 'model' : 'user',
              parts: [{ text: t.content }],
            })),
            ...(opts.systemInstructions.trim()
              ? { systemInstruction: { parts: [{ text: opts.systemInstructions.trim() }] } }
              : {}),
          };
        } else {
          mode = 'openai';
          if (opts.providerId === 'byok:openrouter') {
            const base = opts.customOpenAIBaseURL.replace(/\/+$/, '');
            try {
              const parsed = new URL(base);
              const isLoopback =
                parsed.hostname === 'localhost' ||
                parsed.hostname === '127.0.0.1' ||
                parsed.hostname === '::1' ||
                parsed.hostname === '[::1]';
              if (parsed.protocol !== 'https:' && !(parsed.protocol === 'http:' && isLoopback)) {
                opts.onEvent({
                  type: 'turn_failed',
                  errorMessage: 'Custom OpenAI-compatible endpoints must use HTTPS (or http://localhost for local servers).',
                });
                return;
              }
            } catch {
              opts.onEvent({
                type: 'turn_failed',
                errorMessage: 'Invalid custom OpenAI-compatible endpoint URL.',
              });
              return;
            }
            url = `${base}/chat/completions`;
          } else if (opts.providerId === 'byok:grok') {
            url = 'https://api.x.ai/v1/chat/completions';
          } else {
            url = 'https://api.openai.com/v1/chat/completions';
          }
          headers.Authorization = `Bearer ${opts.apiKey}`;
          const messages = [
            ...(opts.systemInstructions.trim() ? [{ role: 'system', content: opts.systemInstructions.trim() }] : []),
            ...opts.history,
          ];
          body = { model: opts.modelId, stream: true, messages };
        }
      }

      const res = await fetch(url, {
        method: 'POST',
        headers,
        body: JSON.stringify(body),
        signal: controller.signal,
      });
      if (!res.ok) {
        const snippet = (await res.text().catch(() => '')).trim().slice(0, 240);
        opts.onEvent({
          type: 'turn_failed',
          errorMessage: snippet
            ? `Provider returned HTTP ${res.status}: ${snippet}`
            : `Provider returned HTTP ${res.status}. Verify your API key and model name.`,
        });
        return;
      }
      if (!res.body) {
        opts.onEvent({ type: 'turn_completed', finalMarkdown: '' });
        return;
      }

      const reader = res.body.getReader();
      const decoder = new TextDecoder();
      let buf = '';
      let accumulated = '';
      let failed = false;

      const processLine = (line: string): boolean => {
        if (!line) return false;
        if (mode === 'ollama') {
          const parsed = parseOllamaNDJSONLine(line);
          for (const ev of parsed.events) {
            if (ev.type === 'assistant_delta') accumulated += ev.text;
            if (ev.type === 'turn_failed') failed = true;
            opts.onEvent(ev);
          }
          return parsed.done || failed;
        }
        if (line.startsWith('data:')) {
          const data = line.slice(5).trim();
          const events =
            mode === 'anthropic'
              ? parseAnthropicSSEData(data)
              : mode === 'gemini'
                ? parseGeminiSSEData(data)
                : parseOpenAISSEData(data);
          for (const ev of events) {
            if (ev.type === 'assistant_delta') accumulated += ev.text;
            if (ev.type === 'turn_failed') failed = true;
            opts.onEvent(ev);
          }
          return failed;
        }
        return false;
      };

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        buf += decoder.decode(value, { stream: true });
        let nl = buf.indexOf('\n');
        let stopEarly = false;
        while (nl >= 0) {
          const line = buf.slice(0, nl).trim();
          buf = buf.slice(nl + 1);
          nl = buf.indexOf('\n');
          if (processLine(line)) {
            stopEarly = true;
            break;
          }
        }
        if (stopEarly || failed) break;
      }

      // Flush final decoder bytes and any trailing SSE/NDJSON line without a terminating newline.
      buf += decoder.decode();
      if (!failed && buf.trim()) {
        for (const trailing of buf.split(/\r?\n/)) {
          if (processLine(trailing.trim())) break;
        }
      }

      if (!failed) {
        opts.onEvent({ type: 'turn_completed', finalMarkdown: accumulated });
      }
    } catch (err) {
      if ((err as { name?: string })?.name === 'AbortError') return;
      opts.onEvent({
        type: 'turn_failed',
        errorMessage: err instanceof Error ? err.message : String(err),
      });
    }
  })();

  return {
    sendApprovalResponse(): void {},
    cancel(): void {
      controller.abort();
    },
    cancelAndWait(): Promise<void> {
      controller.abort();
      return Promise.resolve();
    },
  };
}
