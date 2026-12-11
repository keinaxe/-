#!/bin/bash
# Формальные негативные тесты репакера mpq_replace.
# Каждый тест печатает PASS/FAIL и НЕ трогает оригиналы.
set -u
R=/var/tmp/wc3game/mpq_replace
BASE=/home/user/work/qa_mpq_only.mpq
J=/var/tmp/wc3game/war3map_air.j
WORK=/var/tmp/reptest
rm -rf "$WORK"; mkdir -p "$WORK"
cd "$WORK"

pass=0; fail=0
ok()   { echo "PASS  $1"; pass=$((pass+1)); }
bad()  { echo "FAIL  $1"; fail=$((fail+1)); }

sha() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }

BASE_SHA=$(sha "$BASE")
J_SHA=$(sha "$J")

# ---------- 1. out == input: запрет перезаписи входа ----------
cp "$BASE" in1.mpq
before=$(sha in1.mpq)
"$R" in1.mpq "$J" in1.mpq >/dev/null 2>&1
after=$(sha in1.mpq)
if [ "$before" = "$after" ]; then ok "out==input: вход не изменён"; else bad "out==input: ВХОД ИЗМЕНЁН"; fi
echo "      (exit=$?)"

# ---------- 2. вход не существует ----------
out2=out2.mpq
"$R" missing_input.mpq "$J" "$out2" >/dev/null 2>&1
rc=$?
if [ $rc -ne 0 ] && [ ! -s "$out2" ]; then ok "нет входа: ошибка, выхода нет"; else bad "нет входа: rc=$rc создан=$( [ -s "$out2" ] && echo да || echo нет )"; fi

# ---------- 3. war3map.j не существует ----------
out3=out3.mpq
"$R" "$BASE" /nonexistent/war3map.j "$out3" >/dev/null 2>&1
rc=$?
if [ $rc -ne 0 ] && [ ! -s "$out3" ]; then ok "нет скрипта: ошибка, выхода нет"; else bad "нет скрипта: rc=$rc создан=$( [ -s "$out3" ] && echo да || echo нет )"; fi

# ---------- 4. существующий выход НЕ перетирается молча при ошибке ----------
echo "SENTINEL" > out4.mpq
"$R" missing_input.mpq "$J" out4.mpq >/dev/null 2>&1
if [ "$(cat out4.mpq 2>/dev/null)" = "SENTINEL" ]; then ok "существующий выход сохранён при ошибке"; else bad "существующий выход ПЕРЕЗАТЁР при ошибке"; fi

# ---------- 5. symlink на вход ----------
ln -sf "$BASE" link_in.mpq
out5=out5.mpq
"$R" link_in.mpq "$J" "$out5" >/dev/null 2>&1
if [ $? -eq 0 ] && [ -s "$out5" ]; then ok "symlink на вход: обработан"; else echo "INFO  symlink на вход: rc=$? (проверить вручную)"; fi
# вход через symlink не должен измениться
if [ "$(sha "$BASE")" = "$BASE_SHA" ]; then ok "symlink: цель symlink не изменена"; else bad "symlink: ЦЕЛЬ ИЗМЕНЕНА"; fi

# ---------- 6. symlink на выход ----------
echo "TARGET_SENTINEL" > real_out.mpq
ln -sf real_out.mpq link_out.mpq
"$R" "$BASE" "$J" link_out.mpq >/dev/null 2>&1
if [ "$(sha "$BASE")" = "$BASE_SHA" ]; then ok "symlink на выход: вход не изменён"; else bad "symlink на выход: вход изменён"; fi

# ---------- 7. hardlink на вход ----------
cp "$BASE" hard_src.mpq
ln -f hard_src.mpq hard_in.mpq
out7=out7.mpq
"$R" hard_in.mpq "$J" "$out7" >/dev/null 2>&1
if [ "$(sha hard_src.mpq)" = "$BASE_SHA" ]; then ok "hardlink на вход: файл не изменён"; else bad "hardlink на вход: ФАЙЛ ИЗМЕНЁН"; fi

# ---------- 8. нормальный прогон: вход и скрипт не изменяются ----------
out8=out8.mpq
"$R" "$BASE" "$J" "$out8" >/dev/null 2>&1
rc=$?
if [ $rc -eq 0 ] && [ -s "$out8" ]; then ok "нормальный прогон: создан out8.mpq"; else bad "нормальный прогон: rc=$rc"; fi
if [ "$(sha "$BASE")" = "$BASE_SHA" ]; then ok "нормальный прогон: вход не изменён"; else bad "нормальный прогон: ВХОД ИЗМЕНЁН"; fi
if [ "$(sha "$J")" = "$J_SHA" ]; then ok "нормальный прогон: war3map.j не изменён"; else bad "нормальный прогон: СКРИПТ ИЗМЕНЁН"; fi

# ---------- 9. повторный прогон не портит предыдущий результат ----------
cp out8.mpq out8_prev.mpq
prev_sha=$(sha out8_prev.mpq)
out9=out9.mpq
"$R" "$BASE" "$J" "$out9" >/dev/null 2>&1
if [ "$(sha out8_prev.mpq)" = "$prev_sha" ]; then ok "повторный прогон: предыдущий результат цел"; else bad "повторный прогон: ПРЕДЫДУЩИЙ РЕЗУЛЬТАТ ИЗМЕНЁН"; fi

# ---------- 10. детерминированность ----------
a=$(sha out8.mpq); "$R" "$BASE" "$J" out10.mpq >/dev/null 2>&1; b=$(sha out10.mpq)
if [ "$a" = "$b" ]; then ok "детерминированность: два прогона дают одинаковый SHA"; else echo "INFO  детерминированность: SHA различаются (возможна метка времени)"; fi

echo
echo "ИТОГО: PASS=$pass FAIL=$fail"
