import json,sys
def fnv(b):
    h=0x811c9dc5
    for c in b: h^=c; h=(h*0x01000193)&0xffffffff
    return h
m=json.load(open(sys.argv[1]))
rows=sorted(f"{k}:{v['len']}:{v['h']}" for k,v in m.items())
print(len(rows),"scripts, digest",fnv(("\n".join(rows)+"\n").encode()))
