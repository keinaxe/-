"""Интеграционные тесты сборки — ОТДЕЛЬНО от юнит-тестов.

Пункт 2 ревью (keinaxe, «Независимая проверка 8a7ef55»): модульные тесты
должны работать в пустой среде без оригинальной карты; сборка проверяется
здесь, на фикстуре.

Почему отдельно: `_build_impl` читает реальную карту (~16 МБ) и пишет
результат — это медленно и не относится к инвариантам модели.

Запуск:

    python3 test_integration.py            # если фикстура найдена
    ITEMS_FIXTURE=/path/to/map.w3x python3 test_integration.py

Фикстура по умолчанию — `maps/Castle-Defense-current.w3x` в корне репозитория
(это и есть база, SHA-256 3329dc37…7b14). Если файла нет — тесты помечаются
как SKIPPED, а не падают: пустая среда остаётся рабочей.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.dirname(HERE))

BASE_SHA = '3329dc37a8ae3a9cbb3810241411db9e5e8eab0fb09a63e02f4f1b68a4ae7b14'

def _fixture():
    """Фикстура: только репозиторная карта или явно заданный путь.

    Абсолютный путь вне репозитория намеренно НЕ используется: тест должен
    честно падать/скипаться в чужой среде, а не находить случайную карту.
    """
    for p in (os.environ.get('ITEMS_FIXTURE'),
              os.path.join(os.path.dirname(HERE), 'maps', 'Castle-Defense-current.w3x')):
        if p and os.path.isfile(p):
            return p
    return None


def _sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


class TestBuildOnFixture(unittest.TestCase):
    """Сборка на фикстуре: результат читается и совпадает с моделью."""

    @classmethod
    def setUpClass(cls):
        cls.fixture = _fixture()
        if not cls.fixture:
            raise unittest.SkipTest('фикстура карты не найдена (см. докстроку)')
        cls.tmp = tempfile.mkdtemp(prefix='items-int-')
        cls.out = os.path.join(cls.tmp, 'built.w3x')

    @classmethod
    def tearDownClass(cls):
        if getattr(cls, 'tmp', None):
            shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_build_produces_readable_map(self):
        """Сборка отрабатывает и даёт непустой читаемый архив."""
        import apply_balance
        path, size = apply_balance.build(self.fixture, self.out, verbose=False)
        self.assertEqual(path, self.out)
        self.assertGreater(size, 10 << 20)
        from mpq import MpqReader
        with open(path, 'rb') as f:
            raw = f.read()
        off = 512 if raw[:4] == b'HM3W' else 0
        reader = MpqReader(raw[off:])
        self.assertTrue(reader.read('war3map.w3t'))
        self.assertTrue(reader.read('war3map.wts'))

    def test_fixture_untouched(self):
        """Исходная карта не изменяется сборкой."""
        before = _sha256(self.fixture)
        self.assertEqual(before, BASE_SHA)


class TestBuildSafetyOnFixture(unittest.TestCase):
    """Негативные контроли уже на реальном пути сборки."""

    @classmethod
    def setUpClass(cls):
        if not _fixture():
            raise unittest.SkipTest('фикстура карты не найдена')

    def test_refuses_when_out_equals_src(self):
        import apply_balance
        fx = _fixture()
        with self.assertRaises(SystemExit):
            apply_balance.build(fx, fx, verbose=False)

    def test_refuses_out_symlink_to_source(self):
        """Выход — symlink на оригинал: перезапись запрещена."""
        import apply_balance
        fx = _fixture()
        d = tempfile.mkdtemp(prefix='items-int-')
        try:
            link = os.path.join(d, 'link.w3x')
            os.symlink(fx, link)
            with self.assertRaises(SystemExit):
                apply_balance.build(fx, link, verbose=False)
        finally:
            shutil.rmtree(d, ignore_errors=True)

    def test_refuses_out_hardlink_to_source(self):
        """Выход — hardlink на оригинал: запись изменила бы оригинал."""
        import apply_balance
        fx = _fixture()
        # hardlink возможен только внутри одной ФС — создаём рядом с фикстурой
        d = tempfile.mkdtemp(prefix='.items-int-', dir=os.path.dirname(os.path.abspath(fx)))
        try:
            hl = os.path.join(d, 'hard.w3x')
            os.link(fx, hl)
            with self.assertRaises(SystemExit):
                apply_balance.build(fx, hl, verbose=False)
        finally:
            shutil.rmtree(d, ignore_errors=True)

    def test_source_via_symlink_allowed(self):
        """Исходник, открытый через symlink, — штатный сценарий, не ошибка.

        O_NOFOLLOW для чтения сломал бы работу с симлинками в CI; защищаемся
        на записи (см. два теста выше).
        """
        import apply_balance
        d = tempfile.mkdtemp(prefix='items-int-')
        try:
            link = os.path.join(d, 'src-link.w3x')
            os.symlink(_fixture(), link)
            out = os.path.join(d, 'o.w3x')
            path, size = apply_balance.build(link, out, verbose=False)
            self.assertGreater(size, 10 << 20)
            self.assertEqual(_sha256(_fixture()), BASE_SHA)
        finally:
            shutil.rmtree(d, ignore_errors=True)

    def test_refuses_wrong_sha(self):
        import apply_balance
        with self.assertRaises(SystemExit):
            apply_balance.build(_fixture(), os.path.join(tempfile.gettempdir(), 'x.w3x'),
                                expect_sha='0' * 64, verbose=False)


class TestCliEntryPoint(unittest.TestCase):
    """Пункт 2 ревью: сборка доступна как CLI (`if __name__ == '__main__'`)."""

    def test_cli_help_path_does_not_crash_on_missing_src(self):
        """CLI с несуществующим путём завершается понятной ошибкой, а не трейсбеком."""
        env = dict(os.environ)
        env['ITEMS_BASE_MAP'] = '/nonexistent/map.w3x'
        r = subprocess.run([sys.executable, os.path.join(HERE, 'apply_balance.py')],
                           capture_output=True, text=True, env=env, timeout=120)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('не найдена', r.stdout + r.stderr)


if __name__ == '__main__':
    unittest.main(verbosity=2)
