'use strict';
// 在浏览器内存里演示；不取系统时钟，不读写应用文件、个人剪贴板或账号。
const stage = document.querySelector('#stage');
const viewer = document.querySelector('#original');
const wide = matchMedia('(min-width:980px)');
const phoneWidth = matchMedia('(max-width:670px)');
const SCREENS = {home:'概览',entry:'记一笔',bills:'明细',stats:'统计',empty:'空账本'};
const NAMES = ['生活开支','一日三餐','金融家庭','医疗其他'];
const names = THEMES.map(t=>t.name);
const week = '日一二三四五六';
const weekDay = d => week[new Date(2026,11,d).getDay()];
const today = 27, remainingDays = 31-today+1;
const dateLabel = d => d===today?'今天':d===today-1?'昨天':d>0?`12月${d}日`:'11月29日';
const dict = new Map();
CATALOG.forEach(([group,leaves],g)=>leaves.forEach(([name,svg],pos)=>dict.set(name, {group,g,pos,svg,bucket:[1,3].includes(g)?0:g===0?1:[4,8].includes(g)?2:3,income:g>=16})));
const sum=(rows,inc=false)=>rows.reduce((n,r)=>n+(r.income===inc?r.cents:0),0);
const esc=v=>String(v).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const category=(name,size=24)=>dict.get(name).svg.replace(/width="18" height="18"/,`width="${size}" height="${size}" aria-hidden="true"`).replace(/#[\dA-F]{6}/gi,'var(--icon-fill)');
const finance = cents => (Math.abs(cents)/100).toLocaleString('en-US',{minimumFractionDigits:2,maximumFractionDigits:2});
const money = n => hide?'¥••••':`${n<0?'−':''}¥${finance(n)}`;
const signed = row => hide?'¥••••':`${row.income?'+':'−'}¥${finance(row.cents)}`;
const amount = n => n===null?'未设置':`<span class="num${Math.abs(n)>=10000000?' long':''}">${money(n)}</span>`;
function big(n){
 const [yuan,fen]=finance(n).split('.');return `<span class="big${yuan.length>6?' long':''}"><span class="unit">${n<0?'−':''}¥</span>${hide?'••••':`${yuan}<span class="fraction">.${fen}</span>`}</span>`;
}
const iconBtn=(action,name,label,size=19)=>`<button data-do="${action}" class="circle" aria-label="${label}" title="${label}">${ic(name,size)}</button>`;
const selected=(flag)=>`aria-pressed="${!!flag}" class="${flag?'on':''}"`;
const tabs=(choices,active,prefix,css='')=>`<div class="tabs ${css}">${Object.entries(choices).map(([k,label])=>`<button data-do="${prefix}:${k}" ${selected(active===k)}>${label}</button>`).join('')}</div>`;
const swatches=t=>`<span class="swatch" aria-hidden="true">${t.swatch.map(c=>`<i style="--sw:${c}"></i>`).join('')}</span>`;
const initialRows=()=>SAMPLE.map(([day,time,cat,cents,note],id)=>({id,day,time,cat,cents,note,income:dict.get(cat).income}));
const defaultDraft=()=>({cat:'晚餐',income:false,day:today,group:-1,value:'',note:'',id:null,replace:false});
let rows=initialRows(),budget=500000, draft=defaultDraft(),queue=[],sequence=100;
let mode='design', kind=0, page='home', focused=false, emptyDemo=false, hide=false, journal=today, pulse=today;
let scope='month',direction='all',keyword='',from='home',editFrom='home',modal='',selectedId=0,notice='',notificationTimer;
let statusMessage='', statusTimer, originPage='home';
const month=()=>rows.filter(r=>r.day>0);
const forDay=d=>rows.filter(r=>r.day===d);
const expense=()=>sum(month());
const income=()=>sum(month(),true);
const days=()=>new Set(month().map(r=>r.day)).size;
const common=['中餐','晚餐','超市购物','早餐','地铁','买菜','房租','饮料酒水','电影','衣裤鞋帽','打车','运动'];
const fresh=['早餐','中餐','晚餐','日常用品','买菜','打车','零食','医疗','地铁','水果','超市购物','手机话费'];
const byTime=(a,b)=>b.day-a.day||b.time.localeCompare(a.time)||b.id-a.id;
const dayValues=()=>Array.from({length:7},(_,i)=>({d:today-6+i,n:sum(forDay(today-6+i))}));
const buckets=()=>NAMES.map((name,i)=>({name,i,rows:month().filter(r=>!r.income&&dict.get(r.cat).bucket===i)})).map(x=>({...x,n:sum(x.rows)})).sort((a,b)=>b.n-a.n||a.i-b.i);
console.assert(month().length===36 && days()===27 && expense()===351180 && income()===858000 && sum(rows)===536180,'账目月份与收支');
console.assert(dayValues().reduce((s,x)=>s+x.n,0)===56390&&sum(forDay(today))===5250,'本周与今天');
console.assert(buckets().map(x=>x.n).join()==='193700,64900,48680,43900' && budget-expense()===148820,'分类与预算');
const labels={...SCREENS,settings:'设置',detail:'账单详情'};
function header(i,title='家庭账本'){
  return `<div class="overview-head"><button class="account" data-do="settings">${ic(i===4?'bills':'book',21)}<span>${title}${ic('down',15)}</span></button><div class="flex"><span class="small-date">12 月 27 日</span>${iconBtn('privacy',hide?'off':'eye',hide?'显示金额':'隐藏金额',20)}</div></div>`;
}
function sectionHead(title,action,copy){return `<div class="day-heading line"><h3>${title}</h3>${action?`<button data-do="${action}" class="quiet">${copy}${ic('right',15)}</button>`:`<span class="sub">${copy||''}</span>`}</div>`;}
function priceCell(r){return `<strong class="amount num ${r.income?'income':''}">${signed(r)}</strong>`;}
function billRow(r,i){
  const journalStyle=i===2;
  const top=journalStyle&&r.note?r.note:r.cat;
  const bottom=journalStyle&&r.note?r.cat:r.note||dict.get(r.cat).group;
  return `<button data-do="detail:${r.id}" class="tx" aria-label="${esc(top)} ${signed(r)}，查看账单详情"><span class="symbol">${category(r.cat,25)}</span><span class="tx-text grow"><strong>${esc(top)}</strong><span>${r.time} · ${esc(bottom)}</span></span>${priceCell(r)}</button>`;
}
function billList(set,i,empty='当天还没有账单'){
  return set.length?`<div class="txlist">${set.map(r=>billRow(r,i)).join('')}</div>`:`<div class="void"><p>${empty}</p><button class="quiet action" data-do="open-date:${i===2?journal:i===1?pulse:today}">记一笔${ic('next',16)}</button></div>`;
}
function dailyGroup(i,d){
  const list=forDay(d);return sectionHead(`${dateLabel(d)}<span class="sub">周${weekDay(d)}</span>`,`scope:d${d}`,`支出 ${amount(sum(list))}`)+billList(list,i);
}
function progress(){
  const n=expense(), left=budget-n;
  if(!budget)return `<button class="row budget-link" data-do="budget">${ic('wallet')}<span class="grow">设置月度预算</span>${ic('right')}</button>`;
  const pct=Math.min(100,n/budget*100);
  return `<button class="budgetbox ${left<0?'exceeded':''}" data-do="budget" title="${hide?'编辑月预算':`已用预算 ${(n/budget*100).toFixed(1)}%，点按修改`}"><span class="line"><span>本月预算 ${amount(budget)}</span><b>${left<0?'超出':'剩余'} ${amount(Math.abs(left))}</b></span><span class="track" aria-hidden="true"><i style="width:${hide?0:pct}%"></i></span></button>`;
}
function ribbon(a,na,left,b,nb,right){
  return `<div class="ribbon">${[[a,na,left],[b,nb,right]].map(([l,n,act])=>`<button data-do="${act}"><span>${l}${ic('right',14)}</span>${amount(n)}</button>`).join('')}</div>`;
}
function mint(){
  return `<div class="hero mint">${WALLET}<button data-do="scope:out" class="leadmain"><span class="hero-label">12 月累计支出${ic('right',15)}</span>${big(expense())}</button><button class="tagline count" data-do="scope:month">${days()} 天 · ${month().length} 笔记录</button>${progress()}</div>${ribbon('本月收入',income(),'scope:in','本月结余',income()-expense(),'stats')}
  ${sectionHead('今天','scope:d27',`支出 ${amount(sum(forDay(today)))}`)}${billList(forDay(today),0)}${dailyGroup(0,26)}`;
}
function rhythm(){
  const series=dayValues(), max=Math.max(...series.map(x=>x.n)),total=series.reduce((s,x)=>s+x.n,0);
  const tick=Math.max(1000,Math.ceil(max/3000)*1000);
  const axis=tick*3, chosen=series.find(x=>x.d===pulse);
  return `<div class="hero beat"><div class="line"><button class="leadmain" data-do="scope:week"><span class="hero-label">近 7 天支出${ic('right',16)}</span>${big(total)}</button><div class="beatmark" aria-hidden="true">${[8,16,30,14,23,38,16,8].map(h=>`<i style="height:${h}px"></i>`).join('')}</div></div>
   <div class="plot ${hide?'hiddenValues':''}"><div class="axis">${[3,2,1,0].map(x=>`<span>${hide?'—':x*tick/100}</span>`).join('')}</div><div class="barspace">${series.map(({d,n})=>`<button data-do="pulse:${d}" class="barbtn ${pulse===d?'chosen':''}" aria-label="周${weekDay(d)}支出 ${money(n)}" aria-pressed="${pulse===d}"><span class="column"><i style="height:${hide?0:100*n/axis}%" class="${n>0&&n===max?'peak':''}"></i></span><span class="dayname">${d===27?'今':weekDay(d)}</span><span class="tip">${money(n)}</span></button>`).join('')}</div></div>
   <div class="line beat-foot"><span class="sub">${max===0?'近一周暂无支出':`最高 · 周${weekDay(series.find(x=>x.n===max).d)} ${amount(max)}`}</span><button data-do="week-list" class="quiet">每日金额 ${ic('right',13)}</button></div></div>
   ${ribbon('本月支出',expense(),'scope:out','预算剩余',budget?budget-expense():null,'budget')}
   ${sectionHead(`${dateLabel(pulse)}<span class="sub">周${weekDay(pulse)}</span>`,`scope:d${pulse}`,`支出 ${amount(chosen.n)}`)}${billList(forDay(pulse),1)}`;
}
function diary(){
  const set=forDay(journal);
  return `<div class="hero diary">${CAT}<button class="leadmain" data-do="scope:d${journal}"><span class="hero-label">${dateLabel(journal)}支出 ${ic('right',16)}</span>${big(sum(set))}</button><div class="tagline">${set.length?`这天记了 ${set.length} 笔`:'还没有记录'}</div></div>
  <div class="weekstrip">${dayValues().map(({d})=>`<button data-do="journal:${d}" aria-pressed="${d===journal}"><span>${weekDay(d)}</span><b>${d}</b>${forDay(d).length?'<i></i>':''}</button>`).join('')}</div>
  ${sectionHead('我的一天','scope:month','全部明细')}${billList(set,2)}${ribbon('本月支出',expense(),'scope:out','预算剩余',budget?budget-expense():null,'budget')}`;
}
function coast(){
  const left=budget-expense(),avg=Math.floor(Math.max(left,0)/remainingDays);
  return `<div class="hero coast">${SEA}<button class="leadmain" data-do="daily-explain"><span class="hero-label">${!budget?'本月支出':left<0?'本月已超出预算':'平均每天还可用'} ${ic('info',15)}</span>${big(!budget?expense():left<0?-left:avg)}</button><div class="tagline">${!budget?'还未设置预算':left<0?'预算余量为零':`含今天，距月底还有 ${remainingDays} 天`}</div></div>
   <div class="group at-sea"><button data-do="scope:out" class="row"><b>本月已花</b><span class="flex">${amount(expense())}${ic('right',15)}</span></button>${progress()}</div>
   ${sectionHead('今天','scope:d27',`支出 ${amount(sum(forDay(today)))}`)}${billList(forDay(today),3)}${dailyGroup(3,26)}`;
}
function receipt(){
  const tx=forDay(today);
  return `<div class="ticket"><div class="line ticket-header"><b>今日小票</b><span class="stamp">顺手记</span></div><div class="line ticket-info"><span>2026.12.27　周日</span><span>共 ${tx.length} 笔</span></div><div class="ticketlist">${tx.length?tx.map(r=>`<button data-do="detail:${r.id}" class="line"><span class="tn">${r.time}</span><span class="grow"><b>${esc(r.note||r.cat)}</b><small>${esc(r.cat)}</small></span>${priceCell(r)}</button>`).join(''):'今天还没有记录'}</div>${sum(tx,true)>0?`<div class="line ticket-income">今日收入 ${amount(sum(tx,true))}</div>`:''}
  <button data-do="scope:d27" class="line ticket-total"><b>支出合计</b>${big(sum(tx))}</button><div class="tear"></div>
  <button data-do="scope:month" class="receipt-code" aria-label="查看本月 ${month().length} 笔明细">${barcode(1227,hide?0:sum(tx))}<span>查看本月 ${month().length} 笔明细 ${ic('right',14)}</span></button></div>
  ${ribbon('本月支出',expense(),'scope:out','预算剩余',budget?budget-expense():null,'budget')}${dailyGroup(4,26)}`;
}
function startHere(i){
 const pictures=[WALLET,`<div class="empty-note">${ic('stats',54)}</div>`,CAT,SEA,`<div class="empty-note">${ic('bills',51)}</div>`];
 return `<div class="hero first ${i===3?'coast':''}">${pictures[i]}<span class="hero-label">12 月累计支出</span>${big(0)}<p class="tagline">0 天 · 0 笔记录</p></div><div class="group blank"><h3>这个账本还没有记录</h3><p>先记下一顿晚餐，看看这笔钱去了哪里。</p><button data-do="entry" class="primary">${ic('add')}记录第一笔</button></div>${progress()}`;
}
function home(i){return header(i)+(rows.length?[mint,rhythm,diary,coast,receipt][i]():startHere(i));}
function dock(){return `<nav class="dock" aria-label="账本导航">${[['home','概览'],['bills','明细'],['entry','记一笔'],['stats','统计'],['settings','设置']].map(([key,text])=>`<button data-do="${key}" class="${key==='entry'?'plus':page===key?'active':''}" ${page===key?'aria-current="page"':''}>${ic(key==='entry'?'add':key,19)}${text}</button>`).join('')}</nav><div class="safe"></div>`;}
function innerTitle(text,action='home'){return `<div class="overview-head">${iconBtn(action,'left','返回')}<h2 class="pane-title">${text}</h2>${iconBtn('privacy',hide?'off':'eye',hide?'显示金额':'隐藏金额')}</div>`;}
function getBills(){
 const filter={month:'12 月',all:'全部日期',week:'12月21日 – 27日',year:'2026 年',in:'本月收入',out:'本月支出'};
 let items=month(),title=filter[scope];
 if(scope==='all'||scope==='year')items=rows;
 if(scope==='week')items=items.filter(r=>r.day>=21);
 if(scope.startsWith('d')){const d=+scope.slice(1);items=forDay(d);title=`12 月 ${d} 日`;}
 if(scope.startsWith('g')){const i=+scope.slice(1);items=buckets().find(x=>x.i===i).rows;title=i===0?'本月 · 生活＋购物':`本月 · ${NAMES[i]}`;}
 if(direction!=='all')items=items.filter(t=>t.income===(direction==='in'));
 if(keyword.trim())items=items.filter(r=>`${r.cat} ${dict.get(r.cat).group} ${r.note} ${(r.cents/100).toFixed(2)}`.toLowerCase().includes(keyword.trim().toLowerCase()));
 return {items,title};
}
function billResults(i){
 const {items}=getBills(); const groups=[...new Set(items.map(x=>x.day))];
 return `<div class="summaryline"><b>共 ${items.length} 笔</b><span>${direction!=='in'?`支出 ${money(sum(items))}`:''} ${direction!=='out'?`收入 ${money(sum(items,true))}`:''}</span></div>${groups.length?groups.map(d=>`<div class="day-heading line"><h3>${dateLabel(d)}<span class="sub">周${weekDay(d)}</span></h3><span class="sub">${d>0?`12 月 ${d} 日`:''}</span></div>${billList(items.filter(r=>r.day===d),i)}`).join(''):`<div class="void"><b>没有符合条件的账单</b><button data-do="bills" class="quiet action">重置筛选</button></div>`}`;
}
function bills(i){return innerTitle('账单明细',from)+`<div class="search">${ic('search',17)}<input type="search" aria-label="搜索分类、金额或备注" placeholder="搜索分类、金额或备注" value="${esc(keyword)}" maxlength="80" id="query"></div><div class="filters line"><button class="quiet action" data-do="range">${getBills().title}${ic('down',15)}</button><div class="flex">${[['all','全部'],['out','支出'],['in','收入']].map(([k,label])=>`<button class="pill ${direction===k?'selected':''}" data-do="direction:${k}">${label}</button>`).join('')}</div></div><div id="matches">${billResults(i)}</div>`;}
function stats(){
 const total=expense(), data=buckets();
 return innerTitle('统计分析')+`<div class="hero report"><span class="hero-label">12 月支出 · ${days()} 个记账日</span>${big(total)}${progress()}</div>${ribbon('本月收入',income(),'scope:in','本月结余',income()-total,'scope:month')}${sectionHead('支出结构','scope:out','查看明细')}
  <div class="group structure">${total?data.map(c=>`<button class="distribution" data-do="scope:g${c.i}" title="${NAMES[c.i]} · ${money(c.n)}"><span class="line"><span><b>${c.name}</b><small>${hide?'—':(c.n/total*100).toFixed(1)+'%'}</small></span><span class="flex">${amount(c.n)}${ic('right',14)}</span></span><span class="track"><i style="width:${hide?0:c.n/total*100}%"></i></span></button>`).join(''):'本月暂无支出'}</div><button class="row year-total" data-do="scope:year">2026 年支出<span class="flex">${amount(sum(rows))}${ic('right',15)}</span></button>`;
}
function settings(i){return innerTitle('账本与设置')+`<div class="hero"><span class="hero-label">当前账本</span><h2>家庭账本</h2><p class="tagline">${rows.length} 笔记录 · ${dict.size} 个子分类</p></div><div class="group settingsrows"><button class="row" data-do="budget">月度支出预算<span class="flex">${budget?money(budget):'未设置'}${ic('right',16)}</span></button><button class="row" data-do="privacy">隐藏金额<span>${hide?'已开启':'已关闭'}</span></button><button class="row" data-do="appearance">设计方案<span class="flex">${names[i]}${ic('right',16)}</span></button><button class="row" data-do="original">对照白瓷原版${ic('right',16)}</button></div>${sectionHead('演示账本')}<div class="group settingsrows"><button class="row" data-do="toggle-empty">${emptyDemo?'返回示例账本':'试用空账本'}${ic('right',16)}</button><button class="row" data-do="reset">还原示例数据${ic('reset',17)}</button></div><p class="privacy-copy">这里只使用合成流水，切换方案保留试记内容。刷新后恢复示例，不连接真实账本或网盘。</p>`;}
function detail(i){
 const r=rows.find(r=>r.id===selectedId); if(!r)return bills(i);
 return innerTitle('账单详情',editFrom==='bills'?'return-list':'home')+`<div class="group detail"><div class="symbol">${category(r.cat,34)}</div><h2>${esc(r.cat)}</h2>${big(r.income?r.cents:-r.cents)}${[['收支',r.income?'收入':'支出'],['分类',dict.get(r.cat).group+' / '+r.cat],['时间',`2026 年 ${r.day>0?'12 月 '+r.day:'11 月 29'} 日 ${r.time}`],['账本','家庭账本'],['备注',r.note||'—']].map(([k,v])=>`<div class="pair"><span>${k}</span><b>${esc(v)}</b></div>`).join('')}</div><div class="detail-actions"><button data-do="edit:${r.id}" class="primary fill">${ic('edit')}编辑这笔</button><button data-do="again:${r.id}" class="row">再记一笔${ic('add')}</button><button data-do="delete:${r.id}" class="row negative">删除账单</button></div>`;
}
