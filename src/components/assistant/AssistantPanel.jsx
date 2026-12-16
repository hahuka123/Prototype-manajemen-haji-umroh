import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Bot,
  Loader2,
  Send,
  ShieldCheck,
  Sparkles,
  X
} from 'lucide-react';
import {
  ASSISTANT_DISCLAIMER,
  ASSISTANT_MAX_MESSAGE_LENGTH,
  ASSISTANT_SUPPORTED_ROLES,
  assistantService
} from '../../services/assistantService.js';
import './assistant.css';

const ROLE_CONTENT = {
  jamaah: {
    label: 'Jamaah',
    greeting:
      'Assalamu’alaikum. Saya SAFAR AI. Saya bisa membantu menjelaskan status pesanan, tagihan, dokumen, paket, dan jadwal perjalanan Anda.',
    suggestions: [
      'Bagaimana status pesanan saya?',
      'Dokumen apa yang masih perlu saya lengkapi?',
      'Kapan jadwal keberangkatan paket saya?'
    ]
  },
  travel: {
    label: 'Travel',
    greeting:
      'Saya SAFAR AI. Saya bisa merangkum operasional Travel Anda: izin PPIU/PIHK, paket, dokumen, dan pembayaran yang menunggu verifikasi.',
    suggestions: [
      'Ringkas kondisi operasional Travel saya.',
      'Apakah izin PPIU dan PIHK saya masih berlaku?',
      'Pembayaran mana yang menunggu verifikasi?'
    ]
  },
  platform_admin: {
    label: 'Platform Admin',
    greeting:
      'Saya SAFAR AI. Saya bisa merangkum agregat Travel, pengguna, paket, order, dan antrean izin pada platform.',
    suggestions: [
      'Ringkas kondisi platform SAFAR.',
      'Berapa izin yang masih menunggu verifikasi?',
      'Bagaimana distribusi akun per role?'
    ]
  }
};

let messageSequence = 0;
function nextMessageId(prefix) {
  messageSequence += 1;
  return `${prefix}-${Date.now()}-${messageSequence}`;
}

export default function AssistantPanel({ role, userId, enabled = true }) {
  const supported = ASSISTANT_SUPPORTED_ROLES.includes(role);
  const content = supported ? ROLE_CONTENT[role] : null;
  const [open, setOpen] = useState(false);
  const [messages, setMessages] = useState([]);
  const [draft, setDraft] = useState('');
  const [busy, setBusy] = useState(false);
  const messagesEndRef = useRef(null);
  const inputRef = useRef(null);
  const loadedKeyRef = useRef(null);

  const storageKey = `safar-ai-chat:${userId || 'anon'}:${role || 'none'}`;

  function greetingMessage() {
    if (!content) return null;
    return {
      id: nextMessageId('assistant'),
      sender: 'assistant',
      text: content.greeting
    };
  }

  function readStoredMessages() {
    if (!content) return null;
    if (typeof window === 'undefined' || !window.sessionStorage) return null;
    try {
      const raw = window.sessionStorage.getItem(storageKey);
      if (!raw) return null;
      const parsed = JSON.parse(raw);
      if (!Array.isArray(parsed) || parsed.length === 0) return null;
      const valid = parsed.filter(
        (item) =>
          item &&
          typeof item.id === 'string' &&
          (item.sender === 'user' || item.sender === 'assistant') &&
          typeof item.text === 'string'
      );
      return valid.length ? valid : null;
    } catch {
      return null;
    }
  }

  useEffect(() => {
    if (!content) return;
    loadedKeyRef.current = storageKey;
    const stored = readStoredMessages();
    setMessages(stored || [greetingMessage()]);
    setDraft('');
    setBusy(false);
  }, [role, userId]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!content || !messages.length) return;
    if (loadedKeyRef.current !== storageKey) return;
    if (typeof window === 'undefined' || !window.sessionStorage) return;
    try {
      // Simpan maksimal 60 pesan terakhir; percakapan tetap hanya di tab ini.
      window.sessionStorage.setItem(storageKey, JSON.stringify(messages.slice(-60)));
    } catch {
      // sessionStorage bisa penuh/diblokir; chat tetap berjalan di memori.
    }
  }, [messages, storageKey]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!open) return undefined;
    const handleKeyDown = (event) => {
      if (event.key === 'Escape') setOpen(false);
    };
    window.addEventListener('keydown', handleKeyDown);
    const timer = window.setTimeout(() => inputRef.current?.focus(), 60);
    return () => {
      window.removeEventListener('keydown', handleKeyDown);
      window.clearTimeout(timer);
    };
  }, [open]);

  useEffect(() => {
    if (open) {
      messagesEndRef.current?.scrollIntoView({ behavior: 'smooth', block: 'end' });
    }
  }, [messages, busy, open]);

  const remaining = useMemo(
    () => Math.max(0, ASSISTANT_MAX_MESSAGE_LENGTH - draft.length),
    [draft]
  );

  if (!enabled || !content) return null;

  async function sendMessage(rawMessage) {
    const message = typeof rawMessage === 'string' ? rawMessage.trim() : '';
    if (!message || busy) return;

    setDraft('');
    setBusy(true);
    setMessages((current) => [
      ...current,
      { id: nextMessageId('user'), sender: 'user', text: message }
    ]);

    try {
      const result = await assistantService.ask(message);
      setMessages((current) => [
        ...current,
        {
          id: nextMessageId('assistant'),
          sender: 'assistant',
          text: result.reply,
          mode: result.mode
        }
      ]);
    } catch (error) {
      setMessages((current) => [
        ...current,
        {
          id: nextMessageId('assistant'),
          sender: 'assistant',
          text: error?.message || 'SAFAR AI belum dapat menjawab pertanyaan Anda.',
          isError: true,
          retryText: message
        }
      ]);
    } finally {
      setBusy(false);
    }
  }

  function handleSubmit(event) {
    event.preventDefault();
    sendMessage(draft);
  }

  function handleKeyDown(event) {
    if (event.key === 'Enter' && !event.shiftKey) {
      event.preventDefault();
      sendMessage(draft);
    }
  }

  return (
    <>
      <button
        type="button"
        className={`assistant-fab ${open ? 'is-open' : ''}`}
        onClick={() => setOpen((value) => !value)}
        aria-label={open ? 'Tutup SAFAR AI' : 'Buka SAFAR AI'}
        aria-expanded={open}
        aria-controls="safar-ai-panel"
      >
        {open ? <X size={20} /> : <Sparkles size={20} />}
        <span>{open ? 'Tutup' : 'SAFAR AI'}</span>
      </button>

      {open && (
        <button
          type="button"
          className="assistant-backdrop"
          aria-label="Tutup SAFAR AI"
          onClick={() => setOpen(false)}
        />
      )}

      {open && (
        <section
          id="safar-ai-panel"
          className="assistant-panel"
          aria-label="Asisten SAFAR AI"
        >
          <header className="assistant-header">
            <div className="assistant-avatar" aria-hidden="true">
              <Bot size={20} />
            </div>
            <div className="assistant-heading">
              <h2>SAFAR AI</h2>
              <p>Asisten {content.label} · read-only</p>
            </div>
            <button
              type="button"
              className="assistant-close"
              onClick={() => setOpen(false)}
              aria-label="Tutup SAFAR AI"
            >
              <X size={18} />
            </button>
          </header>

          <div className="assistant-notice">
            <ShieldCheck size={15} />
            <span>
              Hanya membaca ringkasan akun Anda. Tidak dapat mengubah data,
              memverifikasi pembayaran, atau menyetujui izin.
            </span>
          </div>

          <div className="assistant-messages" aria-live="polite">
            {messages.map((message) => (
              <div
                key={message.id}
                className={`assistant-bubble assistant-bubble-${message.sender}${
                  message.isError ? ' is-error' : ''
                }`}
              >
                <p>{message.text}</p>
                {message.mode && (
                  <span className="assistant-mode">
                    {message.mode === 'provider' ? 'Model AI' : 'Panduan lokal'}
                  </span>
                )}
                {message.isError && message.retryText && (
                  <button
                    type="button"
                    className="assistant-retry"
                    onClick={() => sendMessage(message.retryText)}
                    disabled={busy}
                  >
                    Coba lagi
                  </button>
                )}
              </div>
            ))}
            {busy && (
              <div className="assistant-bubble assistant-bubble-assistant assistant-typing">
                <Loader2 size={16} className="assistant-spin" />
                <span>Menyiapkan jawaban…</span>
              </div>
            )}
            <div ref={messagesEndRef} />
          </div>

          {messages.length <= 1 && (
            <div className="assistant-suggestions">
              {content.suggestions.map((suggestion) => (
                <button
                  key={suggestion}
                  type="button"
                  onClick={() => sendMessage(suggestion)}
                  disabled={busy}
                >
                  {suggestion}
                </button>
              ))}
            </div>
          )}

          <form className="assistant-composer" onSubmit={handleSubmit}>
            <label className="assistant-input-label" htmlFor="safar-ai-input">
              Pertanyaan untuk SAFAR AI
            </label>
            <textarea
              id="safar-ai-input"
              ref={inputRef}
              value={draft}
              onChange={(event) => setDraft(event.target.value)}
              onKeyDown={handleKeyDown}
              maxLength={ASSISTANT_MAX_MESSAGE_LENGTH}
              rows={2}
              placeholder="Tulis pertanyaan tentang akun atau penggunaan SAFAR…"
              disabled={busy}
            />
            <div className="assistant-composer-row">
              <span className="assistant-counter">
                {remaining} karakter tersisa
              </span>
              <button
                type="submit"
                className="assistant-send"
                disabled={busy || !draft.trim()}
              >
                {busy ? <Loader2 size={16} className="assistant-spin" /> : <Send size={16} />}
                Kirim
              </button>
            </div>
          </form>

          <p className="assistant-disclaimer">{ASSISTANT_DISCLAIMER}</p>
        </section>
      )}
    </>
  );
}
