"""Build the GitHub Pages companion using the reviewed Quarto examples."""
from pathlib import Path
from html import escape as esc
from lxml import html
from copy import deepcopy
import json, os, shutil, subprocess, sys

here=Path(__file__).resolve().parent
root=here.parent
src=here/'frozen'
media=root/'docs'
quarto=os.environ.get('QUARTO_PROJECT_OUTPUT_DIR')
# An individual render of a computational tutorial must never republish the site.
if quarto and os.environ.get('QUARTO_PROJECT_RENDER_ALL') != '1':
    raise SystemExit(0)
dst=Path(quarto).resolve() if quarto else root/'_site'
if dst != (root/'_site').resolve() or dst==media.resolve():
    raise SystemExit('Expected the project staging directory _site.')
if shutil.which('pandoc'):
    pandoc=['pandoc']
elif shutil.which('quarto'):
    pandoc=['quarto','pandoc']
else:
    raise SystemExit('Install Pandoc or Quarto and add it to PATH.')
def convert(source, math=False):
    cmd=[*pandoc,'-f','markdown','-t','html5','--wrap=none']
    if math: cmd.append('--mathml')
    return subprocess.run(cmd,text=True,input=source,capture_output=True,check=True,encoding='utf-8').stdout

# A plain Python build uses the same raw HTML block as Quarto.
page=(dst/'index.html').read_text(encoding='utf-8') if quarto else convert((root/'index.qmd').read_text(encoding='utf-8'))
left,right='<!-- companion-home-start -->','<!-- companion-home-end -->'
if left not in page or right not in page:
    raise SystemExit('Missing marked homepage in index.qmd')
homepage=page.split(left,1)[1].split(right,1)[0].strip()
assets=dst/'assets'
dst.mkdir(exist_ok=True,parents=True)
shutil.copytree(here/'assets',assets,dirs_exist_ok=True)
shutil.copyfile(root/'hom_geostat_hex.png',assets/'mark.png')
(dst/'images').mkdir(exist_ok=True)
shutil.copyfile(root/'images'/'animation.gif',dst/'images'/'animation.gif')

def rpi_figure():
    path='assets/rpi_class.webp'
    alt='Reproductive Persistence Index classes across the Americas and Caribbean. Gray denotes Transient/Sink, tan Seasonal, orange Multi-Season, and green Endemic Core.'
    return f"""<figure class="chart rpi-map" id="rpi-map">
<a href="{path}" class="enlarge" aria-label="Enlarge the updated RPI map">
<img src="{path}" width="2048" height="1582" loading="lazy" alt="{alt}"><span>Enlarge</span></a>
<figcaption><strong>Updated RPI map.</strong> This is a revised version of Figure 7 from the <a href="{DOI}">paper</a>. The four classes describe modeled persistence potential. They do not confirm local establishment. <a href="{path}" download="rpi_class.webp">Download map (WebP)</a></figcaption>
</figure>"""

GH='https://github.com/geoepi/hominivorax-geostat'
OSF='https://doi.org/10.17605/OSF.IO/UVQMW'
DOI='https://doi.org/10.1093/jee/toag381'
LIVE='https://geoepi.github.io/hominivorax-geostat/'
paper='Disentangling Observation and Ecological Processes to Infer Invasion Dynamics in New World Screwworm'
names='John Humphreys, Melanie Boudreau, Amy Hudson, Annakate Schatz, Chad Fautt, Paul Hickner, Kaitlin McDonald, Benjamin Golas, Alex Arp, Kim Lohmeyer, and Lee Cohnstaedt'
authors=names.replace(', and ', ', ').split(', ')
aslist=[x.split()[1]+', '+x.split()[0] for x in authors]
cite=f'{names}. In press. {paper}. Journal of Economic Entomology. {DOI}'
(assets/'humphreys-article.bib').write_text("""@article{Humphreys_toag381,
  author = {%s},
  title = {{%s}},
  journal = {Journal of Economic Entomology},
  note = {In press},
  doi = {10.1093/jee/toag381},
  url = {%s}
}
"""%(' and '.join(aslist),paper,DOI))
(assets/'humphreys-article.ris').write_text('TY  - JOUR\n'+''.join('AU  - '+a+'\n' for a in aslist)+f'TI  - {paper}\nJO  - Journal of Economic Entomology\nN1  - In press\nDO  - 10.1093/jee/toag381\nUR  - {DOI}\nER  -\n',encoding='utf-8')
navigation={'index':'Maps','simulation':'Simulation','spatial_domain':'Tessellation','response':'Response','model':'Model','guide':'Reader’s guide'}
page_ids=list(navigation)
books=[]
def as_html(el): return html.tostring(el, encoding='unicode', method='html', with_tail=False)
def excerpt(el):return ' '.join(el.text_content().split())
def icon():
    return '<svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2"><circle cx="10" cy="10" r="6.8"/><path d="m15 15 6 6"/></svg>'
def frame(slug,title,desc,main):
    ishome=slug=='index'
    links=''.join('<a href="'+('./' if n=='index' else n+'.html')+'"'+(' aria-current="page"' if slug==n else '')+'>'+label+'</a>' for n,label in navigation.items())
    canonical=LIVE+('' if ishome else slug+'.html')
    scripts='<script defer src="assets/map-series.js"></script><script defer src="assets/player.js"></script>' if ishome else ''
    content=f'''<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="canonical" href="{canonical}">
<meta property="og:url" content="{canonical}"><meta property="og:type" content="website">
<meta name="twitter:card" content="summary_large_image">
<meta name="description" content="{esc(desc)}"><meta name="theme-color" content="#102d43">
<meta property="og:title" content="{esc(title)}"><meta property="og:description" content="{esc(desc)}">
<meta property="og:image" content="{LIVE}assets/{'rpi_class.webp' if slug=='guide' else 'week-2024-30.webp'}">
<title>{esc(title)} | GeoEpi</title>
<link rel="icon" href="assets/mark.png"><link rel="stylesheet" href="assets/theme.css">
<script defer src="assets/search-data.js"></script><script defer src="assets/site.js"></script>{scripts}
</head><body class="{slug}">
<a class="skip" href="#content">Skip to content</a>
<header class="site-head bound" id="top">
<a class="brand" href="./" aria-label="GeoEpi Hominivorax home"><img src="assets/mark.png" width="48" height="48" alt=""><span>GeoEpi <b>/</b> Hominivorax</span></a>
<nav id="navigation" aria-label="Main navigation">{links}<a href="./#cite">Cite</a></nav>
<div class="tools"><button id="search" aria-label="Search site" title="Search site">{icon()}</button><button id="menubtn" aria-expanded="false" aria-controls="navigation">Menu</button></div>
</header>
<main id="content" tabindex="-1"><span id="quarto-document-content"></span>{main}</main>
<footer><div class="bound"><div><strong>GeoEpi</strong><span>New World screwworm invasion dynamics</span></div><nav aria-label="Research links"><a href="{DOI}">Article DOI</a><a href="{OSF}">OSF archive</a><a href="{GH}">GitHub</a><a href="#top">Back to top</a></nav></div></footer>
<dialog id="finder" aria-label="Search the companion"><form method="dialog"><label for="term">Search the companion</label><button>Close</button></form><input type="search" id="term" placeholder="Try potential abundance or mesh" autocomplete="off"><p id="matches" role="status"></p><div id="results"></div></dialog>
<dialog id="viewer" aria-label="Expanded figure"><form method="dialog"><span id="view-label"></span><a id="original" target="_blank" rel="noopener">Original image</a><button>Close</button></form><div class="pan"><img id="large" alt=""></div></dialog>
<p id="notice" role="status"></p>
</body></html>'''
    (dst/(slug+'.html')).write_text(content,encoding='utf-8')
    d=html.fromstring(content)
    books.append([slug+'.html',navigation[slug],title,desc])
    for node in d.xpath('//main//section[@id]|//main//figure[@id]|//main//div[@id="cite" or @id="guide"]'):
        h=node.xpath('(.//h2|.//h3|.//figcaption)[1]')
        if not h:continue
        where=node.get('id')
        if where=='overview':continue
        label=excerpt(h[0])
        if where=='rpi-map':label='Updated RPI map · Figure 7'
        if where=='cite':label='Cite the study'
        if where=='maps': label='Weekly maps · Figure 6'
        for el in node.xpath('.//pre|.//summary|.//math|.//button|.//script|.//table|.//section'):el.drop_tree()
        words=excerpt(node)
        books.append([slug+'.html#'+where,navigation[slug],label,words[len(excerpt(h[0])):].strip() if words.startswith(excerpt(h[0])) else words])
def lesson(slug,title,desc,parts,extra=''):
    num=page_ids.index(slug)
    guide=slug=='guide'
    label='Study resources' if guide else f'R walkthrough &nbsp;·&nbsp; {num} of 4 &nbsp;·&nbsp; {navigation[slug]}'
    toc=''.join(f'<a href="#{a}">{b}</a>' for a,b,c in parts)
    chapters=''.join(f'<section id="{a}" class="chapter"><h2>{b}</h2>{c}</section>' for a,b,c in parts)
    if not guide:
        toggle='<button id="toggle" aria-pressed="false">Expand all code</button>'
        foot='<a href="guide.html#files">Data &amp; files</a>'
    else:
        toggle=''
        foot='<a href="./#cite">Cite this study</a>'
    older=page_ids[num-1]
    newer=page_ids[(num+1)%6]
    if guide: older='index';newer='simulation'
    main=f'''<div id="title-block-header" class="bound opening"><div id="overview" class="kicker">{label}</div><h1>{title}</h1><p class="intro">{desc}</p>{extra}</div>
    <div class="reading bound"><aside><div class="aside-inner"><p class="toc-label">On this page</p><nav aria-label="Page contents">{toc}</nav><div class="side-bottom">{toggle}{foot}</div></div></aside>
    <article class="chapters">{chapters}
    <nav class="pagination" aria-label="Continue reading">
    <a href="{older}.html"><small>{'Return to' if guide else 'Previous'}</small>{navigation[older]}</a>
    <a href="{newer}.html"><small>{'Start the walkthrough' if guide else 'Next'}</small>{navigation[newer]}</a>
    </nav></article></div>'''
    frame(slug,title,desc,main)
def plot(srcname,cap,alt,aid='',week=''):
    path=media/srcname
    dest=dst/srcname
    dest.parent.mkdir(exist_ok=True,parents=True)
    shutil.copyfile(path,dest)
    imsrc=srcname
    header=path.read_bytes()[:24]
    w,h=[int.from_bytes(header[i:i+4],'big') for i in [16,20]]
    tag=' id="'+aid+'"' if aid else ''
    lead=f' <a class="view-week" href="index.html?week={week}#maps">Compare weekly maps</a>' if week else ''
    return f'''<figure{tag} class="chart"><a class="enlarge" href="{imsrc}" aria-label="Enlarge figure. {esc(alt)}"><img loading="lazy" width="{w}" height="{h}" src="{imsrc}" alt="{esc(alt)}"><span>Enlarge</span></a><figcaption>{cap}{lead}</figcaption></figure>'''
def load(slug):
    global d,blocks,outs,img,formulae
    d=html.parse(str(src/(slug+'.html')))
    blocks=d.xpath('//main//details/div[contains(@class,"sourceCode")] | //main//section[@id="hpc-execution-environment"]/div[@class="sourceCode"]')
    outs=d.xpath('//main//div[contains(@class,"cell-output") and (.//table or .//pre)]')
    img=d.xpath('//main//img/@src')
    formulae=[e.text_content().strip() for e in d.xpath('//main//span[@class="math display"]')]
def code(n,lab):
    x=deepcopy(blocks[n])
    for a in x.xpath('.//a[contains(@href,"#cb")]|.//button[@class="code-copy-button"]'):a.drop_tree()
    lang="Shell" if "#!/bin/bash" in x.text_content() else "R"
    return f'<details class="chunk"><summary><span class="language">{lang}</span>{lab}</summary><div class="code-in"><button class="copy">Copy</button>{as_html(x)}</div></details>'
def result(n,lab):
    return '<details class="output"><summary>'+lab+'</summary><div class="show-output">'+as_html(outs[n])+'</div></details>'
def sub(id_,label):
    return '<h3 id="'+id_+'">'+label+'</h3>'
def eq(n,alt):
    tex=formulae[n]
    if 'begin{cases}' in tex:
        tex=tex.replace('NWS not detected or reported at location','Background point at location').replace('neighboorhood','neighborhood').replace('NWS detection reported at location','Report at location').replace('NWS detections not reported in neighborhood','No reported detections in neighborhood').replace('Sum of all NWS detections in neighborhood','Reports in neighborhood')
    ret=convert('$$'+tex+'$$',math=True)
    if '<math ' not in ret: raise ValueError('Invalid display equation')
    return f'<div class="equation" role="group" aria-label="{esc(alt)}" tabindex="0">'+ret+'</div>'
def lib():
    return '<p>The R examples use the packages and helper functions listed below. Work from the project root so the relative paths resolve.</p>'+code(0,'Load packages')+'<span id="custom-functions"></span>'+code(1,'Load project functions')
def lead(text):return '<p class="small-intro">'+text+'</p>'
def group(label,more):
    return '<div class="reading-note"><strong>'+label+'</strong><p>'+more+'</p></div>'
def p(s):return '<p>'+s+'</p>'
def files():
    x=[('byz47','Potential abundance','niche_GeoTIFF_2026-03-24.zip','Weekly GeoTIFFs'),('jvxun','Estimated spread','spread_GeoTIFF_2026-03-24.zip','Weekly GeoTIFFs'),('2aj5h','Simulated detections','sim_locations_2026-03-24.csv','Point locations'),('zsnq4','Study boundaries','study_polygons.gpkg','Spatial polygons'),('gk9db','Paper code','code_disentangling_nww_2026-10-12.zip','Version 1')]
    return '<div class="file-list">'+''.join(f'<a href="https://osf.io/uvqmw/files/{i}"><span><strong>{a}</strong><small>{c}</small></span><span>{b}</span></a>' for i,a,b,c in x)+'</div>'
frame('index','New World screwworm invasion dynamics','Compare potential abundance with reconstructed invasion intensity one week at a time. Explore the paper, public files and illustrated R walkthrough.',homepage.replace('<!-- rpi-figure -->',rpi_figure()))

load('simulation')
parts=[
('download-osf-data','Start with the public files',
p('The <a href="'+OSF+'">OSF archive</a> includes weekly maps, simulated detections, study boundaries, and the paper’s code. Open any file below to inspect it. The CSV contains the simulated point locations.')+files()+
sub('libraries','Set up the R example')+lib()+
p('The example connects to OSF and downloads files to the <code>demo</code> directory. The table records the files available when the demonstration was run.')+
code(2,'Connect to the OSF project')+result(0,'Project name')+code(3,'Download the supporting files')+result(1,'Downloaded files')+
sub('unzip-grids','Unpack the weekly grids')+code(4,'Check the file names')+result(2,'File names')+code(5,'Extract the two raster series')+
sub('spatial-polygons','Read the study boundaries')+p('The administrative boundaries give each map a geographic reference.')+code(6,'Read the GeoPackage')+result(3,'Layer information')),
('inspect-grids','Compare the two surfaces',
p('Each raster represents one week on a 25 × 25 km grid. The file names identify the year and week. The helper orders the files and reads each series as a raster stack.')+code(7,'Stack the weekly rasters')+
sub('example-potential-abundance-maps','Potential abundance')+p('Compare these two dates to see how the spatial extent of favorable conditions changes. Each cell shows modeled detections per 625 km², regardless of arrival.')+
'<div class="pairs">'+''.join('<div>'+plot(img[j],wk,'Potential abundance for '+wk)+code(8+j,'Plot '+wk)+'</div>' for j,wk in enumerate(['2024-W10','2025-W30']))+'</div>'+
sub('example-spread-maps','Estimated spread')+p('These maps show reconstructed infestation intensity for the same weeks. This series supplies the spatial weights for simulating reports.')+
'<div class="pairs">'+''.join('<div>'+plot(img[2+j],wk,'Estimated spread for '+wk)+code(10+j,'Plot '+wk)+'</div>' for j,wk in enumerate(['2024-W10','2025-W30']))+'</div>'),
('estimated-detections','Set the weekly totals',
p('The example sums cell estimates of at least one detection, then rounds the weekly sum down to a whole number. That total determines how many points the example generates for the week.')+
plot(img[4],'Weekly totals used to generate the simulated reports.','Weekly counts used in the simulation over time.','fig-estcount')+
code(12,'Calculate weekly totals')+code(13,'Plot the time series')),
('simulate-spatial-points','Simulate report locations',
p('The <a href="https://spatstat.org/">spatstat</a> example assigns each simulated point a location using the weekly spread surface. A cell with a larger weight is more likely to receive a point.')+
code(14,'Draw the simulated points')+result(4,'Simulation check')+
p('The resulting table contains projected coordinates, year, and week. The next example converts those coordinates to longitude and latitude.')+
code(15,'Inspect the point records')+result(5,'Sample projected coordinates')+code(16,'Transform the coordinates')+result(6,'Sample geographic coordinates')+
group('For the next step','If following the code, save the generated points as <code>demo/sim_locations_demo.csv</code>. The Tessellation and Response examples read this file.')+code(17,'Save the simulated locations')),
('map-points','View three example weeks',
p('The same weeks appear in Figure 6. Compare the simulated locations below with the two underlying surfaces on the maps page.')+
''.join(plot(img[5+j],wk+' · Simulated reports','Simulated point locations for '+wk,'fig-simpnt'+str(j+1),wk)+code(18+j,'Plot '+wk) for j,wk in enumerate(['2022-W10','2024-W30','2026-W02'])))]
lesson('simulation','Simulate weekly reports','The weekly maps describe intensity across a grid. This example turns those estimates into individual points so readers can follow the analysis without access to private locations.',parts,
lead('This simplified R walkthrough uses simulated data. The <a href="'+DOI+'">article</a> and <a href="https://osf.io/uvqmw/files/gk9db">archived code</a> describe the study analysis.'))
load('spatial_domain')
parts=[
('build-spatial-mesh','A mesh for the study area',
p('A triangular mesh gives the model a set of locations at which it can estimate a spatial field. In this example the study boundary and simulated points help position the vertices. The triangles can vary in size.')+
'<span id="view-mesh"></span>'+plot(img[0],'The triangular mesh spans the study area. Points show simulated reports.','Triangular mesh with the locations of simulated detections.','fig-mesh')+
group('Two spatial scales','The model uses triangles and neighborhoods of varying sizes. The published maps display predictions on a regular grid of 25 × 25 km cells.')),
('libraries','Prepare the spatial inputs',p('This example uses the boundaries and the point file saved in <a href="simulation.html#simulate-spatial-points">Simulation</a>.')+lib()+
sub('spatial-polygons','Study boundary')+p('Read the administrative polygons and simplify their outline to define the domain.')+code(2,'Read the study boundaries')+result(0,'Layer information')+code(3,'Simplify the geometry')+
sub('simulated-nws-cases','Simulated reports')+p('Project the point locations into the same coordinate system as the boundary.')+code(4,'Read and project the simulated reports')+
sub('mesh-code','Construct the triangulation')+p('The <a href="https://www.r-inla.org/home">R-INLA</a> example builds the mesh shown above.')+code(5,'Build the triangular mesh')+result(1,'Mesh vertex count')+code(6,'Plot the mesh and reports')),
('natural-neighborhoods','Define the neighborhoods',
p('Each point in the study area belongs to the nearest mesh vertex. Drawing boundaries between these areas produces a Voronoi tessellation. Each polygon defines a neighborhood for counting detections.')+code(7,'Convert mesh vertices to polygons')+
sub('plot-neighborhoods','Read the tessellation')+plot(img[1],'Neighborhood color represents geographic area. The mesh and simulated detections are overlaid for comparison.','Tessellation around the mesh vertices with neighborhoods colored by area.','fig-tess1')+code(8,'Plot the neighborhoods')+
p('The closer view removes neighborhoods over open water for clarity. Notice how several reports can fall in a single polygon.')+
plot(img[2],'A closer view of the mesh, neighborhoods, and simulated reports on land.','Close view of land neighborhoods and simulated point locations.','fig-tess2')+code(9,'Draw the closer view')),
('save-mesh-and-tesselation','Save the spatial inputs',p('The <a href="response.html">Response example</a> uses two objects from this step. The mesh defines vertex locations and the polygon layer defines where reports are counted.')+code(10,'Save the mesh and neighborhood polygons'))]
lesson('spatial_domain','Build the spatial mesh','Tessellation links point locations to areas. The mesh represents spatial variation, and the surrounding polygons provide neighborhoods for counting reports.',parts)
load('response')
parts=[
('map-response','One week, two representations',
plot(img[0],'2025-W35 · Simulated point locations on the left and total reports in each neighborhood on the right.','Simulated detections for 2025-W35 shown as locations and as counts by neighborhood.','fig-resp')+
p('The left panel preserves the locations of individual reports. The right panel combines reports within the same neighborhood. Both views describe inputs to the joint model.')+
sub('responses','How to read the two responses')+p('For the first tier, a report receives a value of 1. A background point receives a value of 0. A background point tells us where a report could have occurred, without claiming a field survey established absence.')+
eq(0,'Binary report and background coding')+p('For the second tier, the response is the number of reports in a neighborhood that week. A missing value (NA) contributes no positive count to the likelihood.')+eq(1,'Positive counts and missing observations')),
('libraries','Prepare the inputs',p('Use the simulated points from <a href="simulation.html">Simulation</a> and the mesh and neighborhood polygons from <a href="spatial_domain.html">Tessellation</a>.')+lib()+
sub('load-preprocessed-data','Read the spatial objects')+code(2,'Read the points, mesh, and polygons')+result(0,'Neighborhood layer information')+code(3,'Read the administrative boundaries')+result(1,'Boundary layer information')+code(4,'Project the simulated locations')+
sub('prepare-node-locations','Locate the mesh vertices')+p('The mesh vertices supply the background locations. The example retains locations on land.')+code(5,'Extract vertex coordinates')+code(6,'Select land locations')),
('time-expansion','Represent every week',p('Create a record for each land vertex in each week of the example. This supplies the same set of comparison locations over time.')+code(7,'Build the time index')+code(8,'Repeat the vertices by week')+result(2,'Dimensions')+code(9,'Inspect the first rows')+result(3,'First six rows')+code(10,'Inspect the final rows')+result(4,'Final six rows')),
('combine-detection-tier','Combine reports and background',
'<span id="clean-detections"></span>'+p('Give simulated reports and background points the same column structure before combining them into the first response table.')+
code(11,'Prepare the simulated reports')+code(12,'Combine the two sets of locations')+result(5,'Consistency check')+code(13,'Check the combined table')+result(6,'Dimensions')),
('aggregate-counts','Count reports by neighborhood',
p('Assign each report to a polygon and sum the reports in that polygon for the week. This produces the second response.')+code(14,'Aggregate the reports')+result(7,'Range of positive counts')+
sub('match-to-neighborhood','Locate the counts')+p('Attach the coordinates of the neighborhood centroid to its weekly count.')+code(15,'Match polygons to centroids')+result(8,'Consistency check')+
sub('draw-response','Draw the two panels')+code(16,'Prepare the spatial layers')+code(17,'Plot the two responses')+p('The resulting <a href="#map-response">paired figure</a> shows the data for one week.'))]
lesson('response','Construct the two responses','A simulated report has a point location and belongs to a neighborhood. The model uses both pieces of information to describe reporting patterns and positive counts.',parts)

load('model')
parts=[
('statistical-formulation','Fit two related processes',
p('Infestations can be easier to detect in some places than others. The reporting component includes road density and nighttime illumination as indicators of human access. The joint model uses two likelihoods for location or neighborhood <em>i</em> in week <em>t</em>.')+eq(0,'Bernoulli and negative binomial likelihoods')+
'<dl class="terms"><dt>Report occurrence</dt><dd>The Bernoulli component compares reports with background locations. Its probability depends on how those background locations were defined.</dd><dt>Positive counts</dt><dd>The negative binomial component describes variation in the recorded counts. An area offset accounts for differences in neighborhood size.</dd></dl>'+
group('The link between tiers','A scaled copy of the first spatial field enters the count model. The scale coefficient describes how much of the spatial pattern the two components share. Unmeasured differences in reporting can still affect the estimates.')),
('linear-predictors','Read the linear predictors',
p('The logit link describes report occurrence. The log link describes the expected count. Each component includes a spatial field and a weekly effect.')+
sub('report-predictor','Report occurrence')+eq(1,'Linear predictor for reports versus background')+
sub('count-predictor','Positive counts')+eq(2,'Linear predictor for counts including area and the scaled shared effect')+
'<dl class="terms"><dt>Covariates</dt><dd>Each X represents a set of covariates. The two tiers can use different predictors.</dd><dt>Spatial fields</dt><dd>ξ₁ and ξ₂ represent spatially correlated variation. The term αξ₁ carries the scaled first field into the second predictor.</dd><dt>Time and place</dt><dd>The terms <em>w</em> represent weekly variation. The term γ allows the reporting pattern to vary by administrative unit.</dd></dl>'),
('spatial-projection','Project onto the mesh','<span id="model-implementation"></span>'+p('The stochastic partial differential equation (SPDE) approach represents each spatial field on the mesh. Projection matrices connect the field to the locations in the data. Penalized complexity priors describe the spatial scales and magnitudes considered plausible before fitting.')+code(1,'Specify the fields and their weekly indices')),
('data-integration','Assemble the joint data',
p('An INLA stack pairs a response with its predictors and the matrices linking it to the spatial fields.')+sub('detection-stack','Report locations')+p('The first stack contains the report and background locations.')+code(2,'Construct the detection stack')+
sub('abundance-stack','Neighborhood counts')+p('The second stack contains the count response and the terms that connect it to both spatial fields.')+code(3,'Construct the count stack')+sub('join-data','Combine the stacks')+p('Joining the two stacks allows INLA to estimate the components together.')+code(4,'Join the data')),
('model-fitting','Specify the model fit',
p('The example uses a joint likelihood and an empirical Bayes integration strategy in INLA (integrated nested Laplace approximation).')+
sub('priors','Prior distributions')+p('The priors govern the size of random effects and the scaling of the shared field.')+code(5,'Define the priors')+
sub('formula','Model formula')+p('The <code>copy</code> term links the first spatial field to the second predictor.')+code(6,'Define the joint formula')+
sub('run-model','INLA call')+p('This excerpt illustrates the fit. The model was not run as part of rendering this walkthrough.')+code(7,'Inspect the model call')),
('hpc-execution-environment','Computing environment',
'<span id="computational-privacy-note"></span>'+p('The original analysis ran on a computing cluster. The Slurm example shows how resources were requested. Original premise locations remain confidential.')+code(0,'View the Slurm example')+
p('The <a href="https://osf.io/uvqmw/files/gk9db">paper archive</a> preserves the study code. The <a href="'+GH+'/blob/main/docs/user-workflow.md">operator guide</a> covers the maintained workflow.'))]
lesson('model','Examine the joint model','Reporting opportunity varies across geography. The model links the pattern of reports to the intensity of positive counts through a shared spatial effect.',parts,
lead('These examples illustrate the model structure using the two <a href="response.html">responses</a>.'))
parts=[
('reading','Read a pair of maps',
p('Begin with <a href="index.html?week=2024-W30#maps">week 30 of 2024</a>. The model estimated favorable conditions across large parts of the United States. For the same week the inferred distribution was concentrated in Central America.')+
'<dl class="terms"><dt>Potential abundance</dt><dd>What could local conditions support? The model estimates intensity independently of whether screwworm had arrived.</dd><dt>Estimated spread</dt><dd>Where had the invasion progressed? The reconstructed intensity describes that week’s distribution. Map color does not measure velocity.</dd><dt>Units</dt><dd>Both panels use modeled detections per 625 km² in a week. Use the legend attached to each panel.</dd></dl>'+
group('Compare across time','<a href="index.html?week=2022-W10#maps">2022-W10</a> and <a href="index.html?week=2026-W02#maps">2026-W02</a> show the early and later distributions. Figure 5 summarizes the same two quantities by latitude and week. Figure 6 restores the geography.')),
('persistence','Interpret persistence',
rpi_figure()+
p('Figure 7 and Table 6 summarize how long modeled intensity remained above the study threshold. The Reproductive Persistence Index (RPI) uses the longest uninterrupted run at each location. Under the paper’s 21-day generation assumption, three weeks count as one generation equivalent.')+
'<div class="durations"><div><strong>12 consecutive weeks</strong><div class="weeks" aria-hidden="true">'+'<i></i>'*12+'</div><span>Longest run 12 weeks · RPI 4</span></div><div><strong>Two runs of six weeks</strong><div class="weeks" aria-hidden="true">'+'<i></i>'*6+'<i class="gap"></i>'+'<i></i>'*6+'</div><span>Longest run 6 weeks · RPI 2</span></div></div>'+
p('Both examples contain 12 weeks above the threshold. A week below it breaks the second sequence. The index summarizes potential duration and cannot establish how many generations occurred.')),
('workflow','Follow the methods',
p('The walkthrough uses simulated reports to illustrate the main steps. Each page pairs a scientific explanation with the original example code.')+
'<ol class="steps"><li><a href="simulation.html">Simulation</a><span>Turn weekly intensity maps into artificial report locations.</span></li><li><a href="spatial_domain.html">Tessellation</a><span>Define the mesh and the neighborhoods around its vertices.</span></li><li><a href="response.html">Response</a><span>Represent detections as individual points and as counts within neighborhoods.</span></li><li><a href="model.html">Model</a><span>Link the reporting and count components through a shared spatial effect.</span></li></ol>'+
sub('validation','Read a validation result')+p('The first tier ranks reported locations relative to available background locations. Its presence–background AUC describes that ranking. The second tier compares predicted counts with held-out positive counts. These measures answer different questions.')),
('files','Find the study files',
p('The <a href="'+OSF+'">OSF project</a> contains the paper’s archived materials. Each link opens the record for that file, with download and version information.')+files()+
p('Original premise locations are confidential. The simulated points support the teaching examples. Use the paper for the study methods and the archived rasters to explore the published estimates.')),
('documentation','Use the current repository',
p('GitHub hosts the evolving workflow. When using that code, record the commit, inputs, and configuration. Use the archived snapshot above when referring to the paper’s code.')+
'<div class="doc-links">'+''.join(f'<a href="{GH}/blob/main/docs/{u}">{t}</a>' for u,t in [('model-workflow-overview.md','Model overview'),('interpretation-guide.md','Interpretation guide'),('validation.md','Validation methods'),('user-workflow.md','Operator guide'),('developer/model-architecture.md','Software architecture'),('README.md','Documentation index')])+'</div>'+
p('The <a href="./#cite">study citation</a> includes the authors, DOI, and citation downloads.'))]
lesson('guide','Reader’s guide and study files','Interpret the weekly maps, connect them to the paper, and find the code, spatial data, and documentation.',parts)
(assets/'search-data.js').write_text('window.pageIndex='+json.dumps(books,ensure_ascii=False)+';\n',encoding='utf-8')
# Keep the previous Quarto search endpoint current for bookmarks and older clients.
search=[{'objectID':href,'href':href,'title':section,'section':label,'text':body} for href,section,label,body in books]
(dst/'search.json').write_text(json.dumps(search,ensure_ascii=False)+'\n',encoding='utf-8')
(dst/'sitemap.xml').write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'+''.join('<url><loc>'+LIVE+('' if n=='index' else n+'.html')+'</loc></url>\n' for n in navigation)+'</urlset>\n',encoding='utf-8')
for old,current in [('home','index'),('model2','model')]:
    # The legacy model page omitted the Slurm block and combined formula and fitting.
    # Point old line links at the matching block, as the code itself has changed.
    redirect = 'const hash=location.hash;'
    if old=='model2':
        redirect = '''let hash=location.hash;
const code=/^#cb([1-6])(?:-([0-9]+))?$/.exec(hash);
if(code) hash="#cb"+(code[1]==="6" && Number(code[2])>=41 ? 8 : Number(code[1])+1);
'''
    (dst/(old+'.html')).write_text(f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><link rel="canonical" href="{LIVE if current=='index' else LIVE+current+'.html'}"><noscript><meta http-equiv="refresh" content="0;url={current}.html"></noscript><title>{navigation[current]} | GeoEpi</title></head><body><p><a href="{current}.html">Open {navigation[current]}</a></p><script>{redirect}location.replace("{current}.html"+location.search+hash)</script></body></html>''')
(assets/'citation.txt').write_text(cite+'\n',encoding='utf-8')
print(len(navigation),'pages,',len(books),'search entries,',len(list(dst.glob('*_files/figure-html/*.png'))),'tutorial figures')

with (assets/'search-data.js').open('a', encoding='utf-8') as handle:
    handle.write('window.citationText='+json.dumps(cite,ensure_ascii=False)+';\n')
subprocess.run([sys.executable,str(here/'check.py'),str(dst)],check=True)
