#!/usr/bin/env python3
"""Статическая проверка парности создания/освобождения handle'ов в JASS-файле.

Это не анализатор путей исполнения: он ищет по каждой функции все вызовы
создания и освобождения и сообщает о дисбалансе и о ранних return после
создания. Результат — повод для ручной проверки, а не доказательство утечки.

Запуск: python3 w123/lint_handles.py [файл ...]
"""
import re
import sys
from collections import defaultdict

# (создание, освобождение)
PAIRS = [
    ('CreateTimer', 'DestroyTimer'),
    ('CreateGroup', 'DestroyGroup'),
    ('AddSpecialEffect', 'DestroyEffect'),
    ('AddSpecialEffectTarget', 'DestroyEffect'),
    ('CreateTextTag', 'DestroyTextTag'),
    ('CreateUnit', 'RemoveUnit'),
    ('CreateTrigger', 'DestroyTrigger'),
]

# Для этих пар освобождение может (и должно) быть в другой функции,
# поэтому одиночные «destroy без create» не считаются находкой.
DESTROY_ONLY_OK = {'DestroyTimer', 'DestroyEffect', 'DestroyTextTag', 'DestroyGroup', 'DestroyTrigger'}

FUNC_RE = re.compile(r'^(function\s+(\w+)\s+takes[^\n]*\n)(.*?)^endfunction', re.M | re.S)


def split_functions(src):
    return [(m.group(2), m.group(3), src[:m.start()].count('\n') + 1)
            for m in FUNC_RE.finditer(src)]


def analyze(path):
    src = open(path, encoding='utf8', errors='replace').read()
    findings = []
    stats = defaultdict(int)
    for name, body, line in split_functions(src):
        # inline-пары вида DestroyEffect(AddSpecialEffect(...)) считаем сбалансированными
        inline = len(re.findall(r'DestroyEffect\s*\(\s*AddSpecialEffect(Target)?\s*\(', body))
        stats['inline create+destroy'] += inline
        body_wo_inline = re.sub(r'DestroyEffect\s*\(\s*AddSpecialEffect(Target)?\s*\(', 'DESTROY(', body)
        body = body_wo_inline
        for mk, rel in PAIRS:
            made = len(re.findall(r'\b%s\s*\(' % mk, body))
            freed = len(re.findall(r'\b%s\s*\(' % rel, body))
            if made or freed:
                stats[mk] += made
                stats[rel] += freed
            # находка, только если созданий больше, чем освобождений
            if made > freed:
                findings.append((line, name, mk, rel, made, freed))
        # ранние return после создания handle
        creates = [m.start() for m in re.finditer(r'\b(CreateTimer|CreateGroup|AddSpecialEffect|CreateTextTag)\s*\(', body)]
        returns = [m.start() for m in re.finditer(r'\breturn\b', body)]
        for r in returns:
            if any(r > c for c in creates):
                findings.append((line, name, 'early-return', 'после создания handle', r, 0))
                break
    return findings, stats


# Известные намеренные случаи: для них дисбаланс внутри функции ожидаем.
JUSTIFIED = {
    ('TV3_IceSlow', 'CreateUnit'): 'dummy удаляется UnitApplyTimedLife(BTLF), RemoveUnit не нужен',
    ('TV_FireGrenadeStartRaw', 'CreateTimer'): 'таймер уничтожается в TV3_FireFieldTick',
    ('TV3_PoisonApply', 'CreateTimer'): 'таймер уничтожается в TV3_PoisonClear',
    ('TV3_PoisonApply', 'CreateTextTag'): 'текстаг уничтожается в TV3_PoisonClear',
    ('TV3_PoisonApply', 'AddSpecialEffectTarget'): 'эффект уничтожается в TV3_PoisonClear',
    ('TV_FireGrenadeStartRaw', 'AddSpecialEffect'): 'пять эффектов сохраняются и уничтожаются в TV3_FireFieldTick',
    ('TV_FireGrenadeStartRaw', 'AddSpecialEffectTarget'): 'эффект сохраняется и уничтожается в TV3_FireFieldTick',
}


def main(paths):
    rc = 0
    for p in paths:
        findings, stats = analyze(p)
        print('== %s' % p)
        print('   итого по файлу: ' + ', '.join('%s=%d' % (k, v) for k, v in sorted(stats.items())))
        print('   (пары create/destroy сопоставляются по файлу; освобождение может быть в другой функции)')
        actionable = []
        for line, fn, mk, rel, made, freed in findings:
            if mk == 'early-return':
                actionable.append('   РИСК строка ~%d, %s: возврат %s' % (line, fn, rel))
                continue
            note = JUSTIFIED.get((fn, mk))
            if note:
                print('   ок    строка ~%d, %s: %s — %s' % (line, fn, mk, note))
            else:
                actionable.append('   РАЗБОР строка ~%d, %s: %s=%d, %s=%d' % (line, fn, mk, made, rel, freed))
        if stats.get('CreateUnit', 0) > stats.get('RemoveUnit', 0):
            removed_by_life = len(re.findall(r'UnitApplyTimedLife\s*\(', '\n'.join(b for _, b, _ in split_functions(
                open(p, encoding='utf8', errors='replace').read()))))
            if stats.get('CreateUnit', 0) - stats.get('RemoveUnit', 0) > removed_by_life:
                actionable.append('   НЕПАРНО в файле: CreateUnit=%d без RemoveUnit и без TimedLife' %
                                  stats.get('CreateUnit', 0))
        if actionable:
            print('\n'.join(actionable))
            rc = 1
        else:
            print('   все дисбалансы объяснены, непокрытых пар нет')
        print()
    return rc


if __name__ == '__main__':
    files = sys.argv[1:] or ['w123/torvin_w123.j']
    sys.exit(main(files))
