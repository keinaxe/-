"""Export synthetic PASS snapshots only; never generate game evidence."""
from model import Controller, Phase, ROLES, valid_ref
from evidence_check import classify

class InvalidSnapshot(ValueError): pass

def export_simulated_pass(c: Controller) -> dict:
    """No authentication: copies synthetic samples captured by the model."""
    if not isinstance(c, Controller) or c.phase != Phase.PASS or c.reason != 'NEGATIVE_OBSERVATION':
        raise InvalidSnapshot('not a completed synthetic PASS')
    if set(c.refs)!=set(ROLES) or not all(valid_ref(c.refs[r]) for r in ROLES):
        raise InvalidSnapshot('invalid model refs')
    if dict(c.registered) != c.refs: raise InvalidSnapshot('registration refs changed')
    if c.records: raise InvalidSnapshot('PASS snapshot has event records')
    refs={r:{'id':c.refs[r].identity,'generation':c.refs[r].generation} for r in ROLES}
    windows=[]
    for w in c.windows:
        if set(w.before)!=set(ROLES) or set(w.after)!=set(ROLES): raise InvalidSnapshot('missing samples')
        if set(w.changed)!=set(ROLES) or any(w.changed[r] is not False for r in ROLES):
            raise InvalidSnapshot('changed flags contradict PASS')
        if set(w.before_samples)!=set(ROLES) or set(w.after_samples)!=set(ROLES):
            raise InvalidSnapshot('missing raw synthetic samples')
        if any(w.before_samples[r].hp != w.before[r] or w.after_samples[r].hp != w.after[r] for r in ROLES):
            raise InvalidSnapshot('sample value mismatch')
        before={r:{'id':w.before_samples[r].ref.identity,'generation':w.before_samples[r].ref.generation,
                   'valid':w.before_samples[r].valid,'hp':w.before_samples[r].hp} for r in ROLES}
        after={r:{'id':w.after_samples[r].ref.identity,'generation':w.after_samples[r].ref.generation,
                  'valid':w.after_samples[r].valid,'hp':w.after_samples[r].hp} for r in ROLES}
        windows.append({'start':w.started_at,'end':w.ended_at,'events':dict(w.events),'before':before,'after':after})
    data={'preflight':True,'log_complete':True,'refs':refs,'early_events':c.early_events,
          'gap_events':c.gap_events,'overflow':c.overflow,'total_events':c.total_events,
          'unknown_events':sum(1 for _,_,src in c.records if src=='UNKNOWN'),
          'windows':windows,'origin':'SYNTHETIC_CAPTURED_REFS_NOT_GAME_EVIDENCE'}
    if classify(data)!=('PASS','NEGATIVE_OBSERVATION'):
        raise InvalidSnapshot('snapshot does not meet synthetic PASS schema')
    return data
