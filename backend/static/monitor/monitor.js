'use strict';
const $ = id => document.getElementById(id);
const safe = location.protocol === 'https:' || (location.protocol === 'http:' && ['localhost','127.0.0.1','[::1]'].includes(location.hostname));
const el = (tag, text, cls) => {
  const n = document.createElement(tag);
  if (text != null) n.textContent = text;
  if (cls) n.className = cls;
  return n;
};
const num = n => n == null ? '—' : n.toLocaleString('en-US');
const clock = ms => new Date(ms).toTimeString().slice(0,8);
const sum = (calls,k) => {
  const values = calls.map(c=>c[k]).filter(Number.isFinite);
  return values.length ? values.reduce((a,b)=>a+b,0) : null;
};
const calls = e => e.steps.filter(s=>s.provider);
const stamp = () => Math.floor(Date.now()/1000);
const labels = [
  ['/extract','প্রেসক্রিপশন স্ক্যান'], ['/classify','রিপোর্ট শনাক্তকরণ'],
  ['/market/resolve','Arogga · পণ্য অনুসন্ধান'], ['/market/quote','Arogga · দাম যাচাই'],
  ['/shopping/plan','প্যাকেটের বাজেট'], ['/report-chat','রিপোর্ট চ্যাট'],
  ['/assistant/threads','AI Chat'], ['/documents','ডকুমেন্ট'], ['/sync','তথ্য সিঙ্ক'],
  ['/state','অ্যাকাউন্টের তথ্য'], ['/knowledge','লাইব্রেরি'], ['/app-guide','App Guide']
];
const title = e => labels.find(([key])=>e.route.includes(key))?.[1] || e.route.replace('/api/','');
let token='', events=[], running=[], configured=[], selected='', timer, paused=false, start=stamp(), generation=0;
function showDetails(e) {
  const pan=$('detail');
  pan.replaceChildren();
  if(!e){pan.append(el('p','কোনো অনুরোধ বাছাই করা হয়নি।'));return;}
  pan.append(el('h3',title(e)),el('code',e.method+' '+e.route),el('p',new Date(e.created*1000).toLocaleString()+' · HTTP '+e.status+' · '+e.ms+' ms'),el('code','ID  '+e.id));
  for(const s of e.steps){
    const block=el('div',null,'step');
    block.append(el('b',s.label+(s.count==null?'':' · '+s.count)));
    if(s.provider) block.append(el('p',s.provider+' / '+s.model),el('em','Input '+num(s.input)+'   ·   Output '+num(s.output)+'   ·   Total '+num(s.total)),el('p','HTTP '+(s.status??'—')+' · '+s.ms+' ms'));
    pan.append(block);
  }
  if(!calls(e).length)pan.append(el('p','এই অনুরোধে কোনো মডেল কল রেকর্ড হয়নি।'));
}
function render(){
  const period=$('period').value, kind=$('kind').value, q=$('query').value.trim().toLowerCase();
  const since=period==='today'?new Date().setHours(0,0,0,0)/1000:period==='session'?start:0;
  const rows=events.filter(e=>{
    if(e.created<since || (q && !(JSON.stringify(e)+title(e)).toLowerCase().includes(q)))return false;
    if(kind==='model')return calls(e).length;
    if(kind==='scan')return /documents|ocr-pilot/.test(e.route);
    if(kind==='rag')return e.steps.some(s=>/RAG|BM25|sources|excerpts|chunks/.test(s.label));
    if(kind==='cart')return /market|shopping/.test(e.route);
    if(kind==='failed')return e.status>=400 || calls(e).some(c=>!c.status||c.status>=400);
    return true;
  });
  const all=rows.flatMap(calls), known=all.filter(c=>c.total!=null).length;
  const anyModelCalls = events.some(e => calls(e).length > 0);
  $('show-models').hidden = !token || !anyModelCalls;
  if (!token) {
    $('token-help').textContent = 'টোকেন দেখতে ফোনের Med.ai অ্যাকাউন্টে সাইন ইন করুন।';
  } else if (!anyModelCalls) {
    $('token-help').textContent = 'এই অ্যাকাউন্টে এখনো AI কলের রেকর্ড নেই। ফোনের AI Chat-এ নতুন সাধারণ প্রশ্ন পাঠিয়ে উত্তর আসা পর্যন্ত অপেক্ষা করুন।';
  } else if (!all.length) {
    $('token-help').textContent = 'বর্তমান ফিল্টারে AI কল নেই। সব AI কল দেখুন।';
  } else if (!known) {
    $('token-help').textContent = 'AI কলের রেকর্ড আছে। এই কলগুলোর মোট টোকেন প্রোভাইডার জানায়নি।';
  } else {
    $('token-help').textContent = '';
  }
  $('metrics').replaceChildren();
  for(const [label,n] of [['মোট টোকেন',num(sum(all,'total'))],['মডেল কল',all.length],['টোকেনের হিসাব পাওয়া গেছে',known+' / '+all.length],['অনুরোধ',rows.length]]){
    const box=el('div',label);box.append(el('strong',n));$('metrics').append(box);
  }
  const groups=new Map();
  all.forEach(c=>{const key=c.provider+' / '+c.model;if(!groups.has(key))groups.set(key,[]);groups.get(key).push(c);});
  $('models').replaceChildren();
  for(const [key,items] of groups){
    const row=el('tr');
    for(const v of [key,items.length,...['input','output','total'].map(k=>num(sum(items,k))),items.filter(c=>c.total!=null).length+' / '+items.length])row.append(el('td',v));
    $('models').append(row);
  }
  const active=rows.find(e=>e.id===selected) || rows[0];
  const list=$('list'), previous=list.scrollTop;
  list.replaceChildren();
  if(!rows.length)list.append(el('p',token?'এই ফিল্টারে কোনো রেকর্ড নেই। ফোনে নতুন কাজ করে দেখুন।':'কার্যক্রম দেখতে সংযোগ করুন।','empty'));
  for(const e of rows){
    const b=el('button'), desc=el('div');
    b.setAttribute('aria-pressed',String(e===active));
    const m=calls(e);
    desc.append(el('b',title(e)),el('span',(m[0]?.model || e.method+' '+e.route)+' · '+e.ms+' ms'));
    b.append(el('time',clock(e.created*1000)),desc,el('strong',e.status>=400?'HTTP '+e.status:m.length?num(sum(m,'total'))+' tok':'API',e.status>=400?'fail':'tag'));
    b.onclick=()=>{selected=e.id;render();$('detail').scrollTop=0;};
    list.append(b);
  }
  if(selected) list.scrollTop=previous;
  showDetails(active);
  $('running').replaceChildren(...running.filter(t=>!events.some(e=>e.id===t.id)).map(t=>el('div','চলছে · '+title(t)+' · '+(t.steps.at(-1)||t.method))));
  $('configured').replaceChildren(...configured.map(m=>el('p',m.task+' · '+m.provider+' / '+m.model)));
  if(!configured.length)$('configured').append(el('p','সার্ভার থেকে মডেলের তালিকা পাওয়া যায়নি।'));
}
async function request(path,opts={}){
  const r=await fetch('/api/'+path,{...opts,headers:{...opts.headers,...(token?{Authorization:'Bearer '+token}:{})},cache:'no-store',signal:AbortSignal.timeout(30000)});
  if(!r.ok)throw Error(String(r.status));
  return r.status===204?null:r.json();
}
function stop(){
  clearTimeout(timer);generation++;
  token=selected='';paused=false;events=[];running=[];configured=[];
  $('account').hidden=true;
  $('account').textContent='';
  $('query').value='';$('stamp').textContent='';
  $('pause').hidden=$('out').hidden=true;$('connect').hidden=false;
  $('status').textContent='Offline';$('status').className='';$('mode').textContent='—';
  $('notice').textContent='ফোনের একই অ্যাকাউন্টে সাইন ইন করুন।';
  render();
}
async function refresh(){
  if(!token||paused)return;
  const ticket=generation;
  try {
    const d=await request('ai-usage?after='+encodeURIComponent(events[0]?.id||''));
    if(ticket!==generation)return;
    if(d.reset || d.events.length || running.length || d.running.length || JSON.stringify(configured)!==JSON.stringify(d.configured)){
      events=d.reset?d.events:[...d.events,...events].slice(0,500);
      running=d.running;configured=d.configured;render();
    }
    $('stamp').textContent='আপডেট · '+clock(Date.now());
    $('status').textContent='LIVE';$('status').className='live';$('mode').textContent='API';
    $('notice').textContent='এই অ্যাকাউন্টের সার্ভার অনুরোধ · প্রতি ৩ সেকেন্ডে আপডেট';
  } catch(err){
    if(ticket!==generation)return;
    if(err.message==='401'){stop();$('notice').textContent='সেশনের মেয়াদ শেষ। আবার সাইন ইন করুন।';return;}
    $('status').textContent='Offline';$('status').className='';
    $('notice').textContent=err.message==='404'?'এই সার্ভারে মনিটর চালু নেই।':'সংযোগ বিচ্ছিন্ন। আগের হিসাব দেখাচ্ছে। আবার চেষ্টা চলছে।';
  } finally {
    if(ticket===generation&&token&&!paused)timer=setTimeout(refresh,3000);
  }
}
$('credentials').onsubmit=async ev=>{
  ev.preventDefault();if(!safe)return;
  $('error').textContent='';$('fields').disabled=true;
  const email = $('email').value.trim().toLowerCase();
  const body=JSON.stringify({email,password:$('password').value});
  $('password').value='';
  try{
    const d=await request('auth/login',{method:'POST',headers:{'Content-Type':'application/json'},body});
    token=d.token;start=stamp();$('login').close();$('connect').hidden=true;
    $('account').textContent = 'এই অ্যাকাউন্টের হিসাব · ' + email;
    $('account').hidden = false;
    $('pause').hidden=$('out').hidden=false;$('pause').textContent='বিরতি';refresh();
  }catch(e){$('error').textContent=e.message==='401'?'ইমেইল বা পাসওয়ার্ড মেলেনি।':'সাইন ইন করা যায়নি। সার্ভার যাচাই করুন।';}
  finally{$('fields').disabled=false;}
};
$('pause').onclick=()=>{
  paused=!paused;generation++;clearTimeout(timer);
  $('pause').textContent=paused?'আবার চালান':'বিরতি';
  $('status').textContent=paused?'Paused':'Connecting';$('status').className='';
  $('notice').textContent=paused?'আপডেট বন্ধ আছে।':'সংযোগ হচ্ছে…';
  if(!paused){selected='';refresh();}
};
$('out').onclick=async()=>{
  const logout=request('auth/logout',{method:'POST'});stop();
  try{await logout;}catch{if(!token)$('notice').textContent='এই পেজ থেকে সাইন আউট হয়েছে। সার্ভারের সেশন বাতিল নিশ্চিত হয়নি।';}
};
$('fields').hidden=!safe;$('offline').hidden=safe;
$('connect').onclick=()=>$('login').showModal();
$('guide').onclick=()=>$('help').showModal();
$('config').onclick=()=>$('registry').showModal();
$('show-models').onclick=()=>{
  $('period').value='all';
  $('kind').value='model';
  $('query').value='';
  selected='';
  render();
};
document.querySelectorAll('.close').forEach(b=>b.onclick=()=>b.closest('dialog').close());
for(const id of ['period','kind','query'])$(id).oninput=()=>{selected='';render();};
stop();
