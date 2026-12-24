import React from 'react';

/**
 * Pure Monochrome Black & White SVG Brand Sprites for Aether
 * Zero blue/color tints — strict obsidian, silver & pure white geometry.
 */

export const AetherMarkSprite: React.FC<{ size?: number }> = ({ size = 18 }) => (
  <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-hidden="true">
    <rect x="2" y="2" width="60" height="60" rx="15" fill="#09090b" stroke="rgba(255,255,255,0.22)" strokeWidth="2" />
    <ellipse
      cx="32"
      cy="34"
      rx="23"
      ry="9"
      transform="rotate(-24 32 34)"
      stroke="rgba(255,255,255,0.52)"
      strokeWidth="1.8"
    />
    <path
      d="M32 13L18 49H24.2L32 27.5L39.8 49H46L32 13Z"
      fill="#fafafa"
    />
    <path
      d="M32 27L33.7 32.3L39 34L33.7 35.7L32 41L30.3 35.7L25 34L30.3 32.3L32 27Z"
      fill="#ffffff"
    />
  </svg>
);

export const AetherHeroOrbSprite: React.FC<{ size?: number }> = ({ size = 76 }) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 120 120"
    fill="none"
    className="aether-hero-orb"
    aria-hidden="true"
  >
    <defs>
      <radialGradient id="aetherMonoGlow" cx="50%" cy="50%" r="50%">
        <stop offset="0%" stopColor="#ffffff" stopOpacity="0.22" />
        <stop offset="55%" stopColor="#ffffff" stopOpacity="0.06" />
        <stop offset="100%" stopColor="#ffffff" stopOpacity="0" />
      </radialGradient>
    </defs>
    <circle cx="60" cy="60" r="54" fill="url(#aetherMonoGlow)" />
    <circle
      cx="60"
      cy="60"
      r="42"
      stroke="rgba(255,255,255,0.14)"
      strokeWidth="1"
      strokeDasharray="3 5"
      className="orb-ring-slow"
    />
    <ellipse
      cx="60"
      cy="62"
      rx="44"
      ry="15"
      transform="rotate(-24 60 62)"
      stroke="rgba(255,255,255,0.45)"
      strokeWidth="1.4"
    />
    <ellipse
      cx="60"
      cy="60"
      rx="38"
      ry="13"
      transform="rotate(28 60 60)"
      stroke="rgba(255,255,255,0.18)"
      strokeWidth="1"
    />
    <path
      d="M60 24L38 82H46.5L60 45L73.5 82H82L60 24Z"
      fill="#fafafa"
    />
    <path
      d="M60 47L62.8 55.2L71 58L62.8 60.8L60 69L57.2 60.8L49 58L57.2 55.2L60 47Z"
      fill="#ffffff"
    />
    <circle cx="96" cy="43" r="2.2" fill="#ffffff" />
    <circle cx="24" cy="77" r="1.8" fill="rgba(255,255,255,0.65)" />
  </svg>
);

export const ProviderSprite: React.FC<{ id: string; size?: number }> = ({ id, size = 14 }) => {
  const key = id.toLowerCase();

  // Google / Gemini — crisp monochrome 4-point star
  if (key.includes('gemini') || key.includes('google')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <path
          d="M12 2C12.8 7.6 16.4 11.2 22 12C16.4 12.8 12.8 16.4 12 22C11.2 16.4 7.6 12.8 2 12C7.6 11.2 11.2 7.6 12 2Z"
          fill="currentColor"
        />
      </svg>
    );
  }

  // OpenAI / ChatGPT — monochrome geometric hex knot
  if (key.includes('chatgpt') || key.includes('openai')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <polygon
          points="12,2.5 20.2,7.2 20.2,16.8 12,21.5 3.8,16.8 3.8,7.2"
          stroke="currentColor"
          strokeWidth="1.9"
          strokeLinejoin="round"
        />
        <circle cx="12" cy="12" r="3.2" fill="currentColor" />
      </svg>
    );
  }

  // Claude / Anthropic — monochrome angled prism A
  if (key.includes('claude') || key.includes('anthropic')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <path d="M12 3L4.5 20H8L12 10.5L16 20H19.5L12 3Z" fill="currentColor" />
        <rect x="9.5" y="14.5" width="5" height="2" fill="currentColor" />
      </svg>
    );
  }

  // DeepSeek — monochrome wave / sonar rings
  if (key.includes('deepseek')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <circle cx="12" cy="12" r="8.5" stroke="currentColor" strokeWidth="1.8" />
        <circle cx="12" cy="12" r="4.2" stroke="currentColor" strokeWidth="1.6" />
        <circle cx="12" cy="12" r="1.4" fill="currentColor" />
      </svg>
    );
  }

  // CloudCompute — monochrome architectural cloud cube
  if (key.includes('cloudcompute')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <path
          d="M6.5 18H17.5C19.7 18 21.5 16.2 21.5 14C21.5 12 20 10.3 18 10C17.3 6.8 14.5 4.5 11.2 4.5C7.4 4.5 4.3 7.5 4.2 11.2C2.9 11.9 2 13.2 2 14.8C2 16.6 3.5 18 6.5 18Z"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinejoin="round"
        />
      </svg>
    );
  }

  // OpenRouter — monochrome split routing nodes
  if (key.includes('openrouter')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <circle cx="5" cy="12" r="2.2" fill="currentColor" />
        <circle cx="19" cy="6" r="2.2" fill="currentColor" />
        <circle cx="19" cy="18" r="2.2" fill="currentColor" />
        <path d="M7.2 12H11L16.8 6M11 12L16.8 18" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" />
      </svg>
    );
  }

  // Groq / Fast — monochrome sharp lightning bolt
  if (key.includes('groq') || key.includes('cerebras')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <path d="M13 2L4.5 13.5H11.5L10.5 22L19.5 10.5H12.5L13 2Z" fill="currentColor" />
      </svg>
    );
  }

  // Mistral — monochrome geometric M bars
  if (key.includes('mistral')) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
        <rect x="3" y="4" width="4" height="16" fill="currentColor" />
        <rect x="17" y="4" width="4" height="16" fill="currentColor" />
        <rect x="10" y="9" width="4" height="7" fill="currentColor" />
        <rect x="7" y="6" width="3" height="4" fill="currentColor" />
        <rect x="14" y="6" width="3" height="4" fill="currentColor" />
      </svg>
    );
  }

  // Default monochrome precision cube/node
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <rect x="4" y="4" width="16" height="16" rx="4" stroke="currentColor" strokeWidth="1.8" />
      <circle cx="12" cy="12" r="2.6" fill="currentColor" />
    </svg>
  );
};

export const QuickSprite: React.FC<{ kind: 'code' | 'pdf' | 'explorer' | 'terminal'; size?: number }> = ({
  kind,
  size = 16,
}) => {
  switch (kind) {
    case 'code':
      return (
        <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <path d="M8 7L3 12L8 17M16 7L21 12L16 17M14 4L10 20" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      );
    case 'pdf':
      return (
        <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <path d="M6 3H14L19 8V21H6V3Z" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" />
          <path d="M14 3V8H19M9 13H15M9 17H13" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
        </svg>
      );
    case 'explorer':
      return (
        <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <path d="M3 6H9.5L11.5 8.5H21V19H3V6Z" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round" />
        </svg>
      );
    case 'terminal':
      return (
        <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <rect x="3" y="4" width="18" height="16" rx="3" stroke="currentColor" strokeWidth="1.8" />
          <path d="M7.5 10L10.5 12.5L7.5 15M12.5 15H16.5" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      );
  }
};
