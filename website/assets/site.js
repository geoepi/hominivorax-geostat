(() => {
  'use strict';
  const $=id=>document.getElementById(id);
  const all=sel=>Array.from(document.querySelectorAll(sel));
  document.body.classList.add('enhanced');
  const menu=$('menubtn'), nav=$('navigation');
  function fold(flag){
    menu.setAttribute('aria-expanded',flag?'true':'false');
    nav.classList.toggle('expanded',flag);
  }
  menu.addEventListener('click',()=>fold(!nav.classList.contains('expanded')));
  document.addEventListener('click',e=>{if(!menu.contains(e.target))fold(false)});
  const search=$('finder'), term=$('term'), results=$('results');
  function render(){
    const keywords=term.value.toLowerCase().trim().split(/\s+/).filter(Boolean);
    let found=window.pageIndex.map(row=>{
      const [link,section,name,description]=row;
      const title=(section+' '+name).toLowerCase();
      const context=(title+' '+description).toLowerCase();
      return {link,section,name,rank:keywords.reduce((a,b)=>a+Number(title.includes(b)),0),keep:keywords.length?keywords.every(k=>context.includes(k)):!link.includes('#')};
    }).filter(row=>row.keep).sort((a,b)=>b.rank-a.rank);
    results.replaceChildren();
    $('matches').textContent=keywords.length?(found.length?found.length+(found.length===1?' result':' results'):'No matches. Try a shorter search.'): 'Browse the site';
    found.forEach(({link,section,name})=>{
      let a=document.createElement('a'),label=document.createElement('small'),heading=document.createElement('strong');
      a.href=link;label.textContent=section;heading.textContent=name;
      a.append(label,heading);a.addEventListener('click',()=>search.close());
      results.append(a);
    });
  }
  function openSearch(){
    if(search.open||$('viewer').open)return;
    document.dispatchEvent(new Event('openpanel'));
    term.value='';render();search.showModal();term.focus()
  }
  $('search').addEventListener('click',openSearch);
  term.addEventListener('input',render);
  term.addEventListener('keydown',e=>{if(e.key==='Enter'&&results.firstChild){e.preventDefault();results.firstChild.click()}});
  document.addEventListener('keydown',e=>{
    if(e.key==='Escape'&&nav.classList.contains('expanded')){fold(false);menu.focus()}
    if(e.key==='/'&&!e.ctrlKey&&!e.metaKey&&!e.altKey&&document.activeElement!==term){e.preventDefault();openSearch()}
  });
  const viewer=$('viewer');
  for(let a of all('.enlarge')){
    a.addEventListener('click',e=>{
      if(e.metaKey||e.ctrlKey||e.shiftKey||typeof viewer.showModal!=='function')return;
      e.preventDefault();
      const original=a.querySelector('img');
      $('large').src=original.src;$('large').alt=original.alt;
      $('original').href=a.href;
      $('view-label').textContent=original.alt;
      viewer.classList.remove('actual'); viewer.showModal();
      const el=viewer.querySelector('.pan');el.scrollTo(0,0);
    });
  }
  $('large').addEventListener('click',()=>viewer.classList.toggle('actual'));
  for(let d of [viewer,search])d.addEventListener('click',e=>{if(e.target===d){
    let r=d.getBoundingClientRect();
    if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)d.close();
  }});
  const toggle=$('toggle'), chunks=all('details.chunk');
  function sync(){
    if(!toggle)return;
    const on=chunks.every(d=>d.open);
    toggle.textContent=on?'Collapse all code':'Expand all code';toggle.setAttribute('aria-pressed',String(on));
  }
  if(toggle)toggle.addEventListener('click',()=>{
    let on=toggle.getAttribute('aria-pressed')!=='true';
    chunks.forEach(d=>d.open=on);sync();
  });
  chunks.forEach(d=>d.addEventListener('toggle',sync));
  let time;
  async function copy(str){
    let ok=false;
    try{await navigator.clipboard.writeText(str);ok=true}catch{}
    if(!ok){
      let field=document.createElement('textarea');
      field.value=str;field.style.cssText='position:fixed;top:0;left:0;opacity:0';
      document.body.append(field);
      field.focus({preventScroll:true});field.select();
      try{ok=document.execCommand('copy')}catch{}
      field.remove()
    }
    $('notice').textContent=ok?'Copied to clipboard':'Select the text and use Copy.';
    clearTimeout(time);time=setTimeout(()=>$('notice').textContent='',2400);
  }
  all('.copy').forEach(b=>b.addEventListener('click',()=>copy(b.parentElement.querySelector('pre code').textContent)));
  const citeButton=document.querySelector('[data-copy="citation"]');
  if(citeButton)citeButton.addEventListener('click',()=>copy(window.citationText));
  const toc=all('.aside-inner nav a');
  if(toc.length){
    const targets=toc.map(a=>$(a.hash.slice(1)));
    function currentSection(){
      const top=targets.filter(t=>t&&t.getBoundingClientRect().top<145).length;
      const last=window.scrollY+window.innerHeight>=document.documentElement.scrollHeight-8;
      toc.forEach((a,i)=>{if(i===(last?toc.length-1:Math.max(0,top-1)))a.setAttribute('aria-current','location');else a.removeAttribute('aria-current')});
    }
    window.addEventListener('scroll',currentSection,{passive:true});currentSection();
  }
  function reveal(){
    const node=$(location.hash.slice(1));
    if(!node)return;
    const detail=node.closest('details');
    if(detail){detail.open=true;node.scrollIntoView()}
  }
  window.addEventListener('hashchange',reveal);reveal();
  let printState=[];
  window.addEventListener('beforeprint',()=>{printState=chunks.filter(d=>!d.open);chunks.forEach(d=>d.open=true)});
  window.addEventListener('afterprint',()=>printState.forEach(d=>d.open=false));
})();
