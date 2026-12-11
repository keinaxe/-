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
        import texts as TX
        need = TX.craft_cost('R002')
        print('8 игроков: личный доход одного против командного фонда')
        print('%8s %14s %14s' % ('игроков', 'личный', 'команда'))
        for h in (1, 2, 4, 8):
            print('%8d %14.0f %14.0f'
                  % (h, personal_total(50, h, 1.0 / h), team_total(50, h)))
        print()
        g = guaranteed_income(8)
        print('гарантировано (только волны, без казначея): %.0f команде, %.0f на игрока'
              % (g['clear_team'], g['clear_each']))
        t = treasure_expected(8)
        print('казначей: ожидание %.0f на игрока при допущении «убит» — НЕ гарантия'
              % t['each'])
        print()
        print('сценарии 8 игроков:')
        for label, share in (('равное деление', 1.0 / 8), ('все одному', 1.0)):
            one = personal_total(50, 8, share)
            print('  %-14s личный %9.0f' % (label, one))
        print()
        print('R002 (%.0f) с волны по личному доходу:' % need)
        for label, share in (('равное деление', 1.0 / 8), ('все одному', 1.0)):
            c = 0
            w = None
            for i in range(1, 51):
                c += personal_income(i, 8, share)['personal']
                if c >= need:
                    w = i
                    break
            print('  %-14s с волны %s' % (label, w))
        r = check_consistency(8)
        print()
        print('сверка (личные x8 == команда):', r['ok'])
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


def trait4_bonus(w, humans=1):
    """Ожидаемый бонус trait4 за волну — только для специальных мобов.

    Верифицировано по war3map.j (Trig_CreepDies_03, строка 11757):
    trait4 = +25% (gold/4) применяется ТОЛЬКО к специальным моб-types (q0xx).
    Регулярные (nW01) и элитные (nE01) имеют trait=0 — без бонуса.

    - специальных в волне: GetRandomInt(1,3) → среднее 2 (строка 11574);
    - trait каждого специального: GetRandomInt(1,4) → P(trait4)=1/4 (строка 1951);
    - бонус: +25% от боунти специального (base = 5+волна, rank 0/1).
    """
    base = bounties(w)
    specials_avg = 2.0          # среднее GetRandomInt(1,3)
    p_trait4 = 1.0 / 4.0        # GetRandomInt(1,4)
    return specials_avg * p_trait4 * max(1, base // 4)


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
    normal = max(0, n - e)
    mob = normal * base + e * elite
    if not all_kills_to_hero:
        mob *= 0.0
    # бонус trait4 — только на специальные моб (верифицировано по JASS, trait4_bonus)
    bonus_trait4 = trait4_bonus(w, humans)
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
    """Вероятность появления казначея: CD_CreateTreasure. 20%, волны 1-50 не кратные 5."""
    if w < 1 or w > 50 or w % 5 == 0:
        return 0.0
    return 0.20


def personal_income(w, humans=1, kill_share=1.0):
    """ЛИЧНЫЙ доход ОДНОГО игрока за волну.

    kill_share — доля убийств, доставшихся ЭТОМУ игроку (награда за моба
    идёт только убийце). Бонус 100 за волну и 50 за казначея выдаются
    КАЖДОМУ игроку и не делятся.
    """
    n = wave_creatures(w, humans)
    e = min(wave_elites(w), n)
    base = bounties(w)
    elite = bounties(w, 2)
    normal = max(0, n - e)
    # trait4 бонус только на специальные моб (верифицировано по JASS);
    # общая добыча мобов делится по kill_share (идёт только убийце).
    mob = (normal * base + e * elite + trait4_bonus(w, humans)) * kill_share
    clear = 0 if w == 50 else 100
    treasure = 50.0 * treasure_spawn(w)
    return {'wave': w, 'creatures': n, 'elites': e,
            'mob': mob, 'clear': clear, 'treasure': treasure,
            'personal': mob + clear + treasure}


def team_income(w, humans=1):
    """КОМАНДНЫЙ доход за волну: сумма по всем игрокам.

    Мобы уходят только убийце (сумма от распределения не зависит),
    бонусы 100 и 50 выдаются каждому, поэтому умножаются на число игроков.
    """
    n = wave_creatures(w, humans)
    e = min(wave_elites(w), n)
    base = bounties(w)
    elite = bounties(w, 2)
    normal = max(0, n - e)
    # trait4 бонус только на специальные моб (верифицировано по JASS);
    # командная добыча мобов — сумма по убийцам (не зависит от распределения).
    mob_total = normal * base + e * elite + trait4_bonus(w, humans)
    clear_each = 0 if w == 50 else 100
    treasure_each = 50.0 * treasure_spawn(w)
    return {'wave': w, 'mob_total': mob_total,
            'clear_total': clear_each * humans,
            'treasure_total': treasure_each * humans,
            'total': mob_total + clear_each * humans + treasure_each * humans}


def personal_total(waves=50, humans=1, kill_share=1.0):
    return sum(personal_income(w, humans, kill_share)['personal']
               for w in range(1, waves + 1))


def team_total(waves=50, humans=1):
    return sum(team_income(w, humans)['total'] for w in range(1, waves + 1))


def check_consistency(humans=8, waves=50):
    """Сверка: personal_total даёт ОДНОГО игрока, team_total — всех.

    Значит personal_total * humans должно равняться team_total
    при равном делении убийств (kill_share = 1/humans).
    """
    one = personal_total(waves, humans, 1.0 / humans)
    team = team_total(waves, humans)
    return {'personal_one': one, 'personal_all': one * humans,
            'team': team, 'diff': one * humans - team,
            'ok': abs(one * humans - team) < 1e-6}


def guaranteed_income(humans=8, waves=50):
    """ГАРАНТИРОВАННЫЙ минимум: ТОЛЬКО выплаты за пройденные волны.

    100 каждому игроку за каждую отбитую волну, кроме 50-й (там бонуса нет).
    Ни мобы, ни казначей сюда НЕ входят: казначей появляется случайно (20 %),
    и его убийство не гарантировано.
    """
    clear_each = 100 * (waves - 1)          # 49 пройденных волн
    return {'clear_each': clear_each, 'clear_team': clear_each * humans,
            'players': humans, 'waves': waves}


def treasure_expected(humans=8, waves=50, p_killed=1.0):
    """ОЖИДАНИЕ от казначея — условная оценка, НЕ гарантия.

    Разделены три вероятности:
      P(появился) = 20 % на волнах, не кратных 5;
      P(убит | появился) = p_killed (параметр; при побеге награды нет);
      награда 50 КАЖДОМУ игроку при убийстве.
    """
    spawn = sum(treasure_spawn(w) for w in range(1, waves + 1))
    each = 50.0 * spawn * p_killed
    return {'spawn_waves': spawn, 'p_killed_given_spawn': p_killed,
            'each': each, 'team': each * humans,
            'note': 'условная оценка, не гарантия'}


if __name__ == '__main__':
    sys.exit(main(sys.argv))
