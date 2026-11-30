import re,os,glob,sys
def slug(h):
    h=h.strip().lower()
    h=re.sub(r'[`*]','',h)
    h=re.sub(r'[^\w\- ]','',h)
    return h.replace(' ','-')
def anchors(path):
    out=set();incode=False
    for l in open(path,encoding='utf8'):
        if l.startswith('```'): incode=not incode
        if incode: continue
        m=re.match(r'#+\s+(.*)',l)
        if m: out.add(slug(m.group(1)))
    return out
for f in sorted(glob.glob('*.md')):
    incode=False
    for n,l in enumerate(open(f,encoding='utf8'),1):
        if l.startswith('```'): incode=not incode
        if incode: continue
        for m in re.finditer(r'\]\(([^)\s]+)\)',l):
            t=m.group(1)
            if t.startswith('http'): continue
            p,_,a=t.partition('#')
            tgt=os.path.normpath(os.path.join('.',p)) if p else f
            if not os.path.exists(tgt): print(f"{f}:{n} MISSING {t}"); continue
            if a and tgt.endswith('.md') and a not in anchors(tgt): print(f"{f}:{n} ANCHOR {t} (have {sorted(anchors(tgt))})")
            if a and not tgt.endswith('.md'): print(f"{f}:{n} anchor-in-nonmd {t}")
