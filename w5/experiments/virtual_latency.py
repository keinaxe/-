"""Hypothetical scheduling arithmetic only; not runtime/FPS benchmarking."""
from lifecycle_model import Model

for count in (1,2):
    m=Model(slots=count,items=81,seen=81,quota=8,logs=1)
    live={(i,1) for i in range(81)}
    for _ in range(count):
        token=m.open(); assert m.begin(token,1)
        for target in live: assert m.offer(token,1,target,9999)=='ok'
    ticks=0
    while any(s.queue for s in m.slots):
        m.tick(ticks,live,lambda *e:None); ticks+=1
    print(f'{count} fields x 81 already-admitted targets: {ticks} callbacks, '
          f'{ticks*0.05:.2f}s at assumed 0.05s/callback, '
          f'{m.returned} returned; no producer/callback time simulated')
