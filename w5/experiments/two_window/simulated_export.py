"""Export synthetic PASS snapshots only; never generate game evidence."""
from model import Controller, Phase, ROLES, valid_ref
from evidence_check import classify

class InvalidSnapshot(ValueError): pass

def export_simulated_pass(c: Controller) -> dict:
    """No authentication: sample refs reconstructed from current model state."""
    if not isinstance(c, Controller) or c.phase != Phase.PASS or c.reason != 'NEGATIVE_OBSERVATION':
        raise InvalidSnapshot('not a completed synthetic PASS')
    if set(c.refs)!=set(ROLES) or not all(valid_ref(c.refs[r]) for r in ROLES):
        raise InvalidSnapshot('invalid model refs')
    refs={r:{'id':c.refs[r].identity,'generation':c.refs[r].generation} for r in ROLES}
    windows=[]
    for w in c.windows:
        if set(w.before)!=set(ROLES) or set(w.after)!=set(ROLES): raise InvalidSnapshot('missing samples')
        before={r:{**refs[r], 'valid':True, 'hp':w.before[r]} for r in ROLES}
        after={r:{**refs[r], 'valid':True, 'hp':w.after[r]} for r in ROLES}
        windows.append({'start':w.started_at,'end':w.ended_at,'events':dict(w.events),'before':before,'after':after})
    data={'preflight':True,'log_complete':True,'refs':refs,'early_events':c.early_events,
          'gap_events':c.gap_events,'overflow':c.overflow,'total_events':c.total_events,
          'unknown_events':sum(1 for _,_,src in c.records if src=='UNKNOWN'),
          'windows':windows,'origin':'SYNTHETIC_RECONSTRUCTED_REFS_NOT_GAME_EVIDENCE'}
    if classify(data)!=('PASS','NEGATIVE_OBSERVATION'):
        raise InvalidSnapshot('snapshot does not meet synthetic PASS schema')
    return data
