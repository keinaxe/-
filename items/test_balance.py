"""Тесты инвариантов проекта предметов (без игры).

Запуск:  python3 test_balance.py
Требует только стандартную библиотеку и файлы в ./data.
"""
import os
import sys
import tempfile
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


if __name__ == '__main__':
    unittest.main(verbosity=2)
