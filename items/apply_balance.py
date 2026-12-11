"""Применение нового баланса рецептов к v1.7.

Что делает:
  1. w3a: создаёт способности по спецификации предмета (одна на стат).
  2. w3t: у результатов рецептов — новые iabi, цены, уники.
         у новых предметов (I02Y) — копия шаблона.
  3. wts: новые строки имён/описаний + правка названий существующих.
  4. w3u: пересборка usei у лавок (рецепт ставится в лавку результата).
  5. war3map.j: новые пары компонентов в ITM_Recipes.
"""
import sys, os, json, struct, re
import hashlib, tempfile, shutil
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))   # mpq.py рядом или на уровень выше
import balance as B
from mpq import MpqWriter, MpqReader

DEFAULT_SRC = B.BASE_MAP or os.environ.get('ITEMS_BASE_MAP', '/home/user/Castle Defense v 1.7.w3x')
DEFAULT_OUT = B.OUT_MAP or os.environ.get('ITEMS_OUT_MAP', os.path.join(HERE, 'v17_balanced.w3x'))

# Ожидаемый SHA-256 базы (переопределяется переменной окружения ITEMS_EXPECT_SHA).
EXPECT_SHA = os.environ.get('ITEMS_EXPECT_SHA',
                            '3329dc37a8ae3a9cbb3810241411db9e5e8eab0fb09a63e02f4f1b68a4ae7b14')


def _sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def _same_file(a, b):
    """True, если пути указывают на один и тот же файл (включая symlink/hardlink)."""
    try:
        if os.path.exists(a) and os.path.exists(b):
            return os.path.samefile(a, b)
    except OSError:
        pass
    return os.path.realpath(a) == os.path.realpath(b)


def check_safe_paths(src, out, expect_sha=None):
    """Fail-fast: вход существует, выход не совпадает со входом, SHA базы совпадает.

    Ничего не пишет. Бросает SystemExit с понятным сообщением.
    """
    if not os.path.isfile(src):
        raise SystemExit('ОШИБКА: исходная карта не найдена: %s' % src)
    if _same_file(src, out):
        raise SystemExit(
            'ОШИБКА: вход и выход указывают на один файл (%s). '
            'Сборщик не должен перезаписывать оригинал.' % os.path.realpath(src))
    if expect_sha:
        got = _sha256(src)
        if got != expect_sha:
            raise SystemExit(
                'ОШИБКА: SHA-256 базы не совпадает.\n'
                '  ожидалось: %s\n  получено:  %s\n'
                'Если база намеренно другая, задайте ITEMS_EXPECT_SHA=%s'
                % (expect_sha, got, got))


def atomic_write(path, data):
    """Атомарная запись: временный файл в том же каталоге + os.replace."""
    d = os.path.dirname(os.path.abspath(path)) or '.'
    fd, tmp = tempfile.mkstemp(dir=d, prefix='.build-', suffix='.w3x')
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(data)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise



def build(src=None, out=None, expect_sha=None, verbose=True):
    """Собрать карту. Возвращает (путь, размер). Побочных действий при импорте нет."""
    src = src or B.BASE_MAP or os.environ.get('ITEMS_BASE_MAP', DEFAULT_SRC)
    out = out or B.OUT_MAP or os.environ.get('ITEMS_OUT_MAP', DEFAULT_OUT)
    if expect_sha is None:
        expect_sha = os.environ.get('ITEMS_EXPECT_SHA', EXPECT_SHA)
    check_safe_paths(src, out, expect_sha)

    return _build_impl(src, out, verbose)


def _build_impl(SRC, OUT, verbose):

    with open(SRC, 'rb') as _f:
        _a_raw = _f.read()
    _a_off = 512 if _a_raw[:4] == b'HM3W' else 0
    a = MpqReader(_a_raw[_a_off:])
    RAW = {}
    for n in ['war3map.w3t', 'war3map.w3u', 'war3map.w3a', 'war3map.wts', 'war3map.w3i',
              'war3map.wtg', 'war3map.wct', 'war3map.j']:
        RAW[n] = a.read(n)

    WTS = RAW['war3map.wts'].decode('utf-8', errors='surrogateescape')
    STR = {}
    for m in re.finditer(r'STRING (\d+)\r\n(?:[^\r\n]*\r\n)?\{\r\n(.*?)\r\n\}', WTS, re.S):
        STR[int(m.group(1))] = m.group(2)

    ITEMS = B.ITEMS
    ABILITIES = B.ABS


    # ---------- таблицы ----------
    def parse_table(data, levels=False):
        pos = 4
        recs = []
        for ti in range(2):
            cnt = struct.unpack_from('<i', data, pos)[0]; pos += 4
            for _ in range(cnt):
                start = pos
                base = data[pos:pos + 4].decode('latin1')
                new = data[pos + 4:pos + 8].decode('latin1')
                n = struct.unpack_from('<i', data, pos + 8)[0]; pos += 12
                mods = []
                for _ in range(n):
                    fstart = pos
                    field = data[pos:pos + 4].decode('latin1')
                    kind = struct.unpack_from('<i', data, pos + 4)[0]; pos += 8
                    lvl = ptr = 0
                    if levels:
                        lvl = struct.unpack_from('<i', data, pos)[0]
                        ptr = struct.unpack_from('<i', data, pos + 4)[0]
                        pos += 8
                    vstart = pos
                    if kind == 3:
                        e = data.index(b'\0', pos)
                        value = data[pos:e].decode('latin1'); pos = e + 1
                    elif kind == 0:
                        value = struct.unpack_from('<i', data, pos)[0]; pos += 4
                    else:
                        value = struct.unpack_from('<f', data, pos)[0]; pos += 4
                    pos += 4
                    mods.append(dict(field=field, kind=kind, lvl=lvl, ptr=ptr,
                                     value=value, vstart=vstart, vend=pos,
                                     raw=data[vstart:pos]))
                recs.append(dict(table=ti, base=base, new=new, start=start, end=pos,
                                 mods=mods, by={m['field']: m for m in mods}))
        assert pos == len(data)
        return recs


    def build_table(header, recs):
        out = bytearray(header[:4])
        recs = list(recs)
        for ti in range(2):
            part = [r for r in recs if r['table'] == ti]
            out += struct.pack('<i', len(part))
            for r in part:
                body = bytearray()
                body += r['base'].encode('latin1')
                body += r['new'].encode('latin1')
                body += struct.pack('<i', len(r['mods']))
                for m in r['mods']:
                    body += m['field'].encode('latin1')
                    body += struct.pack('<i', m['kind'])
                    if r.get('_levels'):
                        body += struct.pack('<ii', m['lvl'], m['ptr'])
                    if m['kind'] == 3:
                        body += str(m['value']).encode('latin1') + b'\0'
                    elif m['kind'] == 0:
                        body += struct.pack('<i', int(m['value']))
                    else:
                        body += struct.pack('<f', float(m['value']))
                    body += b'\0\0\0\0'
                out += body
        return bytes(out)


    def set_mod(rec, field, value, kind=None):
        """Изменить/добавить модификатор записи."""
        if field in rec['by']:
            m = rec['by'][field]
            if kind is not None:
                m['kind'] = kind
                m['value'] = value
            else:
                if m['kind'] == 0:
                    m['value'] = int(value)
                elif m['kind'] == 3:
                    m['value'] = str(value)
                else:
                    m['value'] = float(value)
        else:
            k = kind if kind is not None else (3 if isinstance(value, str) else 0)
            m = dict(field=field, kind=k, lvl=0, ptr=0, value=value, vstart=0, vend=0, raw=b'')
            rec['mods'].append(m)
            rec['by'][field] = m


    # ---------- проектирование способностей ----------
    def pick_ability(stat, value):
        """Подобрать способность, дающую ровно/ближайшее значение."""
        pool = B.BY_STAT.get(stat, [])
        if not pool:
            return None
        exact = [ab for v, ab in pool if v == value]
        if exact:
            return exact[0]
        # иначе — комбинация невозможна, берём ближайшее сверху, потом снизу
        up = [(v, ab) for v, ab in pool if v > value]
        if up:
            return up[0][1]
        return pool[-1][1]


    # Пустышки-компоненты ДОЛЖНЫ быть известны расчёту статов заранее:
    # они входят в рецепты R032/R033, и их статы участвуют в сумме результата.
    B.SPEC_OVERRIDE = {
        'I03B': {'HP': 50, 'реген': 1},
        'I03C': {'AS': 5, 'урон': 2},
    }

    # Спецификация предметов: id -> {stat: значение}, с рекурсией по графу
    SPEC = {}
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        SPEC[res] = B.result_stats(rid)
    # сами пустышки тоже получают статы в спецификации
    for _k, _v in B.SPEC_OVERRIDE.items():
        SPEC[_k] = dict(_v)

    # какие способности нужны: (stat, value) -> id
    needed = {}
    for item, stats in SPEC.items():
        for stat, val in stats.items():
            if val:
                needed.setdefault((stat, val), None)

    # назначим ID
    NEW_AB = {}
    used = set(ABILITIES)
    counter = 1
    for (stat, val) in sorted(needed):
        ab = pick_ability(stat, val)
        if ab and B.AB_VALUE.get(ab, (None, None))[1] == val:
            NEW_AB[(stat, val)] = ab
        else:
            while True:
                cand = 'AZ%02X' % counter
                counter += 1
                if cand not in used:
                    break
            NEW_AB[(stat, val)] = cand
            used.add(cand)

    print('новых способностей потребуется:', sum(1 for v in NEW_AB.values() if v.startswith('AZ')))
    print('переиспользуем существующих:', sum(1 for v in NEW_AB.values() if not v.startswith('AZ')))

    # ---------- w3a: создаём новые способности ----------
    W3A = RAW['war3map.w3a']
    abs_recs = parse_table(W3A, levels=True)
    for r in abs_recs:
        r['_levels'] = True
    src = {r['new']: r for r in abs_recs}

    # шаблон — существующая простая способность на нужной базе
    TEMPLATE = {
        'урон': 'A01V', 'броня': 'A01X', 'HP': 'A01Y', 'сила': 'A023', 'инт': 'A03W',
        'ловк': 'A03S', 'скор': 'A01W', 'AS': 'A020', 'MR': 'A03Y', 'реген': 'A03T',
        'регманы': 'A02B',
    }
    FIELD = {'урон': 'Iatt', 'броня': 'Idef', 'HP': 'Ilif', 'сила': 'Istr', 'инт': 'Iint',
             'ловк': 'Iagi', 'скор': 'Imvb', 'AS': 'Isx1', 'MR': 'isr2', 'реген': 'Ihpr',
             'регманы': 'Imrp'}


    def clone_ability(template_id, new_id, stat, value, display_name='Свойства предмета'):
        import copy
        t = copy.deepcopy(src[template_id])
        t['new'] = new_id
        t['_levels'] = True
        fld = FIELD[stat]
        # AS/MR хранятся в w3a как ДОЛИ (5% = 0.05), в проекте — целые проценты
        stored = float(value) / 100.0 if stat in ('AS', 'MR') else value
        if fld in t['by']:
            m = t['by'][fld]
            m['value'] = float(stored) if m['kind'] in (1, 2) else stored
        else:
            set_mod(t, fld, stored, 1 if stat in ('AS', 'MR') else 0)
        # имя способности — одинаковое для всех
        set_mod(t, 'anam', 'TRIGSTR_PLACEHOLDER')
        return t


    added = []
    for (stat, val), ab in sorted(NEW_AB.items()):
        if ab.startswith('AZ'):
            tpl = TEMPLATE[stat]
            added.append(clone_ability(tpl, ab, stat, val))
    abs_recs.extend(added)
    print('w3a: добавлено', len(added))

    # ---------- w3t: способности, цены, уники ----------
    W3T = RAW['war3map.w3t']
    it_recs = parse_table(W3T, levels=False)
    itm = {r['new']: r for r in it_recs}

    # 1. шаблон для I02Y (Линза пробойника) — копия I024 Зазубренный клинок
    if 'I02Y' not in itm:
        import copy
        t = copy.deepcopy(itm['I024'])
        t['new'] = 'I02Y'
        t['_levels'] = False
        it_recs.append(t)
        itm['I02Y'] = t
        print('w3t: создан I02Y из шаблона I024')

    for item, stats in SPEC.items():
        if item not in itm:
            print('  !! нет предмета', item)
            continue
        r = itm[item]
        abis = [NEW_AB[(st, v)] for st, v in sorted(stats.items()) if v]
        set_mod(r, 'iabi', ','.join(abis))
        set_mod(r, 'icid', abis[0] if abis else '')

    # 2. цены результатов
    result_of = {v[0]: k for k, v in B.RECIPES.items()}
    level = {}
    def lvl(i, seen=()):
        if i in level:
            return level[i]
        if i not in result_of or i in seen:
            level[i] = 0
            return 0
        level[i] = 1 + max(lvl(c, seen + (i,)) for c in B.RECIPES[result_of[i]][1])
        return level[i]

    # Цены: считаем РЕКУРСИВНО от обновлённых компонентов.
    # base — себестоимость из фактических (рекурсивных) цен компонентов.
    # Округление свитка: до 50 вверх на ровно половине (mathematical half-up,
    # НЕ встроенный round() — он округляет к чётному: round(2.5)==2).
    RECIPE_COST = {}
    PRICE_NEW = {}
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        L = B.depth_level(rid)
        base = sum(B.price_of_item(c) for c in comps)
        k = {1: 0.25, 2: 0.15, 3: 0.10}[L]
        rc = B.round_half_up(base * k / 50.0) * 50
        RECIPE_COST[rid] = rc
        PRICE_NEW[res] = base + rc
        set_mod(itm[rid], 'igol', rc)
        set_mod(itm[res], 'igol', base + rc)

    RAW['war3map.w3t'] = build_table(W3T, it_recs)

    # ---------- wts: строки имён и описаний ----------
    import texts as TX

    existing = {int(x) for x in re.findall(r'STRING (\d+)', WTS)}
    next_id = [max(existing) + 1]


    def add_string(text):
        """Добавить строку в wts, вернуть TRIGSTR_N."""
        n = next_id[0]
        next_id[0] += 1
        return n, 'STRING %d\r\n{\r\n%s\r\n}\r\n\r\n' % (n, text)


    wts_add = []
    item_str = {}          # item -> (unam_id, ides_id)
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        nm = B.name_of(res)
        tier = TX.tier_of(rid)
        title = '%s[%s]|r %s' % (TX.COLOR[tier], TX.TIER_WORD[tier], nm)
        desc = TX.describe(rid)
        n_name, s_name = add_string(title)
        n_desc, s_desc = add_string(desc)
        wts_add.append(s_name)
        wts_add.append(s_desc)
        item_str[res] = (n_name, n_desc)
        set_mod(itm[res], 'unam', 'TRIGSTR_%d' % n_name)
        set_mod(itm[res], 'ides', 'TRIGSTR_%d' % n_desc)
        # utip/utub тоже из модели: в игре показывается именно utub
        n_tip, s_tip = add_string(TX.tooltip_name(rid))
        n_body, s_body = add_string(TX.tooltip_body(rid))
        wts_add.append(s_tip); wts_add.append(s_body)
        set_mod(itm[res], 'utip', 'TRIGSTR_%d' % n_tip)
        set_mod(itm[res], 'utub', 'TRIGSTR_%d' % n_body)

    # свитки рецептов: старые тексты содержат устаревшие цены
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        if rid not in itm:
            continue
        n_name, s_name = add_string('%s[Свиток]|r %s' % (TX.COLOR[TX.tier_of(rid)],
                                                         B.name_of(rid)))
        n_desc, s_desc = add_string(TX.describe_scroll(rid))
        wts_add.append(s_name); wts_add.append(s_desc)
        set_mod(itm[rid], 'unam', 'TRIGSTR_%d' % n_name)
        set_mod(itm[rid], 'ides', 'TRIGSTR_%d' % n_desc)
        set_mod(itm[rid], 'utip', 'TRIGSTR_%d' % n_name)
        set_mod(itm[rid], 'utub', 'TRIGSTR_%d' % n_desc)

    # описания обычных компонентов — тоже единый формат
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        for c in comps:
            if c in item_str:
                continue
            n_name, s_name = add_string('%s[%s]|r %s' % (
                TX.COLOR[TX.tier_of(rid)], TX.TIER_WORD[TX.tier_of(rid)], B.name_of(c)))
            n_desc, s_desc = add_string(TX.describe_component(c))
            wts_add.append(s_name)
            wts_add.append(s_desc)
            item_str[c] = (n_name, n_desc)
            set_mod(itm[c], 'unam', 'TRIGSTR_%d' % n_name)
            set_mod(itm[c], 'ides', 'TRIGSTR_%d' % n_desc)

    # имена новых способностей
    for (stat, val), ab in sorted(NEW_AB.items()):
        if not ab.startswith('AZ'):
            continue
        n, s = add_string('Свойства предмета')
        wts_add.append(s)
        rec = next(r for r in abs_recs if r['new'] == ab)
        set_mod(rec, 'anam', 'TRIGSTR_%d' % n)

    if wts_add:
        WTS = WTS.rstrip() + '\r\n\r\n' + ''.join(wts_add)
        RAW['war3map.wts'] = WTS.encode('utf-8', errors='surrogateescape')
        print('wts: добавлено строк', len(wts_add))
    RAW['war3map.w3t'] = build_table(W3T, it_recs)
    RAW['war3map.w3a'] = build_table(W3A, abs_recs)

    # ---------- w3u: лавки ----------
    W3U = RAW['war3map.w3u']
    un_recs = parse_table(W3U, levels=False)
    un = {r['new']: r for r in un_recs}

    # лавка рецепта = лавка, где сейчас лежит рецепт (сохраняем структуру)
    old_rec = B._load('recipes.json')
    old_shops = B._load('shops.json')

    # новая раскладка: рецепт остаётся в той же лавке
    shopmap = {}
    for shop, lst in old_shops.items():
        for x in lst:
            shopmap.setdefault(x, shop)

    # рецепты, которых не было в лавках — в лавку по уровню результата
    FALLBACK = {1: 'n00C', 2: 'n00D', 3: 'n00E'}

    for rid in B.RECIPES:
        if rid not in shopmap:
            res = B.RECIPES[rid][0]
            shopmap[rid] = FALLBACK.get(lvl(res), 'n00C')

    # пересобираем usei
    new_items = {shop: [] for shop in old_shops}
    for rid in sorted(B.RECIPES):
        new_items[shopmap[rid]].append(rid)

    # сохраняем не-рецептовые позиции (зелья, компоненты) на местах
    for shop, lst in old_shops.items():
        kept = [x for x in lst if not x.startswith('R')]
        new_items[shop] = kept + new_items[shop]

    for shop, lst in new_items.items():
        if shop in un:
            set_mod(un[shop], 'usei', ','.join(lst))

    RAW['war3map.w3u'] = build_table(W3U, un_recs)

    # ---------- war3map.j: пары компонентов ----------
    J = RAW['war3map.j'].decode('utf-8', errors='surrogateescape')
    for rid, (res, comps, bonus, eff) in B.RECIPES.items():
        for idx, comp in enumerate(comps, start=1):
            pat = re.compile(r"call SaveInteger\(udg_ITM_Recipes, '%s', %d, '[^']+'\)" % (rid, idx))
            new_line = "call SaveInteger(udg_ITM_Recipes, '%s', %d, '%s')" % (rid, idx, comp)
            if pat.search(J):
                J = pat.sub(new_line, J, count=1)
            else:
                # вставить после строки с индексом 0
                anchor = re.compile(r"(call SaveInteger\(udg_ITM_Recipes, '%s', 0, '[^']+'\)\r\n)" % rid)
                assert anchor.search(J), (rid, idx)
                J = anchor.sub(lambda m: m.group(1) + new_line + '\r\n', J, count=1)
        # если у рецепта было больше компонентов — лишние убрать
        all_idx = [int(x) for x in re.findall(r"SaveInteger\(udg_ITM_Recipes, '%s', (\d+)," % rid, J)]
        for extra in set(all_idx) - {0, 1, 2}:
            J = re.sub(r"[ \t]*call SaveInteger\(udg_ITM_Recipes, '%s', %d, '[^']+'\)\r\n" % (rid, extra), '', J)
        # и результат
        J = re.sub(r"call SaveInteger\(udg_ITM_Recipes, '%s', 0, '[^']+'\)" % rid,
                   "call SaveInteger(udg_ITM_Recipes, '%s', 0, '%s')" % (rid, res), J, count=1)

    RAW['war3map.j'] = J.encode('utf-8', errors='surrogateescape')

    # ---------- сохранение промежуточного результата ----------
    with open(os.path.join(B.DATA, 'apply-meta.json'), 'w', encoding='utf-8') as f:
        json.dump({'NEW_AB': {'%s|%s' % k: v for k, v in NEW_AB.items()},
                   'SPEC': SPEC, 'RECIPE_COST': RECIPE_COST,
                   'SHOPS': new_items}, f, ensure_ascii=False, indent=1)

    w = MpqWriter()
    for n, d in RAW.items():
        w.add(n, d)
    # остальные файлы карты — по именам (в карте есть listfile)
    names = [x for x in a.read('(listfile)').decode('latin1').split('\r\n') if x]
    # сам (listfile) в списке отсутствует — добавляем, иначе он не попадёт в хеш-таблицу
    lf_text = '\r\n'.join(names) + '\r\n'
    if '(listfile)' not in RAW:
        w.add('(listfile)', lf_text.encode('latin1'))
    print('файлов в карте:', len(names))
    with open(SRC, 'rb') as _f:
        RAWR = _f.read()
    src = MpqReader(RAWR)
    cnt=0; raw_copy=0; skipped=[]
    for name in names:
        if name in RAW:
            continue
        try:
            d = src.read(name)
            if d is None:
                raise RuntimeError('нет данных')
            w.add(name, d); cnt+=1
        except Exception:
            # экзотическое сжатие (PKWARE) — копируем блок байт-в-байт с флагами
            e = src._find(name)
            off, cs, fs, fl = src.block_entries[e[4]]
            w.add_raw(name, RAWR[off:off+cs], fs, fl)
            raw_copy+=1
            skipped.append(name)
    print('скопировано как есть:', cnt, '| сырыми блоками:', raw_copy)
    out = w.build()
    atomic_write(OUT, out)
    print('собрано:', OUT, len(out))
    return OUT, len(out)



if __name__ == '__main__':
    build()
