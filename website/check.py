from pathlib import Path
from urllib.parse import urlsplit
import hashlib,collections,json,sys
from lxml import html
base=Path(__file__).resolve().parent
dist=Path(sys.argv[1]).resolve()
pages={f.name:html.parse(str(f)) for f in dist.glob("*.html") if not f.name.startswith('qa-')}
assert set(pages)=={n+'.html' for n in ('index','simulation','spatial_domain','response','model','guide','home','model2')}
live='https://geoepi.github.io/hominivorax-geostat/'
rpi='assets/rpi_class.webp'
assert (base/rpi).read_bytes()==(dist/rpi).read_bytes()
count=precount=tc=refs=0
for name,page in pages.items():
    suffix={'index.html':'','home.html':'','model2.html':'model.html'}.get(name,name)
    assert page.xpath('//link[@rel="canonical"]/@href')==[live+suffix]
    assert not page.xpath('//meta[@name="robots" and contains(@content,"noindex")]')
    if name=='index.html':
        assert {'fig-compare','maps','site-contents','external-resources','cite','rpi'} <= set(page.xpath('//@id'))
    if name in ('index.html','guide.html'):
        assert page.xpath('//figure[@id="rpi-map"]//img[@alt]/@src')==[rpi]
        assert page.xpath('//figure[@id="rpi-map"]//a[@download]/@href')==[rpi]
        assert page.xpath('//*[@id="rpi" or @id="persistence"]')
    ids=page.xpath('//@id')
    assert len(ids)==len(set(ids)),[name,[key for key,count in collections.Counter(ids).items() if count>1]]
    for u in page.xpath('//@href|//@src'):
        if u.startswith('https://'): continue
        p=urlsplit(u);file='index.html' if p.path in ('./','/') else p.path or name
        assert (dist/file).exists(),(name,u)
        if p.fragment:assert p.fragment in pages[file].xpath('//@id'),(name,u)
        refs+=1
    if name in ('index.html','guide.html','home.html','model2.html'):continue
    old=html.parse(str(base/'frozen'/name))
    def grab(d,sel):return collections.Counter(i.text_content() for i in d.xpath(sel))
    for key in ('//main//pre','//main//table'):
        a,b=grab(old,key),grab(page,key)
        assert a==b,[name,key,len(a),len(b)]
    a=set(old.xpath('//main//@id'))
    assert not (a-set(ids)),(name,a-set(ids))
    p1=old.xpath('//main//img/@src')
    p2=page.xpath('//main//img/@src')
    def digest(f): return hashlib.sha256(f.read_bytes()).hexdigest()
    assert [digest(base.parent/'docs'/x) for x in p1]==[digest(dist/x) for x in p2]
    assert len(page.xpath('//main//math'))==len(old.xpath('//main//span[@class="math display"]'))
    n=len(page.xpath('//main//details[@class="chunk"]'))
    print(name, n,'code examples',len(p2),'original figures',len(page.xpath('//main//table')),'tables')
    count+=len(p2);precount+=n;tc+=len(page.xpath('//main//table'))
assert (precount,count,tc)==(58,12,5)
records=json.loads((dist/'assets/search-data.js').read_text(encoding='utf-8').splitlines()[0].removeprefix("window.pageIndex=").removesuffix(";"))
for url,_,_,_ in records:
    f=urlsplit(url)
    assert f.path in pages
    if f.fragment:assert f.fragment in pages[f.path].xpath('//@id'),url
assert {'index.html#rpi-map','guide.html#rpi-map'} <= {row[0] for row in records}
assert len([a for a in (dist/'assets/humphreys-article.ris').read_text(encoding='utf-8').splitlines() if a.startswith('AU  - ')])==11
print('All',refs,'internal links and assets plus',len(records),'search targets resolve. All supplied demonstration code, console outputs, tables, and original figures match.')
