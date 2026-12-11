# W1–W3 против QA-карты Торвина: что проверено

Дата: 2026-12-11
База: `maps/qa/Torvin-QA-not-release.w3x`, SHA-256 `f6fb1b594f1642b8318b199f92b9f367470ea279d3f94ca38542ffd7610dc0ad`
(сверен локально — совпал). Карта распакована в `/home/user/work/qa-map/map/`.

## 1. Игра запускается (личная проверка)

- Wine 10.0 + Xvfb, `war3.exe -opengl -window -loadfile "Maps\Torvin-QA.w3x"`.
- Меню: версия **1.26.0.6401**, русский язык.
- QA-карта загрузилась: заставка → экран «ВЫБОР ГЕРОЯ» со слотом 7 «ТОРВИН ЖЕЛЕЗНАЯ ИСКРА»
  → выбор подтверждён → Торвин в игре (уровень 1, 1150 HP, 360 маны, панель из 6 кнопок).
- Скриншоты: `proof/qa-01-hero-select.png`, `proof/qa-02-torvin-ingame.png`.
- Расширенный лимит размера карты **не потребовался** — 18,6 МБ карта загрузилась штатно.

## 2. Объектные данные в QA-карте есть (раньше не было)

Найдено в `war3map.w3a` / `war3map.w3u` / `war3map.w3h`:

| Код | Где | База |
|---|---|---|
| `TW01`,`TW02`,`TW03` | w3a | `ANcl` (Channel) |
| `TRW1` | w3a + w3u | `ANcl` |
| `TVIS` | w3a | `Aslo` (Slow) |
| `TVIC` | w3a | `Acri` (Cripple) |
| `BTVI` | w3a + w3h | бафф |
| `tvAB` | w3u | |
| `HT07` | w3u (герой) | |

**Вывод по Q4:** база point-target — `ANcl` (Channel), а не `AHtb` (Storm Bolt), как в моём черновике
`w123/objects/abilities.csv`. Мой CSV надо привести к `ANcl`, иначе объектные данные не совпадут
с тем, что реально собрано в карте.

**Вывод по Q3:** используется бафф `BTVI`. `BTVS` в карте отсутствует.

## 3. Контракт `TL_Valid` — прочитан из карты, не выдуман

```jass
function TL_Valid takes unit c, unit u returns boolean
    return c != null and u != null and GetWidgetLife(u) > 0.405
       and IsUnitEnemy(u,GetOwningPlayer(c))
       and not IsUnitType(u,UNIT_TYPE_STRUCTURE)
       and not IsUnitType(u,UNIT_TYPE_MAGIC_IMMUNE)
endfunction
```

Совпадает с тем, что предполагал мой модуль: здания и магиммунные исключены, свои юниты — тоже.

## 4. Как в карте реализовано сейчас

- **Яд:** ключи `GetHandleId(жертвы)` + `78300+pid`, тик 0.10 с, поля `0..8`
  (владелец, жертва, uid, pid, счётчик, урон, текст-тег, эффект, флаг).
  Повторный `TV_PoisonApply` перезапускает таймер и обнуляет счётчик `4` и `8` — то есть
  **обновляет срок и величину без накопления**. Это ответ на Q1 по факту реализации.
- **Лёд:** `TV_IceSlow` создаёт скрытого `nDU1` с `Aloc`, даёт `TVIC` и кастует `"cripple"`;
  альтернатива `TV_IceSlowLegacyQA` — `TVIS` и ордер `"slow"`. В игре используется `TVIC`+`cripple`.
- **Огонь:** `TV_FireGrenadeTick`, радиус 275 (`dx*dx+dy*dy<=75625.00`), фильтр `TL_Valid`,
  диспетчер `TV_FireGrenadeFlightTick` уже есть.
- В карте есть **тестовые манекены `tvDT`** и QA-вывод в чат (`"QA ice impact raw …"`),
  а также QA-чат-команды: `-poisonspawn`, `-poison20`, `-poisonstatus`, `-poisonremove`,
  `-poisonkill`, `-icespawn`, `-icestatus`, `-ice20`, `-icecripple`.

## 5. Блокер интеграции: конфликт имён функций

Мой модуль `w123/torvin_w123.j` **нельзя вставить в QA-карту как есть**:

```
$ cat war3map.j torvin_w123.j > combo.j && pjass common.j Blizzard.j combo.j
combo.j:18372: TV_IceImpact already defined as function
combo.j:18450: TV_FireGrenadeStartRaw already defined as function
combo.j:18612: TV_PoisonImpact already defined as function
failed with 3 errors
```

Готово исправление: `w123/torvin_w123_qa.j` — те же три функции переименованы в
`TV3_IceImpact`, `TV3_FireGrenadeStartRaw`, `TV3_PoisonImpact` (собственный префикс `TV3_`,
чтобы не пересекаться ни с `TV_`, ни с `W4`/`W5`). Проверка:

```
$ cat war3map.j torvin_w123_qa.j > combo2.j && pjass …
Parse successful: 18660 lines: /tmp/combo2.j
Parse successful: 44732 lines: <total>
0 ошибок
```

## 6. Что осталось непроверенным и почему

- **Фактический каст W-гранаты и урон по манекену.** Интерфейс под Xvfb без оконного менеджера
  не даёт стабильно открыть подсказку кнопки и навести каст; кнопки/хоткеи не подтверждены.
  QA-чат-команды требуют того же ввода. Это ограничение среды, а не карты.
- **Замедление в игре** (сосуществование с другими слоу, диспел, PauseUnit) — не проверено.
- **Поле огня после смерти владельца** (Q2) — не проверено.
- **Независимость яда от Талисры** — не проверено в игре.

## 7. Следующий шаг (конкретно)

1. Привести `w123/objects/abilities.csv` к базе `ANcl` и `BTVI`.
2. Собрать тестовую копию: QA-карта + `torvin_w123_qa.j` (имена уже не конфликтуют).
3. Прогнать по этой копии `GAME_TEST_MATRIX.md`, начиная с яда (`-poisonspawn`, `-poison20`,
   `-poisonstatus`), потому что там уже есть и манекены, и вывод в чат.
