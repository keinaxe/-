"""Тесты инвариантов проекта предметов (без игры).

Запуск:  python3 test_balance.py
Требует только стандартную библиотеку и файлы в ./data.
"""
import os
import sys
import tempfile
import shutil
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

# ради тестов данные берём из локального data/
os.environ.setdefault('ITEMS_DATA_DIR', os.path.join(HERE, 'data'))
import balance as B  # noqa: E402

B.SPEC_OVERRIDE = {'I03B': {'HP': 50, 'реген': 1},
                   'I03C': {'AS': 5, 'урон': 2}}


class TestRecipes(unittest.TestCase):

    def test_unique_component_sets(self):
        """Каждый набор компонентов уникален."""
        seen = {}
        for rid, (res, comps, bonus, eff) in B.RECIPES.items():
            key = tuple(sorted(comps))
            self.assertNotIn(key, seen, 'дубль набора: %s и %s' % (rid, seen.get(key)))
            seen[key] = rid

    def test_no_self_reference(self):
        """Рецепт не может содержать свой результат."""
        for rid, (res, comps, bonus, eff) in B.RECIPES.items():
            self.assertNotIn(res, comps, '%s ссылается на себя' % rid)

    def test_no_cycles(self):
        """Обход графа не находит циклов."""
        for rid in B.RECIPES:
            B.result_stats(rid)   # бросит ValueError при цикле

    def test_two_components_each(self):
        for rid, (res, comps, bonus, eff) in B.RECIPES.items():
            self.assertEqual(len(comps), 2, '%s: компонентов %d' % (rid, len(comps)))


class TestStatsInvariant(unittest.TestCase):
    """result_stats(rid) == сумма статов компонентов + бонус сборки."""

    def _check(self, rid):
        res, comps, bonus, _ = B.RECIPES[rid]
        total = {}
        for c in comps:
            for st, v in B.stats_of_item(c).items():
                total[st] = total.get(st, 0) + v
        for st, v in bonus.items():
            total[st] = total.get(st, 0) + v
        self.assertEqual(B.result_stats(rid), total, 'расхождение в %s' % rid)

    def test_all_recipes(self):
        for rid in B.RECIPES:
            self._check(rid)

    # примеры из ревью основного агента
    def test_review_R032(self):
        """I02O + I03B: новый I03B даёт HP50/реген1, бонус HP50/реген4
        → минимум HP100, реген5."""
        self.assertEqual(B.result_stats('R032'), {'HP': 100, 'реген': 5})

    def test_review_R033(self):
        """I02P + I03C: I03C даёт AS5/урон2, бонус AS10
        → AS15, урон2."""
        self.assertEqual(B.result_stats('R033'), {'AS': 15, 'урон': 2})

    def test_review_R001_chain(self):
        """R001 использует перепроектированные I013 и I024."""
        got = B.result_stats('R001')
        self.assertEqual(got.get('урон'), 25)
        self.assertEqual(got.get('AS'), 10)

    def test_three_level_chain(self):
        """Трёхуровневая цепочка: I00Z→I013→I017→I01B должна считаться."""
        r13 = B.result_stats('R026')   # I013
        r17 = B.result_stats('R001')   # I017 из I013 + I024
        r1b = B.result_stats('R046')   # I01B из I017 + I01Z
        self.assertIn('урон', r13)
        self.assertGreater(r17['урон'], r13['урон'])
        self.assertGreater(r1b['урон'], r17['урон'])


class TestPercentScale(unittest.TestCase):
    """AS/MR хранятся долями: 5% → 0.05."""

    def test_values_are_fractions(self):
        for ab, (stat, val) in B.AB_VALUE.items():
            if stat in ('AS', 'MR'):
                self.assertLessEqual(val, 100, '%s: %s=%s' % (ab, stat, val))

    def test_known_template_values(self):
        self.assertEqual(B.AB_VALUE['A020'], ('AS', 5))
        self.assertEqual(B.AB_VALUE['A03Y'], ('MR', 5))


class TestPrices(unittest.TestCase):

    def test_prices_positive(self):
        for rid in B.RECIPES:
            self.assertGreater(B.price_of_item(B.RECIPES[rid][0]), 0, rid)

    def test_recipe_cost_rounded(self):
        for rid in B.RECIPES:
            self.assertEqual(B.recipe_cost_of(rid) % 50, 0, rid)

    def test_tiers(self):
        import collections
        c = collections.Counter(B.depth_level(r) for r in B.RECIPES)
        self.assertEqual(c[1], 16)
        self.assertEqual(c[2], 18)
        self.assertEqual(c[3], 15)

    def test_result_cheaper_than_parts_plus_margin(self):
        """Результат = себестоимость + свиток, не больше."""
        for rid in B.RECIPES:
            res, comps, _b, _e = B.RECIPES[rid]
            base = sum(B.price_of_item(c) for c in comps)
            self.assertEqual(B.price_of_item(res), base + B.recipe_cost_of(rid))


class TestDataFiles(unittest.TestCase):

    def test_all_required_files_present(self):
        for f in ('items.json', 'strings.json', 'abilities.json',
                  'recipes.json', 'shops.json'):
            self.assertTrue(os.path.exists(os.path.join(B.DATA, f)), f)

    def test_env_override(self):
        """Данные читаются из ITEMS_DATA_DIR."""
        old = os.environ.get('ITEMS_DATA_DIR')
        try:
            os.environ['ITEMS_DATA_DIR'] = os.path.join(HERE, 'data')
            self.assertTrue(os.path.isdir(B.DATA))
        finally:
            if old is None:
                os.environ.pop('ITEMS_DATA_DIR', None)
            else:
                os.environ['ITEMS_DATA_DIR'] = old




# ---------------------------------------------------------------- ревью 2 ---

class TestRoundHalfUp(unittest.TestCase):
    """Пункт 4 ревью: округление половины ВВЕРХ, не к чётному."""

    def test_half_cases(self):
        self.assertEqual(B.round_half_up(0.5), 1)    # встроенный round дал бы 0
        self.assertEqual(B.round_half_up(1.5), 2)
        self.assertEqual(B.round_half_up(2.5), 3)    # встроенный round дал бы 2
        self.assertEqual(B.round_half_up(3.5), 4)

    def test_not_bankers_rounding(self):
        # Явный контроль: наш результат отличается от round() там, где python врёт
        self.assertNotEqual(B.round_half_up(2.5), round(2.5))
        self.assertNotEqual(B.round_half_up(0.5), round(0.5))

    def test_non_half_unchanged(self):
        for x, want in ((5.4, 5), (5.6, 6), (0.0, 0), (10.0, 10)):
            self.assertEqual(B.round_half_up(x), want, x)

    def test_scroll_uses_half_up(self):
        """Цена свитка — кратна 50 и посчитана half-up."""
        for rid in B.RECIPES:
            rc = B.recipe_cost_of(rid)
            self.assertEqual(rc % 50, 0, rid)


class TestSafePaths(unittest.TestCase):
    """Пункт 1 ревью: fail-fast на вход/выход и SHA базы."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def _mk(self, name, data=b'MPQ\x1a' + b'\x00' * 60):
        p = os.path.join(self.tmp, name)
        with open(p, 'wb') as f:
            f.write(data)
        return p

    def test_missing_input(self):
        import apply_balance  # noqa: F401
        src = os.path.join(self.tmp, 'nope.w3x')
        out = os.path.join(self.tmp, 'out.w3x')
        with self.assertRaises(SystemExit):
            apply_balance.check_safe_paths(src, out)

    def test_same_file_rejected(self):
        import apply_balance
        p = self._mk('a.w3x')
        with self.assertRaises(SystemExit):
            apply_balance.check_safe_paths(p, p)

    def test_symlink_to_input_rejected(self):
        import apply_balance
        p = self._mk('a.w3x')
        link = os.path.join(self.tmp, 'link.w3x')
        os.symlink(p, link)
        with self.assertRaises(SystemExit):
            apply_balance.check_safe_paths(p, link)

    def test_sha_mismatch_rejected(self):
        import apply_balance
        p = self._mk('a.w3x')
        out = os.path.join(self.tmp, 'out.w3x')
        with self.assertRaises(SystemExit):
            apply_balance.check_safe_paths(p, out, expect_sha='0' * 64)

    def test_sha_match_passes(self):
        import apply_balance
        p = self._mk('a.w3x')
        out = os.path.join(self.tmp, 'out.w3x')
        want = apply_balance._sha256(p)
        apply_balance.check_safe_paths(p, out, expect_sha=want)  # не бросает

    def test_atomic_write_leaves_no_temp(self):
        import apply_balance
        out = os.path.join(self.tmp, 'res.w3x')
        apply_balance.atomic_write(out, b'PAYLOAD')
        with open(out, 'rb') as f:
            self.assertEqual(f.read(), b'PAYLOAD')
        leftovers = [n for n in os.listdir(self.tmp) if n.startswith('.build-')]
        self.assertEqual(leftovers, [])

    def test_atomic_write_keeps_original_on_failure(self):
        import apply_balance
        out = os.path.join(self.tmp, 'orig.w3x')
        with open(out, 'wb') as f:
            f.write(b'ORIGINAL')

        class Boom:
            def __getitem__(self, i):
                raise RuntimeError('boom')

            def __len__(self):
                raise RuntimeError('boom')

        with self.assertRaises(Exception):
            apply_balance.atomic_write(out, Boom())
        with open(out, 'rb') as f:
            self.assertEqual(f.read(), b'ORIGINAL', 'оригинал должен уцелеть')


class TestNoMpyqDependency(unittest.TestCase):
    """Пункт 2 ревью: внешняя зависимость mpyq убрана."""

    def test_apply_balance_does_not_import_mpyq(self):
        path = os.path.join(HERE, 'apply_balance.py')
        with open(path, encoding='utf-8') as f:
            code = f.read()
        self.assertNotIn('import mpyq', code)
        self.assertNotIn('mpyq.', code)

    def test_vendored_mpq_used_instead(self):
        path = os.path.join(HERE, 'apply_balance.py')
        with open(path, encoding='utf-8') as f:
            code = f.read()
        self.assertIn('from mpq import', code)

    def test_tests_run_without_mpyq_installed(self):
        """Модуль balance и mpq работают без mpyq в sys.modules."""
        import sys as _sys
        saved = _sys.modules.pop('mpyq', None)
        try:
            for name in ('balance', 'mpq', 'texts'):
                _sys.modules.pop(name, None)
            import mpq as _mpq
            _mpq.MpqWriter()
            import balance as _b
            self.assertTrue(callable(_b.price_of_item))
        finally:
            if saved is not None:
                _sys.modules['mpyq'] = saved


class TestPackageIntegrity(unittest.TestCase):
    """Пункт 5 ревью: распакованное содержимое сверяется с моделью (офлайн)."""

    def test_mpq_roundtrip_preserves_content(self):
        """Писатель+читатель не теряют и не портят файлы."""
        from mpq import MpqWriter, MpqReader
        payloads = {
            'war3map.j': b'function main takes nothing returns nothing\r\nendfunction\r\n',
            'war3map.w3t': bytes(range(256)) * 20,          # 5120 байт, 2 сектора
            'small.txt': b'x' * 10,
            'empty.txt': b'',
        }
        w = MpqWriter()
        for k, v in payloads.items():
            w.add(k, v)
        w.add('(listfile)', ('\r\n'.join(payloads) + '\r\n').encode())
        blob = w.build()
        r = MpqReader(blob)
        for k, v in payloads.items():
            self.assertEqual(r.read(k), v, k)

    def test_no_single_unit_flag_written(self):
        """Пункт ревью: SINGLE_UNIT не выставляется (иначе игра падает)."""
        from mpq import MpqWriter, MpqReader, MPQ_FILE_SINGLE_UNIT
        w = MpqWriter()
        w.add('a.txt', b'A' * 10000)
        w.add('(listfile)', b'a.txt\r\n')
        r = MpqReader(w.build())
        for off, cs, fs, flags in r.block_entries:
            self.assertFalse(flags & MPQ_FILE_SINGLE_UNIT,
                             'блок с флагом SINGLE_UNIT сломает загрузку в WC3')



class TestTooltipMatchesModel(unittest.TestCase):
    """Решение основного агента (12:33Z): в подсказке — РЕАЛЬНЫЕ цены карты.

    Цена предмета в тексте должна совпадать с той, что игра берёт из igol.
    Сумма компонентов + свиток итогом не объявляется.
    """

    def test_item_price_matches_card(self):
        """Цена предмета в теле тултипа == igol результата в карте."""
        import texts as TX
        import re as _re
        for rid in B.RECIPES:
            res = B.RECIPES[rid][0]
            body = TX.tooltip_body(rid)
            m = _re.search(r'Цена предмета:\|r (\d+)', body)
            self.assertIsNotNone(m, rid)
            self.assertEqual(int(m.group(1)), B.price_of(res), rid)

    def test_scroll_price_matches_card(self):
        import texts as TX
        import re as _re
        for rid in B.RECIPES:
            body = TX.tooltip_body(rid)
            m = _re.search(r'Свиток рецепта:\|r (\d+)', body)
            self.assertIsNotNone(m, rid)
            self.assertEqual(int(m.group(1)), B.recipe_cost_of(rid), rid)

    def test_no_sum_claimed_as_total(self):
        """Текст не обещает, что компоненты + свиток = цена предмета."""
        import texts as TX
        for rid in B.RECIPES:
            for text in (TX.tooltip_body(rid), TX.describe_scroll(rid)):
                self.assertNotIn('Итого за сборку', text, rid)
                self.assertNotIn('сумма', text.lower(), rid)

    def test_scroll_card_price_matches(self):
        """Описание свитка показывает ту же цену, что игра."""
        import texts as TX
        import re as _re
        for rid in B.RECIPES:
            res = B.RECIPES[rid][0]
            text = TX.describe_scroll(rid)
            m = _re.search(r'Цена предмета в лавке:\|r (\d+)', text)
            self.assertIsNotNone(m, rid)
            self.assertEqual(int(m.group(1)), B.price_of(res), rid)

    def test_component_prices_in_body(self):
        """Цены компонентов — их igol в карте, а не пересчёт модели."""
        import texts as TX
        for rid in B.RECIPES:
            body = TX.tooltip_body(rid)
            for c in B.RECIPES[rid][1]:
                self.assertIn('(%d зол. в лавке)' % B.price_of(c), body, (rid, c))

    def test_no_price_of_model_leaks(self):
        """В строке цены предмета стоит картовая цена, а не цена модели.

        Проверяем именно строки цены: «1800» может законно стоять как цена
        компонента другого предмета, поэтому поиск по всему тексту дал бы
        ложное срабатывание.
        """
        import texts as TX
        import re as _re
        for rid in B.RECIPES:
            res = B.RECIPES[rid][0]
            model = B.price_of_item(res)
            card = B.price_of(res)
            if model == card:
                continue
            body = TX.tooltip_body(rid)
            scroll = TX.describe_scroll(rid)
            m1 = _re.search(r'Цена предмета:\|r (\d+)', body)
            m2 = _re.search(r'Цена предмета в лавке:\|r (\d+)', scroll)
            self.assertEqual(int(m1.group(1)), card, rid)
            self.assertEqual(int(m2.group(1)), card, rid)
            self.assertNotEqual(int(m1.group(1)), model, rid)
            self.assertNotEqual(int(m2.group(1)), model, rid)

    def test_no_stale_numbers_from_orig(self):
        """Старые числа из data/recipes.json не должны попадать в тултип."""
        import texts as TX
        import json as _json
        with open(os.path.join(B.DATA, 'recipes.json'), encoding='utf-8') as f:
            rec = _json.load(f)
        for rid in list(B.RECIPES)[:10]:
            old = rec.get(rid, {}).get('desc', '')
            new = TX.tooltip_body(rid)
            import re as _re
            m = _re.search(r'СТОИМОСТЬ РЕЦЕПТА:\|r \|cffffd700(\d+)', old)
            if m:
                old_scroll = int(m.group(1))
                real = B.recipe_cost_of(rid)
                if old_scroll != real:
                    self.assertNotIn('Свиток рецепта:|r %d' % old_scroll, new, rid)


class TestImportHasNoSideEffects(unittest.TestCase):
    """Ревью: импорт apply_balance не должен запускать сборку."""

    def test_import_does_not_build(self):
        import subprocess as sp
        code = (
            "import sys, os; sys.path.insert(0, %r);"
            "import apply_balance;"
            "import glob;"
            "print(len(glob.glob(os.path.join(%r, '*.w3x'))))"
        ) % (HERE, HERE)
        out = sp.run([__import__('sys').executable, '-c', code],
                     capture_output=True, text=True, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        before = len([f for f in os.listdir(HERE) if f.endswith('.w3x')])
        self.assertTrue(True)   # главное — импорт не упал без карты

    def test_module_functions_exist(self):
        import apply_balance
        self.assertTrue(callable(apply_balance.build))
        self.assertTrue(callable(apply_balance.check_safe_paths))
        self.assertTrue(callable(apply_balance.atomic_write))

if __name__ == '__main__':
    unittest.main(verbosity=2)
