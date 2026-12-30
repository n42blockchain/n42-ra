# points.py LOG...: the first log is the leader's. When each point of a block's way was reached, in ms after the leader sent the block: by the
# first, the fourth and the last voter of each block, and by each voter. Only blocks with transactions that the leader made final count, and the
# middle and the ninetieth of a hundred of them are shown. All members have to be on one computer, with CLOCK in the environment.
import re,sys
POINTS=['proposed','came','unpacked','checked','written','synced','voted','committed']
logs=[open(p,errors='replace').read().split('\n') for p in sys.argv[1:]]
at=[]; full=set(); final=[]
for log in logs:
    seen={}
    for l in log:
        if m:=re.search(r'clock block (?:.*-)?(?:0x)?([0-9a-f]{64}) (\w+) at ([\d.]+)',l): seen.setdefault((m[1],m[2]),float(m[3]))
        elif m:=re.search(r'holds block \d+ 0x(\w+) with [1-9]',l): full.add(m[1])
        elif log is logs[0] and (m:=re.search(r' final \d+ (\w+)',l[:140])): final.append(m[1])
    at.append(seen)
final=[h for f in final for h in full if h.startswith(f)]
blocks=[h for h in final if (h,'sent') in at[0]]
if not blocks: sys.exit('no final block with transactions and a time of its sending')
def show(times):
    times=sorted(times)
    return f'{times[len(times)//2]:8.1f} {times[len(times)*9//10]:8.1f}' if times else '       -        -'
voters=len(logs)-1; ranks=[k for k in (1,4,voters) if k<=voters]
print(f'{len(blocks)} of {len(final)} final blocks with transactions; ms after the sending, middle and ninetieth of a hundred')
print(f'{"":10}'+''.join(f'{f"voter no. {k}":>18}' for k in ranks)+' |'+''.join(f'{f"member {k}":>18}' for k in range(1,voters+1)))
for p in POINTS:
    each=[{h:seen[h,p]-at[0][h,'sent'] for h in blocks if (h,p) in seen} for seen in at[1:]]
    by=[sorted(e[h] for e in each if h in e) for h in blocks]
    missing=sum(len(blocks)-len(e) for e in each)
    print(f'{p:10}'+''.join(' '+show([t[k-1] for t in by if len(t)>=k]) for k in ranks)+' |'+''.join(' '+show(list(e.values())) for e in each)+(f'  {missing} missing' if missing else ''))
