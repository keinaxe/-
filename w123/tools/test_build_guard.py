#!/usr/bin/env python3
"""Негативные тесты защиты путей сборщика QA-карты.

Работают на маленьких фикстурах в отдельном временном каталоге: ни одна
настоящая карта не участвует, поэтому тесты безопасно запускать где угодно.

Запуск:
    python3 -m pytest test_build_guard.py -q
или
    python3 test_build_guard.py
"""
import hashlib
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_qa_stream as B

TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'build_qa_stream.py')


def sha(path):
    with open(path, 'rb') as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def make_fixture(root):
    """Три маленьких входных файла + каталог для вывода."""
    base = os.path.join(root, 'base.bin')
    jass = os.path.join(root, 'war3map.j')
    module = os.path.join(root, 'module.j')
    with open(base, 'wb') as fh:
        fh.write(b'BASE-CONTENT' * 100)
    with open(jass, 'wb') as fh:
        fh.write(b'function main takes nothing returns nothing\r\nendfunction\r\n')
    with open(module, 'wb') as fh:
        fh.write('// модуль W1-W3\r\n'.encode('cp1251'))
    outdir = os.path.join(root, 'out')
    os.makedirs(outdir)
    return base, jass, module, outdir


def run_tool(base, jass, module, out, *flags):
    cmd = [sys.executable, TOOL, base, jass, module, out] + list(flags)
    return subprocess.run(cmd, capture_output=True, text=True)


# --- прямые проверки функции-защиты -----------------------------------------

def test_output_equals_base_path():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, _ = make_fixture(root)
        try:
            B.assert_safe_output(base, [base, jass, module])
        except B.GuardError:
            return
        raise AssertionError('вывод, равный базе, должен быть отвергнут')


def test_output_equals_jass_path():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, _ = make_fixture(root)
        try:
            B.assert_safe_output(jass, [base, jass, module])
        except B.GuardError:
            return
        raise AssertionError('вывод, равный war3map.j, должен быть отвергнут')


def test_output_is_hardlink_to_base():
    """realpath тут не поможет: пути разные, файл один."""
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        link = os.path.join(outdir, 'looks-innocent.w3x')
        os.link(base, link)
        try:
            B.assert_safe_output(link, [base, jass, module])
        except B.GuardError:
            return
        raise AssertionError('hardlink на базу должен быть отвергнут')


def test_output_is_symlink_to_base():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        link = os.path.join(outdir, 'symlinked.w3x')
        os.symlink(base, link)
        try:
            B.assert_safe_output(link, [base, jass, module])
        except B.GuardError:
            return
        raise AssertionError('symlink на базу должен быть отвергнут')


def test_output_exists_refused():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        out = os.path.join(outdir, 'existing.w3x')
        with open(out, 'wb') as fh:
            fh.write(b'OLD')
        try:
            B.assert_safe_output(out, [base, jass, module])
        except B.GuardError:
            return
        raise AssertionError('существующий вывод без --force должен быть отвергнут')


def test_output_exists_allowed_with_force():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        out = os.path.join(outdir, 'existing.w3x')
        with open(out, 'wb') as fh:
            fh.write(b'OLD')
        B.assert_safe_output(out, [base, jass, module], allow_existing=True)  # не должно бросить


def test_output_is_directory_refused():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        try:
            B.assert_safe_output(outdir, [base, jass, module], allow_existing=True)
        except B.GuardError:
            return
        raise AssertionError('каталог как вывод должен быть отвергнут')


def test_relative_path_traversal_to_base():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        sneaky = os.path.join(outdir, '..', 'base.bin')
        try:
            B.assert_safe_output(sneaky, [base, jass, module])
        except B.GuardError:
            return
        raise AssertionError('обход через .. к базе должен быть отвергнут')


# --- проверки SHA ------------------------------------------------------------

def test_base_sha_match():
    with tempfile.TemporaryDirectory() as root:
        base, _, _, _ = make_fixture(root)
        got = B.check_base_sha(base, sha(base))
        assert got == sha(base)


def test_base_sha_mismatch_refused():
    with tempfile.TemporaryDirectory() as root:
        base, _, _, _ = make_fixture(root)
        try:
            B.check_base_sha(base, '0' * 64)
        except B.GuardError:
            return
        raise AssertionError('несовпадение SHA должно быть отвергнуто')


def test_base_sha_mismatch_allowed_on_request():
    with tempfile.TemporaryDirectory() as root:
        base, _, _, _ = make_fixture(root)
        B.check_base_sha(base, '0' * 64, allow_mismatch=True)  # не должно бросить


# --- сквозные тесты через CLI ------------------------------------------------

def test_cli_refuses_out_equal_base():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, _ = make_fixture(root)
        before = sha(base)
        res = run_tool(base, jass, module, base, '--force')
        assert res.returncode == 3, res
        assert sha(base) == before, 'база не должна измениться'
        assert not os.path.exists(base + '.part')


def test_cli_refuses_existing_output_and_leaves_it_intact():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        out = os.path.join(outdir, 'map.w3x')
        with open(out, 'wb') as fh:
            fh.write(b'KEEP-ME')
        res = run_tool(base, jass, module, out)
        assert res.returncode == 3, res
        with open(out, 'rb') as fh:
            assert fh.read() == b'KEEP-ME'


def test_cli_no_part_file_left_on_success_or_failure():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        out = os.path.join(outdir, 'res.w3x')
        # фикстура не валидная карта → подготовка упадёт, но .part не должен остаться
        res = run_tool(base, jass, module, out)
        assert res.returncode != 0
        assert not os.path.exists(out + '.part'), 'временный .part должен быть убран'
        assert not os.path.exists(out), 'неудачная сборка не должна создавать вывод'


def test_inputs_unchanged_after_unsuccessful_run():
    with tempfile.TemporaryDirectory() as root:
        base, jass, module, outdir = make_fixture(root)
        before = {p: sha(p) for p in (base, jass, module)}
        run_tool(base, jass, module, os.path.join(outdir, 'x.w3x'))
        after = {p: sha(p) for p in (base, jass, module)}
        assert before == after, 'входные файлы не должны меняться'


def main():
    tests = [(n, f) for n, f in sorted(globals().items()) if n.startswith('test_')]
    failed = []
    for name, fn in tests:
        try:
            fn()
            print('PASS %s' % name)
        except Exception as exc:  # noqa: BLE001
            failed.append((name, exc))
            print('FAIL %s: %s' % (name, exc))
    print('\n%d/%d прошли' % (len(tests) - len(failed), len(tests)))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
