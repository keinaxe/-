# Помощник 5 — матрица R «Авиаудар» (стенды 2 и 3), доказано in-game

Дата: 2026-12-11/12. Игра: WC3 TFT 1.26.0.6401, wine amd64-wow64, реальный запуск.
Все стенды — одноразовые QA-копии (war3map.j + QA-блок, mjass-gate pjass, mpq_add, 512-байт заголовок).

## Стенды
| стенд | SHA256 (начало) | отличие |
|---|---|---|
| stand1 | ee32cabd45a1cd19… | P5-команды, полный цикл R (ранее доказан) |
| stand2 | 7f2d4548d555a0b4… | + p5airtest (декомпозиция TV_AirValid) |
| stand3 | b91aba9a119e3ef0… | p5nowave → DisableTrigger (не пауза таймеров) |

## Результаты (все — скриншоты реальной игры, QA)

1. **Декомпозиция фильтра TV_AirValid (stand2, p5airtest)** — `evidence-stand2-09-airtest.png`:
   `P5AIRTEST: dummy hp 500.000 enemy=true alive=true valid=true dist 414.03`.
   Манекен tvDT (Player(10)) **враг, жив, валиден** — гипотеза «IsUnitEnemy=false» опровергнута.
   Первичный сбой попадания был смещением клика AoE, не фильтром.
   Бонус: `dist 414.03 > 400` при valid=true — GroupEnumUnitsInRange учитывает коллизию юнита, граница работает.
2. **Полный цикл R (stand3)** — `evidence-stand3-AG-impact-log.png` + `R-airstrike-full-cycle.gif`:
   `spell handler rank 1 agi 25` → `plane stage n=20` → `bomb stage n=40` → `impact raw 1050.000`
   → `target before: 500.000` → `target after: 0` — **манекен убит**.
   Формула ранга 1 совпала точно: 1000 + 130×0 + 2×25 agi = 1050 (физический ATTACK_NORMAL/DAMAGE_NORMAL).
3. **Оверлап двух кастов** — `evidence-stand3-AI-overlap-log.png`: второй каст отправлен, пока первый в полёте.
   Оба цикла отработали полностью, оба impact raw 1050.000, без краша и гонок таймеров.
4. **Союзное здание не получает урона** — `evidence-stand3-AQ-shop-cast-log.png` + `…AP-shop-selected-full.png`:
   каст R прямо в «Лавку редких товаров» (союзник) → `impact raw 1050.000`, строк `target before/after` НЕТ
   (в радиусе нет валидных целей), лавка цела и выделена зелёным после взрыва.
5. **p5nowave исправлен** (stand3): в stand1 паузились таймеры, но `StartTimerBJ` следующей волны
   перепаузил таймер и снял паузу → герой погиб в волнах. Теперь волна отключается через
   `DisableTrigger(WaveStart_01/SpawnPulse_02/BreakEnd_04)` + пауза таймеров — волны не приходят.

## Инструментальная цепочка (воспроизводима)
`python3 build_qa.py` (байтовый патч war3map.j + pjass-гейт на canonical common.j/Blizzard.j 1.26)
→ `./mpq_add qa_mpq_only.mpq qa_new.mpq listfile.txt war3map_new.j=war3map.j`
→ mpyq-верификация → +512-байт заголовок от Torvin-QA-not-release.w3x.
QA-блок: `evidence-stand3/tv_p5_block.j` (команды без дефиса: p5r/p5mana/p5cd/p5nowave/p5dummy/p5env/p5airtest/…).

## Остаток матрицы R (следующий шаг)
- ранг 10 (`-airmax` TRR1=10 → 1000+130×9+2×agi),
- магически иммунная цель (в QA-базе нет такого юнита — нужен спавн или объект),
- kill credit по волновым мобам (нужны включённые волны),
- смерть владельца во время полёта (флаг-команды 79011/79012 в коде airestrike не реализованы как команды),
- R-маркер: сейчас синий круг молний (CLPB); решение пользователя — красный прицел (свой .mdx+.blp).
