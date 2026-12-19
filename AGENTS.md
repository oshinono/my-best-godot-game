# Sweetie Cat's Cafe — инструкции для ИИ-агентов

Универсальное руководство по проекту (актуально для любых ИИ-агентов и редакторов).

Merge-игра 2D про кофейню с котами. GDScript, портрет `720×1280` (ref `1080×1920`), рендерер `gl_compatibility` (в том числе `renderer/rendering_method.mobile="gl_compatibility"` — не менять: `mobile` ломается в iOS Simulator). iOS 15+, Android 7+.

Локально и в CI используется **Godot 4.7.2** (`project.godot` — `4.7`, `GL Compatibility`). Версии движка, шаблонов экспорта и нативных плагинов держать синхронизированными.

## Запуск и проверки

```bash
# На macOS, если godot нет в PATH: /Applications/Godot.app/Contents/MacOS/Godot
godot --headless --path . --import
bash tools/ci_selftest.sh /Applications/Godot.app/Contents/MacOS/Godot

# Отдельные проверки
godot --headless --path . res://scenes/game.tscn --quit-after 180 -- --selftest
godot --headless --path . --script res://tools/check_save_transactions.gd --quit-after 240 -- --dev-tools
godot --headless --path . --script res://tools/check_ui_layout.gd --quit-after 540
godot --headless --path . --script res://tools/check_choice_popup.gd --quit-after 180
godot --headless --path . --script res://tools/check_board_center.gd --quit-after 180
godot --headless --path . --script res://tools/check_sprite_layout.gd --quit-after 180
godot --headless --path . --script res://tools/check_touch_scroll.gd
godot --headless --path . --script res://tools/check_dev_gates.gd --quit-after 180
godot --headless --path . --script res://tools/check_dev_gates.gd --quit-after 180 -- --dev-tools
python3 tools/check_locale.py

# Сборка Android AAB
godot --headless --path . --export-release "Android AAB" build/android/SweetieCatsCafe.aab
```

Main scene: `scenes/ui/loading_screen.tscn`, затем асинхронно загружается `scenes/game.tscn`. В headless-режиме всегда использовать `--quit-after <frames>` перед `-- --selftest` и проверять `[selftest] PASS`.

## Структура проекта

- `scripts/game.gd` — точка входа, UI-связки, экономика, FTUE-тур, мета.
- `scripts/board.gd`, `scripts/item.gd`, `resources/item_data.gd` — игровое поле 7×6 и предметы.
- `scripts/order_manager.gd` — очередь заказов, терпение гостей, перки бариста.
- `scripts/monetization.gd` — координация рекламы, IAP и наград.
- `scripts/ads/admob_backend.gd` — единственное место с прямыми ссылками на AdMob.
- `scripts/autoload/` — сервисы (`Config`, `JevCafe`, `SaveManager`, `Progress`, `Energy`, `Analytics`, `Ads`, `Iap`, `Haptics`, `Meta`, `Wallet`).
- `scripts/data/` — таблицы контента (`chains.gd`, `meta.gd`, `art.gd`, `iso.gd`).
- `scripts/ui/` — HUD, изо-кафе (`cafe_view.gd`), карточки, попапы, VFX (`fx_layer.gd`).
- `scenes/`, `assets/`, `tools/`, `resources/ui_theme.tres`, `locale/ui.csv` — сцены, арт, утилиты, тема, локализация.

## Обязательные правила

- Все числа баланса — в `Config.values` (`scripts/autoload/config.gd`), чтение через `Config.get_value("key")`. Не вводить игровые magic numbers.
- Сервисы с риском циклов подключать через `preload`, не полагаться на `class_name` повсеместно.
- Логика поля — через сигналы `Board`: `items_merged`, `item_tapped`, `contents_changed`. Не связывать логику через `get_parent()`.
- Новые autoload — только при необходимости; порядок в `project.godot` значим (`Haptics` после `Iap`, до `Meta`).
- Не добавлять зависимости/плагины без нужды. Игра работает без AdMob/IAP-плагинов (безопасные заглушки в `ads.gd`/`iap.gd`).
- **Не коммитить секреты и локальные URL** в `project.godot` (например, секцию `[jev]` с `api_key` или `localhost`). При пустом `jev/base_url` `JevCafe` работает полностью оффлайн на локальных фразах.
- **Экспорт и editor-only код**:
  - `addons/godot_ai/*` исключён из всех пресетов экспорта; `_mcp_game_helper` не должен попадать в `project.binary` (снимается `mcp_export_plugin.gd` и дополнительно зачищается в `.github/workflows/ios.yml`).
  - Не добавлять используемые каталоги (например, `assets/ui/hud/*`) в `exclude_filter` в `export_presets.cfg`.
- Сейвы — только через `SaveManager`: отложенная запись 1.5 с, атомарно, с `.bak`; не писать файлы вручную.
- Комментарии — по-русски, короткие, объясняют причину.
- Исходные строки UI — русские; переводы EN, ZH, HI, ES, AR — в `locale/ui.csv`. **Всегда** вызывать `tr()` на шаблоне *до* подстановки `%d`/`%s` (и переводить подставляемые названия/роли).
- Не добавлять звук без готовых ассетов и шин. При появлении звука SFX приглушать на время рекламы.

## Игровая модель

Кор-луп: генератор (−1⚡, L1) → drag/merge → заказ кота → монеты+XP → декор/уровень → генераторы/слоты/коты.

- Поле 7×6: `Config.board_width` / `Config.board_height`; не дублировать число клеток.
- Цепочки (`scripts/data/chains.gd`): кофе 10, выпечка 7, цветы 5 уровней.
- Генераторы — предметы поля `gen_<chain>` L1–3, заряды/отдых/бонус L2; открытие: кофе сразу, выпечка ур. 4, цветы ур. 8.
- Баланс: продажа `round(5 × 2.05^(lvl-1))`, ручная продажа ×0.6; заказ `2 × Σ sell_value`, ×1.5 в пределах окна быстрого бонуса; XP 50% монет, 10% гем.
- Энергия: max 100, +1/60 с, rewarded +15, 5/день. Уровень: `round(50 × n^1.5)`, max 20.
- Meta: 25 предметов декора, 13 котов (12 + коллекционный Шафран; +5% монет за заказ за каждого, кроме Шафрана), стрик 7 дней (7-й день — ключ от кейса).
- Дроп на генератор запрещён; max level не merge’ится. Нет места — блокировать тап генератора и показать причину. Сейв во время анимации — только финальное состояние.

## Арт, стиль и UI

- Визуальный референс всего проекта: `assets/backgrounds/main_cafe_scene.png` (тёплая уютная 2D-иллюстрация с мягким тёмно-коричневым контуром `#4E2F1A`, кремовые поверхности `#F7EEDB`/`#FFF8EC`, тёплое дерево `#7B4826`/`#9E6337`/`#C28552`, лиственный зелёный `#6F9E46`, тёплый мёд `#E8A838`, терракота `#D97852`). Избегать чисто-чёрного контура и кислотного лайма.
- Сборка темы: `godot --headless --path . -s res://tools/build_ui_theme.gd -- theme` → `resources/ui_theme.tres`. Ассеты UI-темы: `assets/ui/theme/`, HUD-иконки: `assets/ui/hud/`.
- Иконки приложения: `icon.jpg` → `tools/gen_icons.gd`, запуск `tools/run_gen_icons.gd`; производные PNG подключены в пресетах iOS/Android.
- Один запрос генерации — один sprite sheet; проверять прозрачность по альфе и в игре. Нарезка (`tools/split_sheet.gd`) не очищает края/фон.
- `scripts/ui/cafe_view.gd`: мебель вписывается по тайлам через `_fit_sprite()`, масштаб `DECOR_FILL`/`DECOR_SCALE`; общая мебель ×0.5. Опора привязана к footprint (1×1: локальная Y=32). Выделение shader-обводкой; стены за мебелью.
- 25 id декора: одиночные `_S.png` в `assets/decor/`. Настенный декор (`painting`/`garland`) удалён; в `scripts/data/meta.gd` оставлен `WALL_REFUNDS` для миграции старых сейвов. VFX: `assets/vfx/merge_glint.svg` в `scripts/ui/fx_layer.gd`.
- 13 котов в `assets/cats/` (включая `saffron.png`). Альбом котов: `scenes/ui/cat_card.tscn`, `scripts/ui/cat_card.gd`.
- Указатели `assets/ui/theme/hand_pointer_{1,2,3}.png` используются в `game.gd:_show_merge_pointer()`.
- Очередь: `game_hud.gd` показывает заказы, терпение и бариста. Состояние из `$Orders`, не статического `OrderManager`. `_orders.start()` запускается после восстановления игры.
- Скролл: `scripts/ui/touch_scroll.gd` сам подключается ко всем `ScrollContainer` сцены игры (установщик в `game.gd`): slop с захватом по оси, отмена нажатия кнопки, инерция iOS, резинка. Встроенный drag контейнера выключен; новые списки делать обычным `ScrollContainer`, без своих обработчиков свайпа.
- Фоны в `assets/backgrounds/`. Статичный boot splash не может показывать live progress.

## Сервисы, iOS и CI

- Analytics: `Analytics.log_event(event_id, params)`. Новое событие обязательно добавить в `Analytics.EVENTS`. Снапшот игровых событий добавляется в `game.gd:_log_game_event()`. `phc_...` публичный; `phx_...` запрещён в клиенте.
- Haptics: нативный iOS-плагин `ios/plugins/haptics/`; все UIKit-вызовы (`UISelectionFeedbackGenerator`, `UIImpactFeedbackGenerator`) обязаны выполняться на `main queue` и не должны вызываться в конструкторе `GodotHaptics()` (до старта UIKit). При изменении `.mm`/`.cpp` пересобрать `.xcframework` через `.github/workflows/ios-plugin.yml` (`workflow_dispatch`, `commit_back=true`).
- CI: `.github/workflows/ios.yml` (unsigned IPA для Sideloadly), `.github/workflows/ios-plugin.yml`. Держать `GODOT_VERSION` / `ENGINE_TAG` синхронизированными.

## Git и устойчивость

`.gitignore`: `addons/*` кроме `addons/godot_ai/`, `build/`, `*.translation`. Отсутствующий ассет/плейсхолдер не должен приводить к падению (`scripts/placeholders.gd`).
