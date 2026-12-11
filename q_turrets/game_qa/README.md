# Локальный одиночный engine QA Q — 2026-12-11

**Это диагностический стенд, не готовая способность и не релизная карта.**
Результаты и ограничения: [ENGINE_REPORT.md](ENGINE_REPORT.md).
Файлы `evidence/*.pld` — текст журнала PreloadGen. Не запускать как JASS.
Ни игра, ни собранные карты, ни полные извлечённые исходники карты сюда не включены.

## Состав

- `build_probe.py`: проверяет SHA разрешённой source QA; заменяет старый Q-блок
  нашим точным draft, добавляет диагностические хуки только в локальную копию;
  меняет у tf01 только ua1b/ua1d/ua1s. Сохраняет manifest SHA JASS/объектов/карты;
  читает записанный MPQ обратно и сравнивает байты.
- `diagnostics.j`: собственные цели, source/value/time/target/call для каждого
  damage event; explicit attack / no-order acquisition; mutation первого callback;
  снимок refs до и после ЯВНОЙ финальной очистки.
- `run_series.py`: fresh Wine-session на случай, pjass полной карты перед запуском,
  ограниченные ожидания окна/лога, последовательные одиночные запуски; остановка
  серии при неполном результате. Требует подготовленные runtime/Xvfb/source.
- `analyse_log.py`: читает PLD как текст и формирует JSON. Контекст `incall=true`
  — измеренный синхронный wrapper, не универсальный классификатор чужих событий.
- `test_evidence.py`: офлайн-регрессия записанных фактов. **Не повторный запуск игры.**
- `evidence/`: 28 завершённых logs, manifests, pjass outputs, summaries и SHA256SUMS.
  Provenance указывает версии harness; позднейшие варианты harness не подменяют
  исходные результаты. Полные карты остаются только локально.

## Воспроизведение в подготовленной среде

Пути намеренно привязаны к отдельной sandbox-среде. Не запускать на оригинале
или на произвольной карте. Нужны mpyq, smpq/StormLib, pjass с headers 1.26,
Wine 11.23, рабочая разрешённая Warcraft 1.26, dedicated prefix и Xvfb :226.

```bash
python3 q_turrets/game_qa/run_series.py \
  --source /home/user/work/q_game_qa/source/Torvin-QA-f6fb1b59.w3x \
  --extract /home/user/work/q_game_qa/extract \
  --out /home/user/.cache/agent2-q-probes \
  --results /home/user/work/q_game_qa/results \
  --cases control,A,B,C,D,N1,N2a,N2b,cap63,cap64,cap65,autoC,autoA \
  --tag repeat-new
# Дополнительные тестовые поля оружия, НЕ баланс:
# --cases zeroNegOn,zeroNegOff,zeroSidesOn,zeroSidesOff --tag zero-new
python3 q_turrets/game_qa/analyse_log.py \
  q_turrets/game_qa/evidence/r2-*.pld --out /home/user/work/reanalysis.json
python3 -m unittest discover -s q_turrets/game_qa -p 'test_*.py' -v
python3 -m unittest discover -s q_turrets/offline -p 'test_*.py' -v
(cd q_turrets/game_qa/evidence && sha256sum -c SHA256SUMS)
```

Runtime launcher: `work/warcraft_runtime/run-warcraft.sh -loadfile 'Maps\QA\q-agent2-series.w3x'`.
Загрузка исходной QA предварительно проверена визуально: Торвин HT07 в игре.
Основные результаты снимаются damage listeners, а не по одной картинке/тексту saved.
Исходная QA содержит старые прототипы/панели/стандартные модели-заглушки; это не
проверка интерфейса, визуальных ресурсов или всей матрицы Q.
