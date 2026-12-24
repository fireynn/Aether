import type { SecretVault } from '../secrets';

function pickFirstKey(raw: string): string {
  return (
    raw
      .split(/[\n,;]+/)
      .map((s) => s.trim())
      .find(Boolean) || ''
  );
}

/**
 * Fast real speech-to-text for Skydive (works reliably inside Electron on Windows!).
 * Priority:
 *  1. Groq Whisper Large v3 Turbo (~250ms, free tier, excellent Russian)
 *  2. CloudCompute / Custom OpenAI-compatible Whisper endpoint
 *  3. Gemini Flash audio transcription
 */
export async function transcribeSkydiveAudio(
  audioBase64: string,
  mimeType: string,
  vault: SecretVault
): Promise<{ ok: boolean; text: string; provider?: string; error?: string }> {
  const buf = Buffer.from(audioBase64, 'base64');
  if (buf.length < 600) {
    return { ok: false, text: '', error: 'Слишком короткая запись' };
  }

  const ext = mimeType.includes('wav') ? 'wav' : mimeType.includes('mp4') ? 'm4a' : 'webm';

  // 1. Groq Whisper Large v3 Turbo (fastest & free!)
  const groqKey = pickFirstKey(vault.getRawKeys('groq'));
  if (groqKey) {
    try {
      const form = new FormData();
      form.append('file', new Blob([buf], { type: mimeType || 'audio/webm' }), `voice.${ext}`);
      form.append('model', 'whisper-large-v3-turbo');
      form.append('language', 'ru');
      form.append('response_format', 'json');

      const res = await fetch('https://api.groq.com/openai/v1/audio/transcriptions', {
        method: 'POST',
        headers: { Authorization: `Bearer ${groqKey}` },
        body: form,
      });
      if (res.ok) {
        const json = (await res.json()) as { text?: string };
        const txt = (json.text || '').trim();
        if (txt) return { ok: true, text: txt, provider: 'Groq Whisper' };
      }
    } catch {
      // fall through
    }
  }

  // 2. CloudCompute / Custom OpenAI Whisper
  const ccKey = pickFirstKey(vault.getRawKeys('cloudcompute'));
  if (ccKey) {
    try {
      const form = new FormData();
      form.append('file', new Blob([buf], { type: mimeType || 'audio/webm' }), `voice.${ext}`);
      form.append('model', 'openai/whisper-1');
      form.append('language', 'ru');
      const res = await fetch('https://app.cloudcompute.ru/api/v1/audio/transcriptions', {
        method: 'POST',
        headers: { Authorization: `Bearer ${ccKey}` },
        body: form,
      });
      if (res.ok) {
        const json = (await res.json()) as { text?: string };
        const txt = (json.text || '').trim();
        if (txt) return { ok: true, text: txt, provider: 'CloudCompute Whisper' };
      }
    } catch {
      // fall through
    }
  }

  // 3. Gemini Flash native audio transcription
  const geminiKey = pickFirstKey(vault.getRawKeys('gemini'));
  if (geminiKey) {
    try {
      const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-lite:generateContent?key=${encodeURIComponent(geminiKey)}`;
      const res = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              parts: [
                { text: 'Расшифруй речь на этом аудио дословно на русском языке. Верни только текст без кавычек и пояснений.' },
                { inline_data: { mime_type: mimeType || 'audio/webm', data: audioBase64 } },
              ],
            },
          ],
        }),
      });
      if (res.ok) {
        const json = (await res.json()) as {
          candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
        };
        const txt = json.candidates?.[0]?.content?.parts?.map((p) => p.text || '').join(' ').trim() || '';
        if (txt) return { ok: true, text: txt, provider: 'Gemini Audio' };
      }
    } catch {
      // fall through
    }
  }

  return {
    ok: false,
    text: '',
    error: 'Для голоса добавьте бесплатный Groq API ключ (или Gemini / CloudCompute) в Настройках.',
  };
}
