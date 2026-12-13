# Последняя линия

Психологический хоррор про срочника-телефониста на подземном командном пункте.
PSX-стиль (низкие полигоны, дрожащие текстуры, шум), игра на Godot 4.5.

## Как получить APK

Каждый пуш в `main` и в ветки `feature/**` запускает сборку на GitHub Actions (в ветках — пререлиз `expansion-N`).
Готовый APK лежит во вкладке **Releases** (файл `lastline.apk`) и в **Actions → последний запуск → Artifacts**.

## Структура

- `scripts/` — код игры (GDScript)
- `shaders/` — PSX-шейдеры
- `assets/textures`, `assets/audio` — текстуры и звуки (генерируются скриптами из `tools/`)
- `tools/` — генераторы текстур и звуков

## Документы

- `PROGRESS.md` — что сделано и что нет
- `docs/ASSET_SOURCES.md` — источники и лицензии ресурсов
- `docs/FLAGS.md` — флаги сюжета и последствия

## Тесты

- Бот-прохождение: `LASTLINE_BOT=<seed> godot --headless`
- Облёт со скриншотами: `LASTLINE_TOUR=<папка> xvfb-run godot --rendering-driver opengl3`
