(async () => {
  const $ = id => document.getElementById(id);
  let sequence;
  try {
    sequence = await window.loadWeeklyMaps();
  } catch (error) {
    console.error(error);
    document.getElementById('fallback').hidden=false;
    return;
  }
  const panels = [$('potential'),$('spread')];
  const buffer = document.createElement('canvas');
  buffer.width=1280;
  buffer.height=720;
  const brush=buffer.getContext('2d');
  let current=-1, goal=133, busy=false, playing=false, timer=0;
  const examples=[
    {week:9, panel:'A', text:'In early 2022, potential abundance extended through much of Central America. The estimated invasion was concentrated near Panama.'},
    {week:133, panel:'B', text:$('observation').textContent},
    {week:209, panel:'C', text:'By early 2026, the estimated invasion extended into southern Mexico. Potential abundance had contracted across much of the north.'}
  ];
  let example=examples[1];
  function date(n){return (2022+Math.floor(n/52))+'-W'+String(n%52+1).padStart(2,'0')}
  // Keep each dated example readable until the next featured week. The map's
  // week, slider, accessible description and pressed button always track the frame.
  function showExample(n){
    let next=examples[0];
    for(const item of examples)if(item.week<=n)next=item;
    if(next===example)return;
    example=next;
    $('example-panel').textContent='Figure 6'+example.panel;
    $('example-week').textContent='Show '+date(example.week);
    $('example-week').href='?week='+date(example.week)+'#maps';
    $('observation').textContent=example.text;
  }
  function stop(){
    playing=false;
    clearTimeout(timer);
    $('play').textContent=current===211?'Replay':'Play';
  }
  function schedule(){
    clearTimeout(timer);
    if(!playing)return;
    if(current===211){stop();return}
    timer=setTimeout(()=>{request(current+1)},300);
  }
  function update(){
    const d=date(current);
    showExample(current);
    $('shown').textContent=d;
    $('range').value=current;
    $('range').setAttribute('aria-valuetext',d);
    const note=current===example.week?' '+example.text:'';
    $('plate').setAttribute('aria-label','Potential abundance and estimated spread for '+d+'.'+note);
    $('plate').dataset.frame=current;
    $('prev').disabled=current===0;
    $('next').disabled=current===211;
    $('play').textContent=playing?'Pause':current===211?'Replay':'Play';
    document.querySelectorAll('[data-week]').forEach(b=>b.setAttribute('aria-pressed',String(current===Number(b.dataset.week))));
  }
  function loadStill(n){
    const image=new Image();
    image.src=sequence[n].url;
    return image.decode().then(()=>image);
  }
  async function request(n){
    goal=Math.min(211,Math.max(0,n));
    if(busy)return;
    busy=true;
    try{
      let cached=current;
      while(cached!==goal){
        const selected=goal;
        let k=selected;
        while(k>0&&!sequence[k].key) k--;
        const from=cached>=k&&cached<selected?cached+1:k;
        if(from===k)brush.clearRect(0,0,1280,720);
        for(let i=from;i<=selected;i++){
          const frame=await loadStill(i);
          brush.drawImage(frame,0,0);
          cached=i;
          if(goal!==selected)break;
        }
      }
      current=goal;
      panels.forEach((c,i)=>{
        const ctx=c.getContext('2d');
        ctx.clearRect(0,0,c.width,c.height);
        ctx.drawImage(buffer,i?-656:0,0);
      });
      update();
      $('plate').classList.add('ready');
      $('player').hidden=false;
      $('shortcuts').hidden=false;
      schedule();
    } catch(e) {
      stop();
      $('plate').classList.remove('ready');
      $('player').hidden=true;
      $('fallback').hidden=false;
      $('shortcuts').hidden=true;
      showExample(133);
      $('plate').setAttribute('aria-label','Static view of 2024-W30. '+example.text);
      console.error(e);
    } finally {busy=false}
  }
  function seek(n){stop();request(n)}
  $('example-week').addEventListener('click',e=>{
    if(e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;
    e.preventDefault();
    seek(example.week);
    $('maps').focus({preventScroll:true});
    $('maps').scrollIntoView({block:'start'});
  });
  document.querySelectorAll('[data-week]').forEach(b=>b.addEventListener('click',()=>seek(+b.dataset.week)));
  $('range').addEventListener('input',e=>seek(+e.target.value));
  $('prev').addEventListener('click',()=>seek(goal-1));
  $('next').addEventListener('click',()=>seek(goal+1));
  $('play').addEventListener('click',()=>{
    if(playing){stop();return}
    playing=true;
    $('play').textContent='Pause';
    request(current>=211?0:current+1);
  });
  document.addEventListener('visibilitychange',()=>{if(document.hidden)stop()});
  document.querySelectorAll('a[href^="#"]').forEach(a=>a.addEventListener('click',stop));
  const key=new URLSearchParams(location.search).get('week');
  const initial=Array.from({length:212},(_,i)=>date(i)).indexOf(key);
  request(initial===-1?133:initial);
  document.addEventListener('openpanel',stop);
})();
