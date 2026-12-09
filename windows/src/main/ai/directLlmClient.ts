// Direct HTTPS SSE / NDJSON streaming client for BYOK APIs (Anthropic, OpenAI, OpenRouter, Gemini, Grok) & Ollama (`EXP07`).

import fs from 'node:fs';
import path from 'node:path';
import {
  resolveOpenAIReasoningEffort,
  supportsAnthropicThinking,
  supportsGeminiThinking,
} from '../../shared/aiHelpers';
import { AIStreamEvent, ActiveAITaskHandle } from './agentHarnessAdapters';
import { BYOK_PROVIDERS } from './aiAgentRegistry';

export interface DirectChatTurn {
  role: 'user' | 'assistant';
  content: string;
  attachedFilePaths?: readonly string[];
  images?: readonly LoadedImageAttachment[];
  textFiles?: readonly LoadedTextAttachment[];
}

export interface LoadedImageAttachment {
  mimeType: string;
  base64: string;
}

export interface LoadedTextAttachment {
  name: string;
  content: string;
  truncated: boolean;
}

const IMAGE_MIME_BY_EXT: Record<string, string> = {
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.gif': 'image/gif',
};

const MAX_TEXT_ATTACHMENT_BYTES = 64 * 1024;

export async function loadDirectAttachments(filePaths: readonly string[] | undefined): Promise<{
  images: LoadedImageAttachment[];
  textFiles: LoadedTextAttachment[];
}> {
  if (!filePaths || filePaths.length === 0) return { images: [], textFiles: [] };
  const images: LoadedImageAttachment[] = [];
  const textFiles: LoadedTextAttachment[] = [];
  for (const fp of filePaths) {
    if (images.length >= 4 && textFiles.length >= 4) break;
    const ext = path.extname(fp).toLowerCase();
    const mimeType = IMAGE_MIME_BY_EXT[ext];
    try {
      const stat = await fs.promises.stat(fp);
      if (!stat.isFile() || stat.size === 0) continue;
      if (mimeType) {
        if (images.length >= 4 || stat.size > 8 * 1024 * 1024) continue;
        const buf = await fs.promises.readFile(fp);
        images.push({ mimeType, base64: buf.toString('base64') });
      } else {
        if (textFiles.length >= 4 || stat.size > 512 * 1024) continue;
        const buf = await fs.promises.readFile(fp);
        // Skip binary files containing NUL bytes
        const probeLen = Math.min(buf.length, 4096);
        let hasNull = false;
        for (let i = 0; i < probeLen; i++) {
          if (buf[i] === 0) {
            hasNull = true;
            break;
          }
        }
        if (hasNull) continue;
        const truncated = buf.length > MAX_TEXT_ATTACHMENT_BYTES;
        const slice = truncated ? buf.subarray(0, MAX_TEXT_ATTACHMENT_BYTES) : buf;
        textFiles.push({
          name: path.basename(fp),
          content: slice.toString('utf8'),
          truncated,
        });
      }
    } catch {
      // Skip unreadable attachment
    }
  }
  return { images, textFiles };
}

function appendTextAttachments(content: string, textFiles: readonly LoadedTextAttachment[]): string {
  if (textFiles.length === 0) return content;
  const blocks = textFiles.map(
    (f) => `\n\n--- Attached file: ${f.name}${f.truncated ? ' (truncated to 64 KB)' : ''} ---\n${f.content}`
  );
  return `${content}${blocks.join('')}`;
}

export function buildDirectLLMRequestConfig(opts: {
  providerId: string;
  modelId: string;
  systemInstructions: string;
  history: readonly DirectChatTurn[];
  reasoningEffort?: 'default' | 'low' | 'medium' | 'high' | 'max';
  images: readonly LoadedImageAttachment[];
  textFiles: readonly LoadedTextAttachment[];
  apiKey: string | null;
  ollamaBaseURL: string;
  customOpenAIBaseURL: string;
}):
  | { ok: true; url: string; headers: Record<string, string>; body: Record<string, unknown>; mode: 'anthropic' | 'openai' | 'gemini' | 'ollama' }
  | { ok: false; errorMessage: string } {
  if (opts.providerId === 'apple:foundation') {
    return {
      ok: false,
      errorMessage:
        'Apple Intelligence is only available on macOS 26+. Choose a local Ollama model, CLI agent, or API key provider on Windows.',
    };
  }

  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  const lastIdx = opts.history.length - 1;
  const enrichedHistory = opts.history.map((t, idx) => {
    const turnTextFiles = t.textFiles && t.textFiles.length > 0 ? t.textFiles : idx === lastIdx && t.role === 'user' ? opts.textFiles : [];
    const turnImages = t.images && t.images.length > 0 ? t.images : idx === lastIdx && t.role === 'user' ? opts.images : [];
    return {
      role: t.role,
      content: appendTextAttachments(t.content, turnTextFiles),
      images: turnImages,
    };
  });

  if (opts.providerId === 'ollama:local') {
    const url = `${opts.ollamaBaseURL.replace(/\/+$/, '')}/api/chat`;
    const messages = [
      ...(opts.systemInstructions.trim() ? [{ role: 'system', content: opts.systemInstructions.trim() }] : []),
      ...enrichedHistory.map((t) =>
        t.role === 'user' && t.images.length > 0
          ? { role: t.role, content: t.content, images: t.images.map((im) => im.base64) }
          : { role: t.role, content: t.content }
      ),
    ];
    return { ok: true, url, headers, body: { model: opts.modelId, stream: true, messages }, mode: 'ollama' };
  }

  if (!opts.apiKey) {
    const friendlyName = BYOK_PROVIDERS.find((p) => p.id === opts.providerId)?.displayName ?? opts.providerId;
    return {
      ok: false,
      errorMessage: `Missing API key for ${friendlyName}. Configure it in Settings → AI & Agents.`,
    };
  }

  if (opts.providerId === 'byok:anthropic') {
    headers['x-api-key'] = opts.apiKey;
    headers['anthropic-version'] = '2023-06-01';
    const anthropicMessages = enrichedHistory.map((t) => {
      if (t.role === 'user' && t.images.length > 0) {
        return {
          role: 'user',
          content: [
            ...t.images.map((im) => ({
              type: 'image',
              source: { type: 'base64', media_type: im.mimeType, data: im.base64 },
            })),
            ...(t.content ? [{ type: 'text', text: t.content }] : []),
          ],
        };
      }
      return { role: t.role, content: t.content };
    });
    const effortBudget: Record<string, number> = { low: 1024, medium: 4096, high: 8192, max: 16384 };
    const budget =
      supportsAnthropicThinking(opts.modelId) && opts.reasoningEffort ? effortBudget[opts.reasoningEffort] : undefined;
    return {
      ok: true,
      url: 'https://api.anthropic.com/v1/messages',
      headers,
      mode: 'anthropic',
      body: {
        model: opts.modelId,
        max_tokens: budget ? Math.max(8192, budget + 4096) : 8192,
        stream: true,
        messages: anthropicMessages,
        ...(budget ? { thinking: { type: 'enabled', budget_tokens: budget } } : {}),
        ...(opts.systemInstructions.trim() ? { system: opts.systemInstructions.trim() } : {}),
      },
    };
  }

  if (opts.providerId === 'byok:gemini') {
    const trimmedModel = opts.modelId.trim();
    if (!trimmedModel || trimmedModel.includes('..') || /[\\/:?#]/.test(trimmedModel)) {
      return { ok: false, errorMessage: `Invalid Gemini model identifier: ${opts.modelId}` };
    }
    headers['x-goog-api-key'] = opts.apiKey;
    const geminiBudgetMap: Record<string, number> = { low: 1024, medium: 4096, high: 8192, max: 24576 };
    const thinkingBudget =
      supportsGeminiThinking(trimmedModel) && opts.reasoningEffort ? geminiBudgetMap[opts.reasoningEffort] : undefined;
    return {
      ok: true,
      url: `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(trimmedModel)}:streamGenerateContent?alt=sse`,
      headers,
      mode: 'gemini',
      body: {
        contents: enrichedHistory.map((t) => ({
          role: t.role === 'assistant' ? 'model' : 'user',
          parts:
            t.role === 'user' && t.images.length > 0
              ? [
                  ...t.images.map((im) => ({ inline_data: { mime_type: im.mimeType, data: im.base64 } })),
                  ...(t.content ? [{ text: t.content }] : []),
                ]
              : [{ text: t.content }],
        })),
        ...(thinkingBudget ? { generationConfig: { thinkingConfig: { thinkingBudget } } } : {}),
        ...(opts.systemInstructions.trim()
          ? { systemInstruction: { parts: [{ text: opts.systemInstructions.trim() }] } }
          : {}),
      },
    };
  }

  let url: string;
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
        return {
          ok: false,
          errorMessage: 'Custom OpenAI-compatible endpoints must use HTTPS (or http://localhost for local servers).',
        };
      }
    } catch {
      return { ok: false, errorMessage: 'Invalid custom OpenAI-compatible endpoint URL.' };
    }
    url = `${base}/chat/completions`;
  } else if (opts.providerId === 'byok:grok') {
    url = 'https://api.x.ai/v1/chat/completions';
  } else {
    url = 'https://api.openai.com/v1/chat/completions';
  }

  headers.Authorization = `Bearer ${opts.apiKey}`;
  const openaiMessages = enrichedHistory.map((t) => {
    if (t.role === 'user' && t.images.length > 0) {
      return {
        role: 'user',
        content: [
          ...(t.content ? [{ type: 'text', text: t.content }] : []),
          ...t.images.map((im) => ({
            type: 'image_url',
            image_url: { url: `data:${im.mimeType};base64,${im.base64}` },
          })),
        ],
      };
    }
    return { role: t.role, content: t.content };
  });
  const messages = [
    ...(opts.systemInstructions.trim() ? [{ role: 'system', content: opts.systemInstructions.trim() }] : []),
    ...openaiMessages,
  ];
  const resolvedEffort = resolveOpenAIReasoningEffort(opts.providerId, opts.modelId, opts.reasoningEffort);

  return {
    ok: true,
    url,
    headers,
    mode: 'openai',
    body: {
      model: opts.modelId,
      stream: true,
      messages,
      ...(resolvedEffort ? { reasoning_effort: resolvedEffort } : {}),
    },
  };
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
  reasoningEffort?: 'default' | 'low' | 'medium' | 'high' | 'max';
  attachedFilePaths?: readonly string[];
  apiKey: string | null;
  ollamaBaseURL: string;
  customOpenAIBaseURL: string;
  onEvent: (event: AIStreamEvent) => void;
}): ActiveAITaskHandle {
  const controller = new AbortController();

  void (async () => {
    try {
      const historyWithAttachments = await Promise.all(
        opts.history.map(async (turn, idx) => {
          const paths =
            turn.attachedFilePaths && turn.attachedFilePaths.length > 0
              ? turn.attachedFilePaths
              : idx === opts.history.length - 1 && turn.role === 'user'
                ? opts.attachedFilePaths
                : undefined;
          if (!paths || paths.length === 0) return turn;
          const loaded = await loadDirectAttachments(paths);
          return { ...turn, images: loaded.images, textFiles: loaded.textFiles };
        })
      );
      const req = buildDirectLLMRequestConfig({
        providerId: opts.providerId,
        modelId: opts.modelId,
        systemInstructions: opts.systemInstructions,
        history: historyWithAttachments,
        reasoningEffort: opts.reasoningEffort,
        images: [],
        textFiles: [],
        apiKey: opts.apiKey,
        ollamaBaseURL: opts.ollamaBaseURL,
        customOpenAIBaseURL: opts.customOpenAIBaseURL,
      });
      if (!req.ok) {
        opts.onEvent({ type: 'turn_failed', errorMessage: req.errorMessage });
        return;
      }
      const { url, headers, body, mode } = req;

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
