const MOODS = {
  Happy:{file:'happy.webp',symbol:'☀',line:'I feel great! Nothing is burning.'},
  Tired:{file:'tired.webp',symbol:'☾',line:'The workload is wearing me out.'},
  Hungry:{file:'hungry.webp',symbol:'♨',line:'My storage is getting full. Feed me some free space!'},
  Feverish:{file:'feverish.webp',symbol:'♨',line:'It is getting hot in here!'},
  Scared:{file:'scared.webp',symbol:'!',line:'I noticed a security event. Let us check it carefully.'},
  Worried:{file:'worried.webp',symbol:'?',line:'I think trouble may be coming soon.'},
  Sleeping:{file:'sleeping.webp',symbol:'☾',line:'Everything is quiet. Time for a little nap.'}
};
const $ = id => document.getElementById(id);
const numeric = v => v !== undefined && v !== null && v !== '' && v !== 'NA' && Number.isFinite(Number(v));
const number = (v, digits=1, suffix='') => numeric(v) ? `${Number(v).toFixed(digits)}${suffix}` : '—';
const clamp = n => Math.max(0, Math.min(100, Number(n)||0));
let latestStatus = null, historyRows = [], alertRows = [];

function setMetric(id, barId, value, suffix='%') {
  $(id).textContent = number(value, 1, suffix);
  if (barId) $(barId).style.width = `${clamp(value)}%`;
}
function formatBytes(value) {
  if (!numeric(value)) return '—';
  let n=Number(value), units=['B','KB','MB','GB','TB'], i=0;
  while(n>=1024 && i<units.length-1){n/=1024;i++;}
  return `${n.toFixed(i===0?0:1)} ${units[i]}`;
}
function setMood(mood, sentence) {
  const info=MOODS[mood]||MOODS.Happy;
  $('main-pet').src=`assets/${info.file}`;
  $('main-pet').alt=`${mood} 3D Football Legend SysPet mascot`;
  $('mood-name').textContent=mood||'Happy';
  $('mood-symbol').textContent=info.symbol;
  $('mood-sentence').textContent=sentence||info.line;
  document.querySelectorAll('.mood-tile').forEach(tile=>tile.classList.toggle('selected',tile.dataset.mood===mood));
}
function renderMoodGallery(current) {
  $('mood-gallery').innerHTML=Object.entries(MOODS).map(([mood,info])=>`
    <div class="mood-tile ${mood===current?'selected':''}" data-mood="${mood}">
      <div class="mood-image"><img src="assets/${info.file}" alt="${mood} football legend expression" loading="lazy"></div>
      <span>${mood}</span>
    </div>`).join('');
}
function renderAlerts(alerts) {
  const items=(alerts||[]).slice(-5).reverse();

  const classify=a=>{
    const parts=String(a).split('|').map(x=>x.trim());
    const severity=(parts[1]||'INFO').toUpperCase();
    return {
      timestamp:parts[0]||'—',
      severity,
      event:parts[2]||'System event',
      message:parts.slice(3).join(' | ')||'No additional details.'
    };
  };

  $('dashboard-alerts').innerHTML=items.length
    ?items.map(a=>{
      const x=classify(a);
      const kind=x.severity.toLowerCase();
      return `<li><i class="alert-dot ${kind}"></i><span><b>${escapeHTML(x.severity)}</b> · ${escapeHTML(x.message)}</span></li>`;
    }).join('')
    :'<li class="empty">No alerts recorded.</li>';

  $('all-alerts').innerHTML=(alerts||[]).slice().reverse().map(a=>{
    const x=classify(a);
    const kind=x.severity.toLowerCase();
    return `<li class="alert-entry ${kind}">
      <div class="alert-entry-top">
        <span class="severity-badge ${kind}">${escapeHTML(x.severity)}</span>
        <time>${escapeHTML(x.timestamp)}</time>
      </div>
      <strong>${escapeHTML(x.event)}</strong>
      <p>${escapeHTML(x.message)}</p>
    </li>`;
  }).join('')||'<li class="empty">No alerts recorded.</li>';

  $('alert-count').textContent=String((alerts||[]).length);
}
function escapeHTML(s){return String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));}
function renderHistory(rows) {
  const data=(rows||[]).slice().reverse();
  $('history-body').innerHTML=data.length?data.map(r=>`<tr><td>${escapeHTML(r.timestamp||'—')}</td><td>${number(r.cpu_pct,1,'%')}</td><td>${number(r.mem_pct,1,'%')}</td><td>${number(r.disk_pct,1,'%')}</td><td>${number(r.load1,2)}</td><td>${number(r.disk_free_gb,1)} GB</td></tr>`).join(''):'<tr><td colspan="6" class="empty">No measurements available yet.</td></tr>';

  const now=Date.now();
  const recent=(rows||[]).filter(r=>{
    const t=Date.parse(r.timestamp);
    return Number.isFinite(t) && now-t>=0 && now-t<=3600000;
  });

  const average=key=>{
    const values=recent.map(r=>Number(r[key])).filter(Number.isFinite);
    return values.length ? (values.reduce((a,b)=>a+b,0)/values.length).toFixed(1)+'%' : 'N/A';
  };

  $('history-summary').innerHTML=[
    ['CPU AVERAGE',average('cpu_pct'),'▦'],
    ['MEMORY AVERAGE',average('mem_pct'),'▤'],
    ['DISK AVERAGE',average('disk_pct'),'▣']
  ].map(([label,value,icon])=>`<div class="history-stat"><span>${icon}</span><small>${label}</small><strong>${value}</strong><em>${recent.length} readings · last hour</em></div>`).join('');
}
function renderReport(rows) {
  const fields=[['CPU','cpu_pct','%'],['Memory','mem_pct','%'],['Disk','disk_pct','%'],['Load','load1',''],['Temperature','temp_c',' °C']];
  const stats=fields.map(([name,key,unit])=>{const values=(rows||[]).map(r=>r[key]).filter(numeric).map(Number);return {name,unit,values};});
  $('report-stats').innerHTML=`<div><small>MEASUREMENTS AVAILABLE</small><strong>${(rows||[]).length}</strong></div><div><small>LAST READING</small><strong>${rows?.length?escapeHTML(rows[rows.length-1].timestamp||'—'):'—'}</strong></div>`;
  $('report-body').innerHTML=stats.map(s=>`<tr><td>${s.name}</td><td>${s.values.length?Math.min(...s.values).toFixed(1)+s.unit:'Not available'}</td><td>${s.values.length?(s.values.reduce((a,b)=>a+b,0)/s.values.length).toFixed(1)+s.unit:'Not available'}</td><td>${s.values.length?Math.max(...s.values).toFixed(1)+s.unit:'Not available'}</td></tr>`).join('');
}
function drawChart(rows) {
  const canvas=$('history-chart'), rect=canvas.getBoundingClientRect(), dpr=window.devicePixelRatio||1;
  if(!rect.width)return;
  canvas.width=Math.floor(rect.width*dpr);canvas.height=Math.floor(150*dpr);
  const ctx=canvas.getContext('2d');ctx.scale(dpr,dpr);
  const w=rect.width,h=150,p={l:34,r:12,t:10,b:23},cw=w-p.l-p.r,ch=h-p.t-p.b;
  ctx.clearRect(0,0,w,h);ctx.font='10px Manrope, sans-serif';ctx.fillStyle='#a9a9b6';ctx.strokeStyle='rgba(255,255,255,.10)';
  [0,25,50,75,100].forEach(v=>{const y=p.t+ch-(v/100)*ch;ctx.beginPath();ctx.moveTo(p.l,y);ctx.lineTo(w-p.r,y);ctx.stroke();ctx.fillText(v+'%',2,y+3);});
  const series=[['cpu_pct','#54e58a'],['mem_pct','#43c9f2'],['disk_pct','#f4b94f']];
  series.forEach(([key,color])=>{const vals=(rows||[]).map(r=>numeric(r[key])?clamp(r[key]):null);if(!vals.length)return;ctx.beginPath();let started=false;vals.forEach((v,i)=>{if(v===null)return;const x=p.l+(vals.length===1?0:i/(vals.length-1))*cw,y=p.t+ch-(v/100)*ch;if(!started){ctx.moveTo(x,y);started=true;}else ctx.lineTo(x,y);});ctx.strokeStyle=color;ctx.lineWidth=2.3;ctx.stroke();});
}
function renderStatus(d) {
  latestStatus=d;const x=d.latest||{};setMood(d.mood,d.sentence);
  setMetric('cpu','cpu-bar',x.cpu_pct);setMetric('mem','mem-bar',x.mem_pct);setMetric('disk','disk-bar',x.disk_pct);
  $('load').textContent=number(x.load1,2);$('temp').textContent=numeric(x.temp_c)?number(x.temp_c,1,' °C'):number(x.swap_pct,1,'%');
  $('temp-label').textContent=numeric(x.temp_c)?'CPU temperature':'Swap used · VM extra metric';
  $('free').textContent=number(x.disk_free_gb,1,' GB');$('network').textContent=`${formatBytes(x.net_rx_bytes)} / ${formatBytes(x.net_tx_bytes)}`;
  $('updated').textContent=x.timestamp?`Last measurement · ${x.timestamp} UTC`:'Waiting for first measurement…';
  const pred=d.prediction||{},risk=!!pred.risk;
  $('forecast-status').innerHTML=`<span class="status-orb ${risk?'risk':''}"></span><strong>${pred.status==='ok'?(risk?'Potential risk':'Stable'):'Pending'}</strong>`;
  $('forecast').textContent=pred.reason||'Waiting for enough history.';
}
async function getJSON(url){const r=await fetch(url,{cache:'no-store'});if(!r.ok)throw new Error(`${url}: ${r.status}`);return r.json();}
async function refresh(){
  try{const [status,history,alerts]=await Promise.all([getJSON('/api/status'),getJSON('/api/history'),getJSON('/api/alerts')]);
    renderStatus(status);historyRows=history.rows||[];alertRows=alerts.alerts||status.alerts||[];
    renderAlerts(alertRows);renderHistory(historyRows);renderReport(historyRows);drawChart(historyRows);
    if(!$('mood-gallery').children.length)renderMoodGallery(status.mood);
    $('updated').classList.remove('offline');
  }catch(err){$('updated').textContent='Cannot reach SysPet data service · retrying';$('updated').classList.add('offline');}
}
function navigate(view){document.querySelectorAll('.view').forEach(v=>v.classList.toggle('active',v.id===`view-${view}`));document.querySelectorAll('.nav-link').forEach(b=>b.classList.toggle('active',b.dataset.view===view));const titles={dashboard:"Football Legend's Dashboard",history:'Measurement History',alerts:'System Alerts',report:'Last-hour Report',about:'About SysPet'};$('page-title').textContent=titles[view]||titles.dashboard;if(view==='dashboard')drawChart(historyRows);}
document.querySelectorAll('[data-view]').forEach(el=>el.addEventListener('click',()=>navigate(el.dataset.view)));
function tick(){ $('clock').textContent=new Date().toLocaleTimeString(); }
renderMoodGallery('Happy');tick();setInterval(tick,1000);refresh();setInterval(refresh,3000);window.addEventListener('resize',()=>drawChart(historyRows));
