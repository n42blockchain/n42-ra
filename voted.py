# voted.py LOG...: the first log is the leader's. In how many of the final blocks each other member voted and
# voted to commit, of all and of those with transactions. Below 95 % the leg is void. The members need BODIES and CLOCK.
import re,sys
final={}; count={}
logs=[open(p,errors='replace').read().split('\n') for p in sys.argv[1:]]
for l in logs[0]:
    m=re.search(r' final (\d+) (\w+)',l[:140])
    if m: final[int(m[1])]=m[2]
for log in logs:
    for l in log:
        m=re.search(r'holds block (\d+) 0x(\w+) with (\d+) transactions',l)
        if m: count[m[2]]=int(m[3])
if not final or not count: sys.exit('VOID: no final block, or no voter holds bodies')
n=len(next(iter(final.values()))); short={h[:n]:c for h,c in count.items()}
low,high=min(final),max(final); gone=[k for k in range(low,high+1) if k not in final]; unknown=[k for k,h in final.items() if h not in short]
full=[h for h in final.values() if short.get(h,0)>0]; void=bool(gone or unknown or not full)
print(f'final blocks {low} to {high}, {len(gone)} without a line, {len(unknown)} that no voter held, {len(full)} with transactions, {sum(short.get(h,0) for h in final.values())} transactions')
for i,log in enumerate(logs[1:],1):
    parts=[]
    for kind in 'vote','commit_vote':
        votes={m[1][:n] for l in log for m in [re.search(rf'own signature kind={kind} view=\d+ block=0x(\w+)',l)] if m}
        parts+=[sum(h in votes for h in some)/len(some) if some else 0 for some in (list(final.values()),full)]
    m=max([int(x[1]) for l in log for x in [re.search(r'and of \d+ blocks (\d+) bytes',l)] if x],default=0)
    bad=min(parts)<0.95; void|=bad; print(f'member {i}: voted in {parts[0]:.2%} of all and {parts[1]:.2%} of those with transactions, committed {parts[2]:.2%} and {parts[3]:.2%}, held at most {m/1e6:.1f} MB{" TOO FEW" if bad else ""}')
print('VOID' if void else 'every voter voted in at least 95 %'); sys.exit(void)
