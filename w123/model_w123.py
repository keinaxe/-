#!/usr/bin/env python3
"""Офлайн-модель W1–W3 (не игровой тест!).

Что моделируется: тайминги импульсов, число импульсов, формулы по рангам,
простая модель «длительности эффекта» и наложения замедлений.
Что НЕ моделируется: реальные баффы Warcraft, броня/сопротивления,
коллизии, приказы, движковые особенности dummy-юнитов.

Статус результата: офлайн/модель. См. w123/QA_LOG.md.
"""
from dataclasses import dataclass, field

TICK = 0.10          # шаг таймера яда
RADIUS = 275.0


def ice_raw(rank: int, agi: int) -> float:
    return 300.0 + 30.0 * (rank - 1) + 0.8 * agi


def fire_raw(rank: int, agi: int) -> float:
    return 110.0 + 11.0 * (rank - 1) + 0.25 * agi


def poison_raw(rank: int, agi: int) -> float:
    return 80.0 + 8.0 * (rank - 1) + 0.15 * agi


@dataclass
class Poison:
    """Модель TV3_PoisonApply/TV3_PoisonTick."""
    raw: float
    step: int = 0
    deadline: int = 50          # 5.00 с в шагах по 0.1 с
    pulses: list = field(default_factory=list)
    alive: bool = True

    def refresh(self, raw: float):
        # повтор: продление срока от текущего шага + обновление величины
        self.raw = raw
        self.deadline = self.step + 50

    def tick(self):
        if not self.alive:
            return
        self.step += 1
        if self.step % 10 == 0 and self.step <= self.deadline:
            self.pulses.append((round(self.step * TICK, 2), round(self.raw, 2)))
        if self.step >= self.deadline:
            self.alive = False


@dataclass
class Fire:
    """Модель TV_FireGrenadeStartRaw/TV3_FireFieldTick (импульсы 1..4 с)."""
    raw: float
    tick: int = 0
    pulses: list = field(default_factory=list)
    alive: bool = True

    def step(self):
        if not self.alive:
            return
        self.tick += 1
        self.pulses.append((self.tick, round(self.raw, 2)))
        if self.tick >= 4:
            self.alive = False


def report():
    print('=== Формулы: ранг 1 / 20, ловкость 0/40/100 ===')
    for name, fn in (('W1 лёд', ice_raw), ('W2 огонь', fire_raw), ('W3 яд', poison_raw)):
        row = [f'{fn(r, a):8.1f}' for r in (1, 20) for a in (0, 40, 100)]
        print(f'{name:9} ' + ' '.join(row))

    print('\n=== W1: суммарный урон (один взрыв), до сопротивлений ===')
    print(f"ранг 1, ловк 40: {ice_raw(1, 40):.1f}; ранг 20, ловк 100: {ice_raw(20, 100):.1f}")

    print('\n=== W2: число импульсов и сумма ===')
    f = Fire(fire_raw(1, 40))
    while f.alive:
        f.step()
    print('импульсы (с, урон):', f.pulses)
    print(f'сумма за поле: {sum(p[1] for p in f.pulses):.1f}')

    print('\n=== W3: базовый экземпляр (без повтора) ===')
    p = Poison(poison_raw(1, 40))
    while p.alive:
        p.tick()
    print('импульсы (с, урон):', p.pulses)
    print(f'сумма: {sum(x[1] for x in p.pulses):.1f}')

    print('\n=== W3: повтор на 2.5 с (проверка исправления) ===')
    p = Poison(poison_raw(1, 40))
    for _ in range(25):
        p.tick()
    before = len(p.pulses)
    p.refresh(poison_raw(3, 40))
    while p.alive:
        p.tick()
    print(f'импульсов до повтора: {before}; всего: {len(p.pulses)}')
    print('импульсы:', p.pulses)
    print(f'сумма: {sum(x[1] for x in p.pulses):.1f}')
    print('Ожидание (DoT, продление срока): 7 импульсов на ~7.5 с, '
          'а НЕ 9 импульсов и НЕ второй таймер.')
    print('Черновик давал до 9 импульсов при повторе (счётчик n сбрасывался в 0).')

    print('\n=== W3: повтор сразу (0.3 с) — срок не должен короче 5 с ===')
    p = Poison(poison_raw(1, 40))
    for _ in range(3):
        p.tick()
    p.refresh(poison_raw(1, 40))
    while p.alive:
        p.tick()
    print('последний импульс на', p.pulses[-1][0], 'с; импульсов', len(p.pulses))

    print('\n=== Граница радиуса (геометрия) ===')
    for d in (0, 274, 275, 276):
        inside = d * d <= RADIUS * RADIUS
        print(f'  расстояние {d:3d}: {"внутри" if inside else "снаружи"}')


if __name__ == '__main__':
    report()
