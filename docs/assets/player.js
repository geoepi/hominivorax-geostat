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
  const insight={
    9:'In early 2022, potential abundance extends through much of Central America. The estimated invasion is concentrated near Panama.',
    133:'In mid-2024, favorable conditions extend far into the United States. The estimated invasion is still concentrated in Central America.',
    209:'By early 2026, the estimated invasion extends into southern Mexico. Potential abundance has contracted across much of the north.'
  };
  const fallback='Look for places where potential abundance is high while estimated spread remains low. Local conditions alone cannot establish arrival.';
  function date(n){return (2022+Math.floor(n/52))+'-W'+String(n%52+1).padStart(2,'0')}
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
    const d=date(current), label=insight[current] || fallback;
    $('shown').textContent=d;
    $('range').value=current;
    $('range').setAttribute('aria-valuetext',d);
    $('observation').textContent=label;
    $('plate').setAttribute('aria-label','Paired maps for '+d+'. '+label);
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
      $('observation').textContent='Static view of 2024-W30. '+insight[133];
      $('plate').setAttribute('aria-label',insight[133]);
      console.error(e);
    } finally {busy=false}
  }
  function seek(n){stop();request(n)}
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
