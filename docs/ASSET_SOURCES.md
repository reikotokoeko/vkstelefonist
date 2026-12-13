# Источники ресурсов

Все ресурсы работают офлайн (лежат в репозитории), лицензии проверены по LICENSE-файлам источников.

## Внешние текстуры

| Ресурс | Источник | Автор | Лицензия | Где в игре |
|---|---|---|---|---|
| Набор текстур wrad-textures | https://github.com/wwwriks/wrad-textures | wwwriks | **CC0 1.0** (файл LICENSE в репозитории прочитан; копия — `assets/external/textures/wrad/LICENSE.txt`) | стены, полы, потолки, двери, приборы бункера |

Использованные файлы и их исходники (обработка — `tools/prep_external_textures.py`: уменьшение до 128 px, обесцвечивание, постеризация под PSX):

| Файл в игре | Файл источника |
|---|---|
| ext_wall_plaster / ext_wall_plaster2 | seamless/public_sector_wall2.png / wall1.png |
| ext_concrete / ext_concrete_form / ext_ceiling | seamless/concrete1.png / concrete3.png / concrete5.png |
| ext_floor_lino / ext_floor_terrazzo | seamless/public_sector_floor1.png / floor2.png |
| ext_metal_plate / ext_metal | seamless/metal1.png / metal2.png |
| ext_rust / ext_rust_orange | seamless/rust1.png / rust2.png |
| ext_planks / ext_vent | seamless/planks2.png / vent.png |
| ext_door | photo/door3.png (верхняя половина) |
| ext_tech_meter / ext_tech_scope / ext_switch | photo/tech17.png / tech18.png / switch.png |

Атрибуция для CC0 не требуется, автор указан из уважения.

## Шрифт

| Ресурс | Источник | Лицензия |
|---|---|---|
| Press Start 2P (кириллица, пиксельный) | https://github.com/google/fonts/tree/main/ofl/pressstart2p | **SIL OFL 1.1** (`assets/fonts/OFL.txt`) |

## Созданное внутри проекта (без внешних лицензий)

- Лица, форма и погоны персонажей — `tools/gen_characters.py` (процедурная генерация, реальных людей не копирует).
- Остальные текстуры — `tools/gen_textures.py`; звуки и голоса — синтез `tools/gen_sounds.py`.

## Не использовано

Фото-текстуры лиц и готовые 3D-модели людей не брались: подходящих CC0-наборов с кириллической военной тематикой найдено не было, поэтому персонажи собираются кодом (`scripts/char_model.gd`).
