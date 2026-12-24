# Aether — Universal Cross-Platform AI Hub

**Aether** — кроссплатформенное рабочее пространство в стиле **Antigravity** (Windows `.exe` + iOS `.ipa` + встроенный веб-интерфейс `:8080`), объединяющее **11+ AI API-провайдеров**, **режим подписок (Gemini Pro / ChatGPT / Claude)**, **Agent Mode + MCP** и **фоновый VPN-шлюз на iPhone**.

## Архитектура монорепозитория

```text
Aether/
├── packages/
│   ├── ai-core/           # 11+ провайдеров, SSE-стриминг, ротация ключей, ⚡ Авто, tool-calling
│   └── ui/                # Единый Antigravity UI (React + TS + KaTeX + Highlight.js + Mermaid)
│                          # Собирается и для Windows Desktop, и в single-file webui.html для iOS :8080
├── apps/
│   ├── ios/               # Нативный SwiftUI (1 target — под бесплатный Apple ID / AltStore / Sideloadly)
│   │                      # - Фоновая работа: Audio Keep-Alive + OLED «карманный режим»
│   │                      # - iOS Keychain + опциональный PIN-код
│   │                      # - HTTP/SSE шлюз :8080 (отдаёт packages/ui!) + CONNECT прокси :8081 + Bonjour
│   │                      # - LAN Sync (/sync) + нативный чат + вкладка веб-подписок
│   └── desktop/           # Electron + TypeScript (Windows .exe; готов к macOS/Linux)
│                          # - SQLite (sql.js WASM) + Windows DPAPI safeStorage
│                          # - Мультиаккаунтные веб-подписки + Context Handoff + экспериментальный DOM-мост
│                          # - Тумблер «Через телефон» в 1 клик (Bonjour + авто-прокси :8081 + LAN Sync)
│                          # - Antigravity Agent Mode (workspace файлы, diff, терминал, подтверждения) + MCP (stdio/HTTP)
└── .github/workflows/
    ├── build-ios.yml      # Автосборка Aether.ipa (с встроенным Antigravity Web UI)
    └── build-desktop.yml  # Автосборка Windows .exe (installer + portable)
```

## Поддерживаемые AI API-провайдеры

OpenRouter (`:free` + `openrouter/free`), Groq, Mistral AI, CloudCompute (`https://app.cloudcompute.ru/api/v1`), GitHub Models, Google Gemini, Cerebras, SambaNova, HuggingFace Router, NVIDIA NIM и любой Custom OpenAI-совместимый API.

Ключи можно задавать:
- прямо в приложении на Windows или iPhone (шифруются в Windows `safeStorage` и **iOS Keychain**),
- прямо с веб-страницы `http://172.20.10.1:8080`,
- синхронизировать между ПК и iPhone в 1 клик через **LAN Sync**,
- или опционально вшить на этапе сборки iOS через GitHub Secrets (`OPENROUTER_API_KEY`, `GROQ_API_KEY`, `MISTRAL_API_KEY`, `CLOUDCOMPUTE_API_KEY`, `GITHUB_MODELS_TOKEN`, `GEMINI_API_KEY`, `CEREBRAS_API_KEY`, `SAMBANOVA_API_KEY`, `HF_TOKEN`, `NVIDIA_API_KEY`).

## Сборка через GitHub Actions

1. Создайте репозиторий на GitHub (например `Aether`) и запушьте проект в ветку `main`.
2. Вкладка **Actions** автоматически соберёт два артефакта:
   - **Aether-iOS-IPA** (`Aether.ipa`) — устанавливается через AltStore / SideStore / Sideloadly (1 target, не тратит лимит App ID).
   - **Aether-Windows** (`.exe` установщик и портативная версия).
