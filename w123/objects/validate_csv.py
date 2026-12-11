#!/usr/bin/env python3
"""Проверка CSV-спецификации объектов W1–W3.

Зачем: спецификацию должен читать любой инструмент, поэтому все строки
обязаны иметь столько же полей, сколько заголовок, а обязательные колонки —
быть заполнены (кроме явно разрешённых пустых).

Это проверка структуры, а не игровых данных.

Запуск: python3 w123/objects/validate_csv.py
Код возврата: 0 — всё в порядке, 1 — есть расхождения.
"""
import csv
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# файл -> обязательные (непустые) колонки
REQUIRED = {
    'abilities.csv': ['rawcode', 'base', 'target_type', 'cast_range', 'mana_cost', 'cooldown', 'max_level'],
    'units.csv': ['rawcode', 'base', 'note'],
    'buffs.csv': ['rawcode', 'strategy', 'note'],
    'icons.csv': ['slot', 'btn', 'disbtn', 'import_required'],
    'hashtable_keys.csv': ['system', 'owner_table', 'owner_key', 'meaning'],
}

# значения-«маркеры», которые обязаны быть явно помечены как неподтверждённые
DRAFT_MARKERS = ('НЕ ПОДТВЕРЖДЕНО', 'черновик', 'не проверено', 'требует сверки')


def main():
    rc = 0
    for name, required in REQUIRED.items():
        path = os.path.join(HERE, name)
        with open(path, encoding='utf8', newline='') as f:
            rows = list(csv.DictReader(f, delimiter=';'))
            f.seek(0)
            header = next(csv.reader(f, delimiter=';'))
        problems = []
        for i, row in enumerate(rows, start=2):
            extra = [k for k in row if k is None]           # лишние поля
            if extra or None in row.values():
                problems.append('строка %d: число полей не совпадает с заголовком (%d)' % (i, len(header)))
                continue
            for col in required:
                if not (row.get(col) or '').strip():
                    problems.append('строка %d: пустая обязательная колонка %r' % (i, col))
        print('%s: %d записей, %d колонок — %s' % (name, len(rows), len(header),
                                                   'OK' if not problems else 'ПРОБЛЕМЫ'))
        for p in problems:
            print('   ' + p)
            rc = 1
    # отдельная проверка: базы способностей не должны выдаваться за подтверждённые
    with open(os.path.join(HERE, 'abilities.csv'), encoding='utf8', newline='') as f:
        for row in csv.DictReader(f, delimiter=';'):
            base = row['base']
            if 'AHtb' in base:
                print('abilities.csv: %s указывает AHtb, но QA-сборщик использует Ncl2/ANcl — '
                      'это должно быть помечено как неподтверждённое' % row['rawcode'])
                rc = 1
            if (base != 'НЕ ПОДТВЕРЖДЕНО — черновик'
                    and not any(m in base for m in DRAFT_MARKERS)
                    and not any(m in (row.get('base_source') or '') for m in DRAFT_MARKERS)):
                print('abilities.csv: %s база %r не помечена как черновик' % (row['rawcode'], base))
                rc = 1
    return rc


if __name__ == '__main__':
    sys.exit(main())
