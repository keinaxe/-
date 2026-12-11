"""Генерация wts-строк для балансной сборки: однотипные описания предметов.

Правила (из брифа):
  * описание предмета — единый формат: статы построчно + примечание об эффекте;
  * в описании рецепта — компоненты и где каждый покупается;
  * строка результата рецепта содержит блок «Из чего собирается».
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import balance as B  # noqa: E402

COLOR = {'T1': '|cff1eff00', 'T2': '|cff0070dd', 'T3': '|cffa335ee'}
TIER_WORD = {'T1': 'Необычный', 'T2': 'Редкий', 'T3': 'Эпический'}

STAT_NAME = {
    'урон': 'Урон героя', 'броня': 'Броня', 'HP': 'Здоровье',
    'сила': 'Сила', 'инт': 'Интеллект', 'ловк': 'Ловкость',
    'скор': 'Скорость передвижения', 'AS': 'Скорость атаки',
    'MR': 'Сопротивление магии', 'реген': 'Регенерация здоровья',
    'регманы': 'Регенерация маны',
}
PCT = {'AS', 'MR'}

# где покупается предмет: из списков usei лавок
META = B._load('apply-meta.json')
SPEC = META['SPEC']
SHOPS = META['SHOPS']
WHERE = {}
for shop, lst in SHOPS.items():
    for it in lst:
        WHERE.setdefault(it, []).append(shop)

def craft_cost(rid, _seen=None):
    """РЕКУРСИВНАЯ стоимость сборки: цена листьев из лавок + все свитки цепочки.

    Результаты рецептов в лавках не продаются, поэтому цена igol результата —
    справочная величина, а не цена покупки. Считать надо по дереву.
    """
    _seen = _seen or set()
    if rid in _seen:
        raise ValueError('цикл в рецептах: %s' % rid)
    _seen = _seen | {rid}
    _res, comps, _b, _e = B.RECIPES[rid]
    total = B.recipe_cost_of(rid)
    for c in comps:
        inner = B._RECIPE_OF.get(c)
        if inner:
            total += craft_cost(inner, _seen)
        else:
            total += B.price_of(c)
    return total


# исходные описания результатов (1.7) — берём вкусовую часть
_ORIG = B._load('orig_ides.json')


BASE = set(SHOPS.get('n00B', [])) | set(SHOPS.get('n00N', []))
_RECIPE_OF_ = {v[0]: k for k, v in B.RECIPES.items()}


def depth_of(item, seen=None):
    """Глубина крафта: 0 — продаётся в базовой лавке, 1..3 — цепочка рецептов."""
    if item in BASE:
        return 0
    rid = _RECIPE_OF_.get(item)
    if rid is None:
        return 0
    return 1 + max(depth_of(c) for c in B.RECIPES[rid][1])


def tier_of(rid):
    """Уровень по глубине: 1 — из базовых, 2 — из T1, 3 — из T2."""
    res = B.RECIPES[rid][0]
    d = depth_of(res)
    return 'T1' if d <= 1 else ('T2' if d == 2 else 'T3')


def real_stats(item):
    """Фактические статы предмета: SPEC (после правок) или старые способности."""
    if item in SPEC:
        return dict(SPEC[item])
    out = {}
    for a in (B.ITEMS.get(item, {}).get('mods', {}).get('iabi') or '').split(','):
        a = a.strip()
        if a in B.AB_VALUE:
            st, v = B.AB_VALUE[a]
            out[st] = out.get(st, 0) + v
    return out


def result_stats_real(rid):
    """Сумма фактических статов компонентов + бонус сборки."""
    res, comps, bonus, eff = B.RECIPES[rid]
    total = {}
    for c in comps:
        for st, v in real_stats(c).items():
            total[st] = total.get(st, 0) + v
    for st, v in bonus.items():
        total[st] = total.get(st, 0) + v
    return total


def fmt_stat(stat, val):
    if val == 0:
        return None
    sign = '+' if val > 0 else ''
    if stat in PCT:
        return '%s%s%d%% %s' % (sign, '', val, STAT_NAME[stat])
    if stat in ('реген', 'регманы'):
        return '%s%s %s в секунду' % (sign, val, STAT_NAME[stat])
    return '%s%s %s' % (sign, val, STAT_NAME[stat])


def stat_lines(stats):
    order = ['урон', 'броня', 'сила', 'ловк', 'инт', 'HP', 'реген', 'регманы',
             'AS', 'скор', 'MR']
    out = []
    for st in order:
        if st in stats:
            line = fmt_stat(st, stats[st])
            if line:
                out.append(line)
    return out


_RECIPE_OF = {v[0]: k for k, v in B.RECIPES.items()}


_RECIPE_OF = {v[0]: k for k, v in B.RECIPES.items()}


def where_of(item, depth=0):
    """Коротко: где взять предмет — в лавке или по рецепту (1 уровень вглубь)."""
    shops = WHERE.get(item)
    if shops:
        return ', '.join(B.SHOP_NAME.get(s, s) for s in shops)
    rid = _RECIPE_OF.get(item)
    if rid is None:
        return 'в продаже нет'
    shop = WHERE.get(rid)
    if depth >= 1:
        return 'рецепт «%s»%s' % (rid, ' (%s)' % B.SHOP_NAME.get(shop[0], shop[0]) if shop else '')
    comps = B.RECIPES[rid][1]
    inner = ' + '.join(B.name_of(c) for c in comps)
    tail = ' — свиток рецепта в «%s»' % B.SHOP_NAME.get(shop[0], shop[0]) if shop else ''
    return 'по рецепту: %s%s' % (inner, tail)


def recipe_block(rid):
    """Блок «Из чего собирается» для описания предмета."""
    res, comps = B.RECIPES[rid][0], B.RECIPES[rid][1]
    lines = []
    for c in comps:
        lines.append('  • %s — %s' % (B.name_of(c), where_of(c)))
    shop = WHERE.get(rid)
    tail = 'Свиток рецепта: %s.' % B.SHOP_NAME.get(shop[0], shop[0]) if shop else ''
    return '|n|n|cffffcc00Из чего собирается:|r|n' + '|n'.join(lines) + ('|n' + tail if tail else '')


def effect_note(rid):
    """Вкусовая фраза из исходного описания (после [Редкость])."""
    res = B.RECIPES[rid][0]
    raw = _ORIG.get(res, '')
    raw = re.sub(r'\|c[0-9a-fA-F]{8}|\|r', '', raw)
    raw = re.sub(r'^\s*\[[^\]]*\]\s*', '', raw)
    # обрезаем до первой точки после описания статов
    frag = [x.strip() for x in raw.split('|n') if x.strip()]
    if not frag:
        return ''
    # последняя часть — обычно вкусовая; если она про статы, отбрасываем
    tail = frag[-1]
    if re.search(r'\+\s*\d|Увеличивает|увеличивает', tail) and len(frag) == 1:
        return ''
    tail = re.split(r'(?<=[.!?])\s', tail)[0]
    return tail.rstrip('.')


def describe(rid):
    """Описание предмета-результата (однотипное)."""
    res, comps, bonus, eff = B.RECIPES[rid]
    tier = tier_of(rid)
    stats = result_stats_real(rid)
    parts = ['%s[%s]|r %s' % (COLOR[tier], TIER_WORD[tier], B.name_of(res))]
    lines = stat_lines(stats)
    if lines:
        parts.append('; '.join(lines) + '.')
    # вкусовые фразы из 1.7 не используем: они описывают старые числа

    body = '|n'.join(parts)
    return body + recipe_block(rid)


def describe_component(item):
    """Описание обычного предмета — тот же шаблон, без блока рецепта."""
    stats = real_stats(item)
    # какой редкости предмет — по цене
    price = B.price_of(item)
    if price >= 1500:
        tier = 'T3'
    elif price >= 700:
        tier = 'T2'
    else:
        tier = 'T1'
    parts = ['%s[%s]|r %s' % (COLOR[tier], TIER_WORD[tier], B.name_of(item))]
    lines = stat_lines(stats)
    if lines:
        parts.append('; '.join(lines) + '.')
    parts.append('Продаётся: ' + where_of(item) + '.')
    return '|n'.join(parts)


def build_strings():
    """id → текст. id закреплены за предметами/способностями в apply_balance."""
    out = {}
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        out['%s.ides' % res] = describe(rid)
        out['%s.utip' % res] = '%s[%s]|r %s' % (
            COLOR[tier_of(rid)], TIER_WORD[tier_of(rid)], B.name_of(res))
    return out


if __name__ == '__main__':
    for rid in ['R001', 'R026', 'R046', 'R053']:
        print('===', rid, '→', B.RECIPES[rid][0])
        print(describe(rid).replace('|n', '\n'))
        print()
    print('=== компонент I033 ===')
    print(describe_component('I033').replace('|n', '\n'))

def tooltip_body(rid):
    """Тело тултипа результата: статы + цены, КАК В ИГРЕ.

    Цена предмета — фактический igol результата (та же цифра стоит в игре).
    Компоненты и свиток показаны как «из чего собирается» с их igol.
    Их сумма намеренно НЕ объявляется итогом: в исходной карте igol не
    построен по формуле «компоненты + свиток» (47 из 49 расходятся),
    и обещать арифметику, которой нет в игре, нельзя.
    """
    res, comps, bonus, eff = B.RECIPES[rid]
    tier = tier_of(rid)
    stats = result_stats_real(rid)
    lines = ['%s[%s]|r %s' % (COLOR[tier], TIER_WORD[tier], B.name_of(res))]
    sl = stat_lines(stats)
    if sl:
        lines.append('; '.join(sl) + '.')
    scroll = B.recipe_cost_of(rid)
    total = craft_cost(rid)
    lines.append('|cffffcc00Стоимость сборки:|r %d зол.' % total)
    lines.append('|cffffcc00Из чего собирается:|r')
    for c in comps:
        if c in B._RECIPE_OF:
            lines.append('  • %s (собирается, %d зол.)' % (B.name_of(c), craft_cost(B._RECIPE_OF[c])))
        else:
            lines.append('  • %s (лавка, %d зол.)' % (B.name_of(c), B.price_of(c)))
    lines.append('|cffffcc00Свиток рецепта:|r %d зол.' % scroll)
    return '|n'.join(lines)


def tooltip_name(rid):
    """Короткая строка имени для utip — без цен."""
    res = B.RECIPES[rid][0]
    tier = tier_of(rid)
    return '%s[%s]|r %s' % (COLOR[tier], TIER_WORD[tier], B.name_of(res))

def describe_scroll(rid):
    """Описание свитка: что во что собирается + реальные цены карты.

    Итог НЕ объявляется суммой: цена результата в карте — своё поле igol,
    оно не обязано равняться компоненты + свиток.
    """
    res, comps, bonus, eff = B.RECIPES[rid]
    tier = tier_of(rid)
    scroll = B.recipe_cost_of(rid)
    total = craft_cost(rid)
    lines = ['%s[Свиток]|r %s' % (COLOR[tier], B.name_of(rid))]
    lines.append('|cffffcc00Собирается в:|r %s' % B.name_of(res))
    lines.append('|cffffcc00Компоненты:|r')
    for c in comps:
        if c in B._RECIPE_OF:
            lines.append('  • %s (собирается, %d зол.)' % (B.name_of(c), craft_cost(B._RECIPE_OF[c])))
        else:
            lines.append('  • %s (лавка, %d зол.)' % (B.name_of(c), B.price_of(c)))
    lines.append('|cffffcc00Цена свитка:|r %d зол.' % scroll)
    lines.append('|cffffcc00Стоимость сборки:|r %d зол.' % total)
    return '|n'.join(lines)
