<div align="center">
  <img src="docs/assets/banner.png" alt="Aether — Universal AI Workspace" width="100%" />

  <br />
  <br />

  <img src="docs/assets/icon.png" alt="Aether Icon" width="76" height="76" />

  <h1>Aether</h1>
  <p>
    <strong>Монохромное кроссплатформенное AI-пространство для Windows и iOS.</strong><br />
    Объединяет подписки (Google Gemini, ChatGPT, Claude, DeepSeek, Perplexity), 11+ AI API,<br />
    автономного агента с файлами/CMD/PDF и локальный Wi-Fi шлюз на iPhone.
  </p>

  <p>
    <img src="https://img.shields.io/badge/Version-2.8.0-111114?style=flat-square&labelColor=09090b&color=fafafa" alt="Version 2.8.0" />
    <img src="https://img.shields.io/badge/Windows-Setup%20%2B%20Portable-111114?style=flat-square&labelColor=09090b&color=27272a" alt="Windows" />
    <img src="https://img.shields.io/badge/iOS-SwiftUI%20IPA-111114?style=flat-square&labelColor=09090b&color=27272a" alt="iOS" />
    <img src="https://img.shields.io/badge/Theme-Pure%20Monochrome-111114?style=flat-square&labelColor=09090b&color=27272a" alt="Monochrome" />
    <img src="https://img.shields.io/badge/Stack-Electron%20%7C%20React%20%7C%20SwiftUI-111114?style=flat-square&labelColor=09090b&color=27272a" alt="Stack" />
  </p>
</div>

---

## Возможности

<div align="center">
  <img src="docs/assets/features-grid.svg" alt="Aether Features" width="100%" />
</div>

### Основные фичи

| Платформа | Что внутри |
|---|---|
| **Windows Desktop** (`Setup.exe` + `Portable.exe`) | Чат и агент, единый выбор моделей (аккаунты + API), **Проводник** с редактором кода, **встроенный мини-браузер**, **реальный `cmd.exe`**, нативная генерация **PDF / файлов**, плагины и скиллы, MCP-серверы, Арена моделей, счётчик расходов (`₽`/`$`) со сбросом, авто-обход блокировок `www.gstatic.com` при входе в Google. |
| **iOS (iPhone / iPad)** (`Aether.ipa`) | 2 чистые вкладки (**Чаты** и **Настройки**), аккаунты по подписке (**Google, ChatGPT, Claude, DeepSeek, Perplexity**) прямо из чата, все API в **iOS Keychain**, локальный **Wi-Fi шлюз `:8080`** + прокси `:8081` + LAN Sync, поддержка **LiveContainer / AltStore / SideStore**, камера, голос и OLED-режим. |
| **Локальный веб-интерфейс (`:8080`)** | Открывается с любого ПК в той же сети Wi-Fi или по точке доступа iPhone — предоставляет доступ к API-ключам и активным аккаунтам с iPhone в том же монохромном интерфейсе. |

---

## Архитектура

<div align="center">
  <img src="docs/assets/architecture.svg" alt="Aether Architecture" width="100%" />
</div>

```text
Aether/
├── docs/assets/           # Монохромный баннер, иконка и векторные схемы для GitHub
├── packages/
│   ├── ai-core/           # 11 API-провайдеров, live /models, SSE-стриминг, ротация ключей, tool-calling
│   └── ui/                # Монохромный React + TS интерфейс (KaTeX, Highlight.js, Mermaid, BrandSprites)
├── apps/
│   ├── desktop/           # Electron + TypeScript + SQLite (sql.js) + Windows NSIS Setup & Portable
│   │   └── build-assets/  # Монохромная иконка (.ico/.png) и баннеры установщика NSIS (.bmp)
│   └── ios/               # Нативный SwiftUI клиент (1 target, AppIcon.appiconset, AccountWebEngine)
└── .github/workflows/
    ├── build-desktop.yml  # Автосборка Aether-Setup.exe + Aether-Portable.exe
    └── build-ios.yml      # Автосборка Aether.ipa со встроенным веб-интерфейсом
```

---

## Поддерживаемые источники моделей

### Аккаунты по подписке (без API-ключей)
- **Google (Gemini)** · **ChatGPT** · **Claude** · **DeepSeek** · **Perplexity**

### API-провайдеры (с живой загрузкой всех моделей)
- **CloudCompute** (`https://app.cloudcompute.ru/api/v1`)
- **OpenRouter** (бесплатные `:free` + полный каталог моделей)
- **Google Gemini API** · **GitHub Models** · **Groq** · **Mistral AI**
- **Cerebras** · **SambaNova** · **HuggingFace Router** · **NVIDIA NIM** · **Custom OpenAI API**

---

## Установка и сборка

Сборки автоматически публикуются во вкладке **Actions** при каждом пуше в `main`:

1. **Windows — Установщик и Portable (`Aether-Windows`)**
   - `Aether-2.8.0-Setup.exe` — полноценный установщик с выбором папки, ярлыками на рабочем столе и в меню «Пуск», русским/английским интерфейсом и монохромным оформлением.
   - `Aether-2.8.0-Portable.exe` — портативная версия без установки.
2. **iOS (`Aether-iOS-IPA`)**
   - `Aether.ipa` — устанавливается через **AltStore**, **SideStore**, **Sideloadly** или **LiveContainer** (1 target — не тратит лимит App ID бесплатного Apple ID).

### Горячие клавиши (Windows)
| Комбинация | Действие |
|---|---|
| `Ctrl + N` | Новый чат |
| `Ctrl + K` | Быстрый поиск чатов и команд |
| `Ctrl + M` | Каталог всех доступных моделей |
| `Ctrl + B` | Скрыть / показать боковую панель чатов |
| `Ctrl + J` | Открыть / закрыть правую панель (Проводник / Браузер / CMD) |
