# Как собрать тестовую копию QA-карты (Помощник 5)

Проверено: 2026-12-11, Warcraft III 1.26.0.6401, Wine 11.23, Linux x86_64.

1. Извлечь MPQ-часть: QЕ-карта имеет 512-байтный заголовок `HM3W` перед MPQ.
   `dd if=Torvin-QA-not-release.w3x bs=512 skip=1 of=body.mpq`
2. `war3map.j` извлечь (mpyq или StormLib), внести правки.
3. Проверить pjass с `common.j`/`Blizzard.j` 1.26 (взять из jass-history
   `war3extract/TFT-v1.26a-ru/Scripts`).
4. Собрать MPQ StormLib-ом через `mpq_replace.c` (перебирает war3map-файлы).
5. Приклеить обратно 512-байтный заголовок из оригинала.

Важно: в 1.26 `EVENT_PLAYER_UNIT_DAMAGED` отсутствует — урон ловится только
`TriggerRegisterUnitEvent(t, victim, EVENT_UNIT_DAMAGED)` на конкретном юните.
