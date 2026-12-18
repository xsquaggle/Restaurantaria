"""mkpatch.py <base_manifest.json> <out.luau>: line patch from what Studio holds to the working tree."""
import json,sys,difflib,subprocess,pathlib
base=json.load(open(sys.argv[1])); repo=pathlib.Path('repo'); basec=sys.argv[3]
roots={"src/shared/":"ReplicatedStorage.Shared","src/server/":"ServerScriptService.Server","src/client/":"StarterPlayer.StarterPlayerScripts.Client"}
def fnv(d):
    h=0x811c9dc5
    for b in d: h^=b; h=(h*0x01000193)&0xffffffff
    return h
def key(f):
    for r,p in roots.items():
        if f.startswith(r):
            rel=f[len(r):]
            for suf,cls in ((".server.luau","Script"),(".client.luau","LocalScript"),(".luau","ModuleScript")):
                if rel.endswith(suf): return p+"."+rel[:-len(suf)].replace("/","."),cls
def lines(b):
    parts=b.split(b"\n"); out=[p+b"\n" for p in parts[:-1]]
    if parts[-1]: out.append(parts[-1])
    return out
def lstr(t):
    s=t.decode(); assert "\r" not in s
    n=1
    while ("]"+"="*n+"]") in s: n+=1
    return "["+"="*n+"[\n"+s+"]"+"="*n+"]"
new={}; out=[]
for p in sorted((repo/'src').rglob('*.luau')):
    f=p.relative_to(repo).as_posix(); k,cls=key(f); d=p.read_bytes(); new[k]={"len":len(d),"h":fnv(d),"cls":cls,"file":f}
    b=base.get(k)
    if b and (b["len"],b["h"])==(len(d),fnv(d)): continue
    ops=[]
    if b:
        old=(pathlib.Path(sys.argv[3])/f).read_bytes()
        assert (len(old),fnv(old))==(b["len"],b["h"]),k
        A=lines(old);B=lines(d)
        for tag,i1,i2,j1,j2 in difflib.SequenceMatcher(None,A,B,autojunk=False).get_opcodes():
            if tag=="equal": ops.append("{%d,%d}"%(i1+1,i2))
            elif j2>j1: ops.append(lstr(b"".join(B[j1:j2])))
        bs="{%d,%d}"%(b["len"],b["h"])
    else: ops.append(lstr(d)); bs="nil"
    out.append('P["%s"]={"%s",%s,%d,%d,{%s}}\n'%(k,cls,bs,len(d),fnv(d),",".join(ops)))
json.dump(new,open('m_new.json','w'),indent=0,sort_keys=True)
body="".join(out); open(sys.argv[2],'w',encoding='utf8',newline='\n').write(body)
print(len(body),"bytes",len(out),"files"); print(sys.argv[2])
