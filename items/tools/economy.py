#!/usr/bin/env python3
"""Экономика карты из war3map.j: доходы, награды, затраты.

Статический разбор скрипта карты — НЕ игровой тест. Все числа помечены
как «из кода», источники указаны построчно.

    python3 tools/economy.py                 # сводка
    python3 tools/economy.py --waves         # доход по волнам
    python3 tools/economy.py --formula       # формулы с цитатами
    python3 tools/economy.py --json
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

MAP = os.environ.get('ITEMS_BASE_MAP', '/home/user/Castle Defense v 1.7.w3x')


def _jass():
    from mpq import MpqReader
    with open(MAP, 'rb') as f:
        raw = f.read()
    off = 512 if raw[:4] == b'HM3W' else 0
    return MpqReader(raw[off:]).read('war3map.j').decode('utf-8', errors='surrogateescape')


def formula(j, name, span=900, back=400):
    i = j.find(name)
    if i < 0:
        return None
    return j[max(0, i - back):i + span]


def waves(j):
    """Типы юнитов по волнам: ищем массивы волн."""
    out = {}
    # udg_CDWaveNames используется для подписи; состав берём из инициализации
    for m in re.finditer(r"set udg_CDWaveName\w*\[(\d+)\] = \"([^\"]+)\"", j):
        out[int(m.group(1))] = m.group(2)
    return out


def creatures(j):
    """Таблица CDTypeInfo: rank (0..3) и trait (0..4) по типам юнитов."""
    rows = {}
    for m in re.finditer(r"SaveInteger\(udg_CDTypeInfo, '([^']+)', ([01]), (-?[\w']+)\)", j):
        code, key, val = m.group(1), int(m.group(2)), m.group(3)
        if val.startswith("'") and val.endswith("'"):
            continue          # ссылка на другую запись, не число
        rows.setdefault(code, {})[key] = int(val)
    return rows


def bounties(wave_no, rank=0, trait=0):
    """Формула награды за убийство (из Trig_CreepDies_03)."""
    gold = 5 + wave_no
    if rank == 3:
        gold = 2 * gold
    elif rank == 2:
        gold = gold + max(2, gold * 30 // 100)
    if trait == 4:
        gold = gold + max(1, gold // 4)
    return gold


def main(argv):
    j = _jass()
    if '--formula' in argv:
        for name in ('local integer gold = 5 + udg_WaveNumber',
                     'Казначей повержен',
                     'Волна отбита',
                     'AdjustPlayerStateBJ( 100'):
            blk = formula(j, name)
            print('=== %s' % name)
            print(blk)
            print()
        return 0

    if not any(a in argv for a in ('--players', '--players8', '--afford', '--check-wave1', '--expected')):
        rows = creatures(j)
        ranks = {}
        for code, d in rows.items():
            ranks.setdefault((d.get(0, 0), d.get(1, 0)), []).append(code)
        print('типов юнитов в CDTypeInfo: %d' % len(rows))
        for (rank, trait), codes in sorted(ranks.items()):
            print('  ранг %d, trait %d: %2d типов' % (rank, trait, len(codes)))

    if '--players8' in argv:
        print('8 игроков: чувствительность к доле убийств')
        print('%6s %10s %11s %10s' % ('доля', 'доход', 'на игрока', 'R002 с волны'))
        import texts as TX
        need = TX.craft_cost('R002')
        for share in (1.0, 0.8, 0.6, 0.4):
            rows_, tot = expected_total(50, 8, share)
            c = 0
            w = None
            for r in rows_:
                c += r['total']
                if c >= need:
                    w = r['wave']
                    break
            print('%5d%% %10.0f %11.0f %10s' % (share * 100, tot, tot / 8, w))
        print()
        print('распределение при 8 игроках:')
        for label, share in (('все убийства одному', 1.0), ('делятся поровну', 1.0 / 8)):
            rows_, tot = expected_total(50, 8, share)
            print('  %-22s доход %8.0f, на игрока %8.0f' % (label, tot, tot / 8))
        return 0

    if '--players' in argv:
        print('%8s %12s %10s %12s' % ('игроков', 'мобов', 'доход', 'на игрока'))
        for h in (1, 2, 3, 4):
            rows_, tot = expected_total(50, h, 1.0)
            print('%8d %12d %10.0f %12.0f'
                  % (h, sum(r['creatures'] for r in rows_), tot, tot / h))
        return 0

    if '--afford' in argv:
        import balance as B
        print('%-6s %-24s %7s %7s %6s' % ('рецепт', 'предмет', 'сборка', 'волна', '100%'))
        for rid in sorted(B.RECIPES):
            w100, tot = waves_to_afford(rid, 1.0)
            w60, _ = waves_to_afford(rid, 0.6)
            print('%-6s %-24s %7d %7s %6s'
                  % (rid, B.name_of(B.RECIPES[rid][0])[:24],
                     __import__('texts').craft_cost(rid), w100, w60))
        return 0

    if '--check-wave1' in argv:
        r = wave1_check()
        print('наблюдение (Бета-тестер 2): %d -> %d' % (r['start'], r['observed']))
        print('модель:                      %+d = %d' % (r['model_delta'], r['model_total']))
        print('совпало:', 'ДА' if r['match'] else 'НЕТ')
        return 0 if r['match'] else 1

    if '--expected' in argv:
        print('ожидаемый доход по волнам (модель, казначей 20%, trait4 1/5):')
        print('%6s %7s %9s %9s %9s' % ('волна', 'мобов', 'с мобов', 'казначей', 'итого'))
        for w in range(1, 51):
            r = expected_wave_income(w)
            if w <= 5 or w % 10 == 0:
                print('%6d %7d %9.0f %9.2f %9.0f'
                      % (w, r['creatures'], r['mob'], r['treasure'], r['total']))
        for share in (1.0, 0.8, 0.6):
            _rows, tot = expected_total(50, 1, share)
            print('  доля убийств герою %3d%%: %6.0f за 50 волн' % (share * 100, tot))
        return 0

    if '--waves' in argv:
        print('\nнаграда за 1 моба по формуле (5 + номер волны):')
        print('%6s %10s %10s %10s' % ('волна', 'обычный', 'ранг 2', 'ранг 3'))
        for w in range(1, 51):
            print('%6d %10d %10d %10d'
                  % (w, bounties(w), bounties(w, 2), bounties(w, 3)))
        return 0

    if '--json' in argv:
        print(json.dumps({'units': rows,
                          'bounty_1_50': {str(w): {'normal': bounties(w),
                                                   'rank2': bounties(w, 2),
                                                   'rank3': bounties(w, 3)}
                                          for w in range(1, 51)}},
                         ensure_ascii=False, indent=1))
        return 0

    print('\nформулы:')
    for name, label in (('local integer gold = 5 + udg_WaveNumber', 'награда за убийство'),
                        ('Казначей повержен', 'казначей'),
                        ('Волна отбита', 'конец волны')):
        blk = formula(j, name, span=320, back=60)
        print('--- %s' % label)
        print((blk or 'не найдено').replace('\r\n', '\n')[:400])
    return 0


# --- модель дохода волны (из кода, не игровой тест) -------------------------

def wave_floor_level(w, cap=100):
    """Минимальный уровень после волны: CD_HeroWaveProgress.

    floorLevel = 2 * udg_WaveNumber + 2, потолок 100.
    Применяется к новым героям при завершении волны, НЕ за убийство.
    Это принудительный SetHeroLevel, а не накопление XP.
    """
    return min(2 * w + 2, cap)


def waves_to_afford(recipe_id, kill_share=1.0, waves=50):
    """С какой волны накоплений хватает на рекурсивную сборку предмета."""
    import texts as TX
    need = TX.craft_cost(recipe_id)
    total = 0
    for r in (expected_wave_income(w, 1, kill_share) for w in range(1, waves + 1)):
        total += r['total']
        if total >= need:
            return r['wave'], int(total)
    return None, int(total)


def wave1_check():
    """Сверка с чужим наблюдением: 500 -> 620 после волны 1.

    Бета-тестер 2 (#14): на неизменённой карте золото 500 -> 620.
    Модель: 2 обычных x 6 + 1 элита(ранг 2) x 8 + 100 за волну = 120.

    ВАЖНО: совпадение только СОГЛАСУЕТСЯ с моделью. Без журнала добиваний,
    ролей врагов и казначея оно не подтверждает каждую формулу и не
    доказывает отсутствие казначея — он мог появиться и уйти (+50 не выдаётся).
    """
    w = 1
    n = wave_creatures(w)
    e = wave_elites(w)
    total = (n - e) * bounties(w) + e * bounties(w, 2) + 100
    return {'observed': 620, 'start': 500, 'model_delta': total,
            'model_total': 500 + total, 'match': 500 + total == 620}


def wave_creatures(w, humans=1):
    """Сколько мобов создаёт волна. Trig_WaveStart_01_Actions."""
    return ((8 + 3 * w) * (20 + 10 * humans) + 50) // 100


def wave_elites(w):
    """Элит в волне: 1 + (волна-1)/15. CD_PickWaveType / WaveStart."""
    return 1 + (w - 1) // 15


def specials(w):
    """Случайных «специальных» мобов: GetRandomInt(1,3) — от 1 до 3."""
    return (1, 3)


def wave_income(w, humans=1, all_kills_to_hero=True):
    """Доход волны в золоте.

    all_kills_to_hero=True — верхняя оценка: каждое убийство засчитано герою.
    Награда идёт ТОЛЬКО убийце (AdjustPlayerStateBJ(gold, GetOwningPlayer(GetKillingUnitBJ()))),
    поэтому если замок/башни добьют часть волны, доход меньше.
    """
    n = wave_creatures(w, humans)
    e = min(wave_elites(w), n)
    base = bounties(w)
    elite = bounties(w, 2)      # элита карты = ранг 2
    # специальные: доля в [1..3] от n, средний trait = 2.5 => 3/5 шанс trait==4 (+25%)
    s_min, s_max = specials(w)
    s_avg = (s_min + s_max) / 2.0
    frac_trait4 = 1.0 / 5.0
    normal = max(0, n - e)
    mob = normal * base + e * elite
    if not all_kills_to_hero:
        mob *= 0.0
    # надбавка trait==4 у обычных и специальных
    bonus_trait4 = (normal * frac_trait4) * max(1, base // 4) * (s_avg / n if n else 0)
    treasure = 50                                   # CD_TreasureDeath, каждому
    clear = 0 if w == 50 else 100                   # Trig_CreepDies_03
    return {
        'wave': w, 'creatures': n, 'elites': e,
        'mob_gold': int(mob + bonus_trait4),
        'treasure': treasure, 'clear': clear,
        'total': int(mob + bonus_trait4) + treasure + clear,
    }


def cumulative(waves=50, humans=1):
    total = 0
    out = []
    for w in range(1, waves + 1):
        r = wave_income(w, humans)
        total += r['total']
        r['cumulative'] = total
        out.append(r)
    return out


def craft_cost(recipe_id):
    """РЕКУРСИВНАЯ стоимость сборки — единый источник истины в texts.craft_cost.

    Здесь намеренно нет своей реализации: раньше было две формулы
    (простая и рекурсивная), и таблицы расходились.
    """
    import texts as TX
    return TX.craft_cost(recipe_id)


def markup_table():
    """igol результата минус реальная стоимость сборки."""
    import balance as B
    import texts as TX
    out = []
    for rid in sorted(B.RECIPES):
        res = B.RECIPES[rid][0]
        craft = craft_cost(rid)
        igol = B.price_of(res)
        out.append({'recipe': rid, 'item': res, 'name': B.name_of(res),
                    'tier': TX.tier_of(rid), 'craft': craft, 'igol': igol,
                    'delta': igol - craft})
    return out

def treasure_spawn(w):
    """Вероятность появления казначея: CD_CreateTreasure.

    20%, и только на волнах 1..50, НЕ кратных 5.
    """
    if w < 1 or w > 50 or w % 5 == 0:
        return 0.0
    return 0.20


def expected_wave_income(w, humans=1, kill_share=1.0):
    """Ожидаемый доход волны с учётом вероятностей.

    - награда за моба идёт ТОЛЬКО убийце: kill_share — доля убийств герою;
    - казначей появляется с 20% и даёт 50 каждому ТОЛЬКО если убит им;
    - элит: 1 + (w-1)/15, каждая заменяет обычного;
    - trait==4 (1 из 5 особых) даёт +25% — учитываем средним.
    """
    n = wave_creatures(w, humans)
    e = min(wave_elites(w), n)
    base = bounties(w)
    elite = bounties(w, 2)
    normal = max(0, n - e)
    mob = (normal * base + e * elite)
    # средняя надбавка trait==4: ~1/5 особых, +25%
    mob *= (1 + 0.25 / 5.0)
    mob *= kill_share
    t = 50.0 * treasure_spawn(w) * kill_share
    clear = 0 if w == 50 else 100
    return {'wave': w, 'creatures': n, 'elites': e,
            'mob': mob, 'treasure': t, 'clear': clear,
            'total': mob + t + clear,
            'treasure_chance': treasure_spawn(w)}


def expected_total(waves=50, humans=1, kill_share=1.0):
    rows = [expected_wave_income(w, humans, kill_share) for w in range(1, waves + 1)]
    return rows, sum(r['total'] for r in rows)


if __name__ == '__main__':
    sys.exit(main(sys.argv))

