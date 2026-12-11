#!/usr/bin/env python3
"""Сравнение цен: карта (igol) против модели (компоненты + свиток).

Только чтение. Карта не нужна — данные берутся из data/items.json.

    python3 tools/price_compare.py
    python3 tools/price_compare.py --json
    python3 tools/price_compare.py R063      # подробно по одному рецепту

Статус цен: проект, не утверждено. См. work/PRICES-R063.md.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import balance as B


def rows():
    out = []
    for rid in sorted(B.RECIPES):
        res = B.RECIPES[rid][0]
        map_price = B.price_of(res)
        model_price = B.price_of_item(res)
        out.append({
            'recipe': rid,
            'item': res,
            'name': B.name_of(res),
            'map': map_price,
            'model': model_price,
            'delta': model_price - map_price,
        })
    return out


def detail(rid):
    res, comps, _bonus, _eff = B.RECIPES[rid]
    print('%s  %s' % (rid, B.name_of(res)))
    print('  в карте: %d | модель: %d' % (B.price_of(res), B.price_of_item(res)))
    for c in comps:
        inner = ' (сам рецепт %s)' % B._RECIPE_OF[c] if c in B._RECIPE_OF else ''
        print('   - %-5s %-22s карта %5d | модель %5d%s'
              % (c, B.name_of(c), B.price_of(c), B.price_of_item(c), inner))
    print('   свиток: %d' % B.recipe_cost_of(rid))


def main(argv):
    if '--json' in argv:
        print(json.dumps(rows(), ensure_ascii=False, indent=1))
        return 0
    args = [a for a in argv[1:] if not a.startswith('-')]
    if args:
        for rid in args:
            if rid not in B.RECIPES:
                print('нет рецепта:', rid, file=sys.stderr)
                return 1
            detail(rid)
            print()
        return 0

    data = rows()
    data.sort(key=lambda r: -abs(r['delta']))
    print('%-5s %-28s %8s %8s %8s' % ('id', 'имя', 'в карте', 'модель', 'дельта'))
    for r in data:
        print('%-5s %-28s %8d %8d %+8d'
              % (r['item'], r['name'][:28], r['map'], r['model'], r['delta']))
    print()
    same = sum(1 for r in data if r['delta'] == 0)
    cheaper = sum(1 for r in data if r['delta'] < 0)
    avg = round(sum(r['delta'] for r in data) / len(data))
    print('всего %d | совпало %d | дешевле модель %d | средняя дельта %+d'
          % (len(data), same, cheaper, avg))
    print('ВНИМАНИЕ: цены — проект, не утверждены.')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
