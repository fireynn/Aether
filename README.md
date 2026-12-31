<div align="center">
  <img src="docs/assets/banner-matrix.svg" alt="Aether — Native iOS AI Agent & Workspace" width="100%" />

  <br />
  <br />

  <img src="docs/assets/icon.png" alt="Aether Logo" width="76" height="76" style="border-radius: 50%;" />

  <h1>Aether</h1>
  <p>
    <strong>Лаконичный нативный AI-агент и мульти-модельный чат для iOS в стиле Matrix OLED.</strong><br />
    Объединяет все популярные AI API, 29 встроенных инструментов (PDF, графики, код, поиск, виджеты),<br />
    голосовой режим <strong>Aether Live</strong>, локальный Python 3 и экспериментальный <strong>SSH-агент</strong>.
  </p>

  <p>
    <img src="https://img.shields.io/badge/Version-7.4.0-080f0a?style=flat-square&labelColor=030604&color=22c55e" alt="Version 7.4.0" />
    <img src="https://img.shields.io/badge/Platform-iOS%2017%2B-080f0a?style=flat-square&labelColor=030604&color=166534" alt="iOS 17+" />
    <img src="https://img.shields.io/badge/UI-SwiftUI%20Matrix%20OLED-080f0a?style=flat-square&labelColor=030604&color=166534" alt="Matrix OLED" />
    <img src="https://img.shields.io/badge/Agent-29%20Tools-080f0a?style=flat-square&labelColor=030604&color=166534" alt="29 Tools" />
    <img src="https://img.shields.io/badge/SSH-Citadel%20NIO-080f0a?style=flat-square&labelColor=030604&color=166534" alt="SSH" />
  </p>

  <p>
    <a href="https://github.com/fireynn/Aether/actions/workflows/build-ios.yml">
      <img src="https://img.shields.io/badge/Скачать%20свежий%20IPA-GitHub%20Actions-22c55e?style=for-the-badge&logo=apple&logoColor=030604" alt="Download IPA" />
    </a>
  </p>
</div>

---

## Возможности

<div align="center">
  <img src="docs/assets/features-grid.svg" alt="Aether v7.4 Features" width="100%" />
</div>

### 3 режима работы
| Режим | Описание |
|---|---|
| **Универсальный** | Сам выбирает самый быстрый и точный путь: отвечает текстом, мгновенно рисует график (`plot_chart`), ищет в сети, собирает PDF, запускает Python или SSH. |
| **Чат** | Чистый быстрый диалог без инструментов — минимум токенов и мгновенный старт ответа. |
| **Код** | Инженерный режим с приоритетом на разработку, отладку, локальный Python и работу с удалённым сервером по SSH. |

### Интерфейс и UX
- **Matrix OLED дизайн:** глубокий чёрный фон, тонкие изумрудные акценты, анимированный купол из бегущих зелёных `0` и `1` на новом чате и фирменный логотип Aether в вращающемся орбитальном кольце.
- **2-уровневый аккордеон шагов (как на ПК):** размышления и все вызовы инструментов компактно свёрнуты в одну строку `Шаги (N) ⌄` — по тапу раскрывается список шагов, а по второму тапу — полные детали и вывод.
- **Умный каталог моделей:** 3-уровневая группировка `Бренд → Серия → Модель`, ползунок усилий рассуждений (`Low / Med / High / Extra`), автопинг моделей и скрытие недоступных, избранное и быстрый поиск.
- **Контроль расходов в `₽`:** подсчёт стоимости в реальном времени по точным токенам `usage`, статистика по моделям, режим подписки `0 ₽` для `sub2api`, проверка балансов (`CloudCompute`, `sub2api`, `OpenRouter`) и жёсткая экономия токенов.
- **Aether Live:** полноэкранный голосовой hands-free режим с авто-отправкой по паузе, озвучкой и полным доступом ко всем инструментам агента.
- **Организация чатов:** папки/теги (`Учёба`, `Код`, `Картинки`, `Личное`), закрепление, поиск, сжатие длинных диалогов, постоянная память между чатами, рендеринг формул LaTeX (`\boxed{}`), PDF-ридер, камера и экспорт в Markdown.

---

## Инструменты ИИ-агента (29)

> Работают на **любой** текстовой модели (включая DeepSeek, GPT, Claude, Gemini, Qwen, Llama) с поддержкой подтверждения действий (**Умный** / **Спрашивать** / **Турбо**).

| Категория | Инструменты |
|---|---|
| **Документы и Виджеты** | `create_pdf` (реальный A4 PDF с просмотром и «Поделиться»), `create_file` (`.csv`, `.txt`, `.html`, `.json`, `.py`), `render_artifact` (интерактивные HTML/JS приложения, игры и слайды прямо в чате), `generate_image` (авто-генерация картинок из любого текстового чата). |
| **Математика и Графики** | `plot_chart` (мгновенный Retina PNG график функций `sin(x)`, кривых и диаграмм за `~35 мс` без Python), `calc` (научный калькулятор), `get_time` (точное время и часовой пояс устройства). |
| **Сеть, Данные и Медиа** | `web_search` (живой поиск в сети), `fetch_url` (чтение страниц и документации), `http_request` (`GET`/`POST` к REST API), `get_weather` (погода и прогноз), `convert_currency` (160+ валют + BTC/ETH/TON/SOL/USDT), `youtube_transcript` (субтитры роликов для конспектов). |
| **Система iPhone** | `ocr_image` (офлайн Apple Vision RU+EN), `generate_qr` (офлайн PNG QR-код), `clipboard_read` / `clipboard_write` (буфер обмена), `save_memory` (постоянная память), `schedule_notification` (локальный таймер/напоминание), `open_url`, `run_shortcut` (запуск Apple Команд). |
| **Python на iPhone** | `run_python` (песочница **Pyodide 3.12 WASM**: `numpy`, `sympy`, `matplotlib`, поддержка top-level `await`, фоновый прогрев и настройка своего URL зеркала). |
| **SSH *(Экспериментально)*** | `ssh_exec`, `ssh_list_dir`, `ssh_grep`, `ssh_read_file`, `ssh_write_file`, `ssh_fetch_file`, `ssh_upload_attachment`, `run_python` (`target: "ssh"`). Подключение по паролю или OpenSSH ключам **Ed25519 / RSA** (хранятся в iOS Keychain), мультипрофили и живой тест подключения. |

---

## Поддерживаемые API-провайдеры

Все ключи хранятся локально в зашифрованном **iOS Keychain**, поддерживается ротация нескольких ключей и 4 нативных протокола (**OpenAI Chat Completions**, **OpenAI Responses**, **Anthropic Messages**, **Gemini Native**):

- **sub2api** — до **3 независимых серверов** (`sub2api`, `sub2api #2`, `sub2api #3`), выбор протокола, `X-Group`, режим подписки `0 ₽` и живые квоты
- **CloudCompute** (`https://app.cloudcompute.ru/api/v1`) — живой каталог, баланс и точные цены
- **OpenRouter** (бесплатные `:free` + полный каталог и кредиты)
- **Google Gemini API** · **Groq** · **Mistral AI** · **GitHub Models**
- **Cerebras** · **SambaNova** · **HuggingFace Router** · **NVIDIA NIM**
- **Custom OpenAI API** — до **2 независимых кастомных эндпоинтов** (`Custom API`, `Custom API #2`)

---

## Установка (iOS)

Сборка `Aether-iOS-IPA` автоматически создаётся на Apple Silicon (`macos-15`) во вкладке **[Actions → Build Aether iOS IPA](https://github.com/fireynn/Aether/actions/workflows/build-ios.yml)**.

1. Скачайте артефакт **`Aether-iOS-IPA`** из последней зелёной сборки и распакуйте `Aether.ipa`.
2. Установите на iPhone/iPad (iOS 17+) через **AltStore**, **SideStore**, **Sideloadly** или **LiveContainer** *(один target — не тратит лимит App ID)*.
3. Откройте **Настройки → Сеть → API-ключи** и добавьте свой провайдер (`sub2api`, `CloudCompute`, `OpenRouter` и т.д.).

### Быстрый запуск (Action Button / Apple Команды)
| URL-схема | Действие |
|---|---|
| `aether://live` | Мгновенный запуск голосового режима **Aether Live** |
| `aether://new` | Открыть новый чат |
| `aether://ask?q=Привет` | Создать чат и сразу отправить запрос |

---

## Структура iOS-проекта

```text
apps/ios/
├── project.yml                  # Конфигурация XcodeGen (iOS 17+, SwiftPM: Citadel / NIO / Crypto)
├── Resources/
│   └── Assets.xcassets/         # AppIcon и фирменный AetherLogo
└── Sources/
    ├── AetherApp.swift          # Главный Matrix OLED интерфейс, 4 вкладки Настроек, Live Voice
    ├── AgentActivityViews.swift # Крутящийся логотип, 2-уровневый аккордеон шагов, карточки PDF/виджетов
    ├── AgentToolEngine.swift    # Единый роутер 29 инструментов, парсер JSON + DeepSeek DSML
    ├── NativeAgentTools.swift   # Мгновенный рендер графиков plot_chart, calc, web_search, HTTP
    ├── SuperAgentTools.swift    # Генератор A4 PDF, файлы, HTML-виджеты, картинки, погода, QR, OCR
    ├── LocalPyodideEngine.swift # Локальный Python 3.12 (Pyodide WASM) с top-level await и кэшем
    ├── SSHClientEngine.swift    # Экспериментальный SSH-клиент на Citadel (Ed25519 / RSA / пароль)
    ├── SSHProfileStore.swift    # Профили SSH-серверов в Keychain и режимы подтверждения
    ├── ProviderRouter.swift     # 4 нативных API-протокола, авто-восстановление 404, очистка 502 HTML
    ├── ModelCatalogParser.swift # 3-уровневый парсер каталога и объединение уровней рассуждений
    ├── MobileChatStore.swift    # История чатов, память, 3 режима, живой учёт трат в ₽
    ├── MobileVoiceManager.swift # Распознавание речи и синтез TTS
    ├── NetworkHealthMonitor.swift # Проверка интернета, пинг API, автопинг моделей и балансы
    └── KeychainStore.swift      # Безопасное хранение ключей и слотов sub2api / Custom API
```
