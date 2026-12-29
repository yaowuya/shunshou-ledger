'use strict';
const MAX = 99999999999;
const plain=n=>(n/100).toFixed(2);
function asCents(s){
 if(!/^\d{1,9}(?:\.\d{0,2})?$/.test(s))return null;
 const [whole,part='']=s.split('.');return Number(whole)*100+Number(part.padEnd(2,'0'));
}
function calc(s){
 const parts=s.split(/[+\-]/); const left=asCents(parts[0]);
 if(parts.length===1)return left||0;
 return (left||0)+(s.includes('+')?1:-1)*(asCents(parts[1])||0);
}
function clean(s,key){
 if(key==='back')return s.slice(0,-1);
 if(key==='clear')return '';
 const oper=/[+\-]/.test(s),op=key==='+'||key==='-';
 if(key==='='||op){
   if(!s)return '';
   if(op&&/[+\-]$/.test(s))return s.slice(0,-1)+key;
   if(!oper)return s+(op?key:'');
   const n=calc(s);if(n>MAX)return null;
   return n>0?plain(n)+(op?key:''):'';
 }
 const last=s.split(/[+\-]/).pop();
 if(key==='.'&&last.includes('.'))return s;
 const input=!last&&key==='.'?'0.':key;
 const next=(last==='0'&&key!=='.'?s.slice(0,-1):s)+input;
 return /^\d{1,9}(?:\.\d{0,2})?(?:[+\-]\d{1,9}(?:\.\d{0,2})?)?$/.test(next)?next:null;
}
console.assert(clean('0+','-')==='0-'&&clean('0-5','=')===''&&clean('18+5','=')==='23.00'&&asCents('14.01')===1401);
const actionKey = () => /[+\-]/.test(draft.value)?'=':(asCents(draft.value)||0)>0?'保存':'返回';
const demoDraft=()=>({...defaultDraft(),value:'18'});
const notch=(flip=0)=>Array.from({length:49},(_,k)=>`${(flip?48-k:k)*100/48}% ${flip?`calc(100% - ${k%2*6}px)`:`${k%2*6}px`}`).join(',');
document.documentElement.style.setProperty('--notch',`${notch()},${notch(1)}`);
const panelIsOpen=()=>focused||!wide.matches;
const tabName = ()=>page==='home'&&emptyDemo?'empty':page;
const keyButton=(key,label=key,css='',attr='')=>`<button class="key ${css}" data-do="key:${key}" ${attr}>${label}</button>`;
function editor(i){
 const groups=CATALOG.map(([label,items],id)=>({id,label,count:items.length})).filter(g=>g.id>=16===draft.income);
 if(!draft.income)groups.unshift({id:-1,label:'常用',count:12});
 const cats=draft.group===-1?(emptyDemo?fresh:common):CATALOG[draft.group][1].map(x=>x[0]);
 const last=rows.find(x=>x.id===queue[0]); const editing=draft.id!==null;
 const groupIndex=dict.get(draft.cat).g;
 const rec=editing?'编辑这笔':last?'本次已记':'',out=actionKey();
 const daySelected=draft.day>=25&&draft.day<=today;
 return `<div class="editor">
  <div class="edit-head line">${iconBtn('leave','left','返回')}<div class="toggle">${['支出','收入'].map((v,k)=>`<button data-do="polarity:${k}" aria-pressed="${Number(draft.income)===k}">${v}</button>`).join('')}</div>${iconBtn('open-guide','info','操作说明',18)}</div>
  <div class="edit-amount"><div class="line"><div class="flex money-input grow"><span>¥</span><output aria-label="金额输入" class="num digits${draft.value.length>9?' small':''}${draft.replace?' replace':''}">${draft.value.replace('-','−')||'0.00'}</output></div><button class="selected-cat" data-do="group:${groupIndex}">${category(draft.cat,23)}${draft.cat}</button></div>
   <div class="edit-tip${statusMessage?' error':''}">${statusMessage?esc(statusMessage):editing?'修改后保存，不会新增一笔':draft.note?esc(draft.note):draft.cat==='晚餐'?'结束一天的忙碌，吃顿热乎的吧':`${dict.get(draft.cat).group} · ${dateLabel(draft.day)}`}</div>
  </div>
  ${rec?`<div class="savedrow">${editing?`<span>${rec}</span><button data-do="cancel-edit">取消修改</button>`:`<b>${rec} ${queue.length} 笔</b><button class="grow" data-do="fix-last:${last.id}"><span>${last.cat} ${money(last.cents)}</span>${ic('edit',15)} 修改</button>`}</div>`:''}
  <div class="category-box"><div class="hscroll groups">${groups.map(g=>`<button class="tab ${g.id===draft.group?'selected':''}" data-do="group:${g.id}">${g.label} · ${g.count}</button>`).join('')}</div>
   <div class="cats">${cats.map(cat=>`<button class="cat" data-do="cat:${cat}" aria-pressed="${draft.cat===cat}">${category(cat)}<span>${cat}</span></button>`).join('')}</div></div>
  <div class="shortcuts">${[27,26,25].map(d=>`<button data-do="date:${d}" aria-pressed="${d===draft.day}">${['今天','昨天','前天'][27-d]}</button>`).join('')}<button data-do="calendar" aria-pressed="${!daySelected}">${ic('date',15)}${draft.day===-1?'11/29':`12/${draft.day}`}</button><button data-do="note">${ic('edit',15)}${draft.note?'已备注':'备注'}</button></div>
  <div class="keypad">${['1','2','3'].map(k=>keyButton(k)).join('')}${keyButton('clear','清零','word soft')}${['4','5','6'].map(k=>keyButton(k)).join('')}<div class="ops">${keyButton('+','+','soft','aria-label="加号"')}${keyButton('-','−','soft','aria-label="减号"')}</div>${['7','8','9'].map(k=>keyButton(k)).join('')}${keyButton('main',out,'enter word'+(out==='返回'?' idle':''))}${keyButton('.')}${keyButton('0')}${keyButton('back',ic('backspace',20),'','aria-label="退格"')}</div></div><div class="safe"></div>`;
}
function overlay(){
 if(!modal)return '';
 const lines=(rows)=>`<div class="choices">${rows.map(([l,r,a])=>`<button class="row" data-do="${a}">${l}<span class="flex">${r}${ic('right',15)}</span></button>`).join('')}</div>`;
 const confirm=(key,label='确定',alert=false,cancel='取消')=>`<div class="confirmBtns"><button data-do="dismiss">${cancel}</button><button class="primary${alert?' danger':''}" data-do="${key}">${label}</button></div>`;
 const r=rows.find(x=>x.id===selectedId);
 let title='',body='';
 if(modal==='budget'){
  title='设置月度支出预算';body=`<label class="field">每月预算金额（元）<input autocomplete="off" type="text" inputmode="decimal" id="budget" maxlength="12" placeholder="至少 100 元" value="${budget?plain(budget):''}"></label><div class="flex picks">${[3000,5000,6000].map(n=>`<button data-do="quick:${n}">¥${n.toLocaleString('en-US')}</button>`).join('')}</div><p class="negative" role="alert" id="error"></p>`+confirm('budget-ok','保存预算');
 }else if(modal==='note'){
  title=draft.note?'编辑备注':'添加备注';body=`<label class="field">本笔备注<textarea rows="3" maxlength="2000" id="note" placeholder="写下这笔账的备注…">${esc(draft.note)}</textarea></label>`+confirm('note-ok','完成');
 }else if(modal==='discard'){
  title='放弃这笔记录？';body='<p>金额和备注还未保存，退出后需要重新填写。</p>'+confirm('discard-ok','放弃填写',true,'继续填写');
 }else if(modal==='delete'){
  title='删除这笔账单？';body=`<p>${dateLabel(r.day)} ${r.time} · ${esc(r.cat)} ${money(r.cents)}</p><p>${esc(r.note)}</p>`+confirm('delete-ok','确认删除',true);
 }else if(modal==='calendar'){
  title='2026 年 12 月';body=`<div class="dates">${Array.from('一二三四五六日').map(d=>`<span>${d}</span>`).join('')}<span></span>${Array.from({length:31},(_,k)=>`<button data-do="date:${k+1}" aria-pressed="${draft.day===k+1}" ${k>=27?'disabled':''}>${k+1}</button>`).join('')}</div>`;
 }else if(modal==='range'){
  title='选择范围';body=lines([['今天','12 月 27 日','scope:d27'],['近 7 天','12 月 21–27 日','scope:week'],['本月','12 月','scope:month'],['本年','2026 年','scope:year']]);
 }else if(modal==='appearance'){
  title='选择设计方案';body=lines(THEMES.map((t,k)=>[swatches(t)+t.name,k===kind?'已选':'',`kind:${k}`]));
 }else if(modal==='week-list'){
  title='近 7 天的支出';body=lines(dayValues().map(x=>[`12 月 ${x.d} 日 · 周${weekDay(x.d)}`,amount(x.n),`pulse:${x.d}`]));
 }else if(modal==='daily-explain'){
  const l=budget-expense();title='平均每天还可用';body=`<p>12 月 27 日至 31 日，含今天共 5 天。</p><p>${budget?(l>=0?`剩余预算 ${money(l)} ÷ ${remainingDays} 天，每天约 ${money(Math.floor(l/remainingDays))}。`:`已超出预算 ${money(-l)}。`):'尚未设置月度预算。'}</p><p>按剩余预算平均分配，仅供参考，不是账户余额。</p><button class="primary fill" data-do="budget">调整月预算</button>`;
 }else if(modal==='reset'){
  title='还原示例数据？';body='<p>清除本次试记，恢复原来的示例流水和 5,000 元预算。不会影响真实账本。</p>'+confirm('reset-ok','确认还原',true);
 }else if(modal==='toggle-empty'){
  title=emptyDemo?'返回示例账本？':'试用空账本？';body='<p>这会清除试记内容。原型只使用示例数据，不连接真实账本。</p>'+confirm('switch-data','确认');
 }else if(modal==='open-guide'){
  title='试着记一顿晚餐';body='<p>输入 18 + 5，按等号，再点保存。点「修改」把这笔改成 21 元。</p><p>示例日期为 2026 年 12 月 27 日。所有方案共用本次试记，刷新后恢复示例。不能用于保管真实账单。</p><button class="primary fill" data-do="dismiss">知道了</button>';
 }
 return `<div class="shade" data-do="backdrop"><section class="sheet" role="dialog" aria-modal="true" aria-label="${title}"><div class="line"><h2>${title}</h2>${iconBtn('dismiss','close','关闭')}</div>${body}</section></div>`;
}
function phone(i,preview=false){
 const screen=page==='entry'?editor(i):`<div class="scroll">${({home,bills,stats,settings,detail}[page]||home)(i)}</div>${dock()}`;
 return `<div class="phone" data-kind="${i}" ${preview?'inert aria-hidden="true"':''}><div class="screen" ${modal&&!preview?'inert':''}>${bar()}${screen}</div>${preview?'':overlay()}${!preview&&notice?`<div class="toast" role="status">${esc(notice)}</div>`:''}</div>`;
}
function refName(){return mode==='color'?colorPage:(page==='home'&&emptyDemo&&!rows.length?'empty':page in SCREENS?page:'home');}
function nativeImage(i,k){return `<img class="native" alt="${i===0?'白瓷原版':THEMES[i-1].name} ${SCREENS[k]}，Flutter 组件渲染" src="native/${i}-${k}.webp" width="780" height="1596">`;}
function screen(i,preview=false){return mode==='color'?nativeImage(i+1,refName()):phone(i,preview);}
function device(i,preview){return `<div class="device${mode==='color'?' static':''}">${screen(i,preview)}${preview?`<button class="enlarge" aria-label="打开${names[i]}${labels[refName()]}" data-do="focus:${i}"></button>`:''}</div>`;}
const subline = ()=> mode==='design'?'五款共用同一份示例账本。点开任一款，试着记一顿晚餐。':'保留原版布局和文案，只改变配色。点开任一款查看大图。';
function navChoices(css=''){return tabs(SCREENS,mode==='color'?colorPage:(page==='home'&&emptyDemo&&!rows.length?'empty':page),'page',css);}
function gallery(){
 return `<div class="title-row"><div><h2>${mode==='color'?'原版换色对照':'五款设计方案'}</h2><p>${subline()}</p></div>${navChoices()}</div>
 <div class="comparison">${THEMES.map((item,i)=>`<article class="variant"><button class="variantLabel fill" data-do="focus:${i}">${swatches(item)}<b>${item.name}</b>${ic('diag',17)}</button>${device(i,true)}<div class="caption"><span>${mode==='color'?['薄荷绿与深松石','炭黑与青柠绿','樱花粉与莓果红','天青与深海蓝','纸白与朱砂红'][i]:item.hint}</span><button data-do="focus:${i}">${mode==='design'?'试用':'放大'}${ic('right',14)}</button></div></article>`).join('')}</div>
 <div class="board-info"><div>${ic('info',16)}${mode==='design'?'模拟数据，仅本次试用。五款共用试记内容，刷新后还原。':'每张图均为 1.2.0 组件的固定样例，不随试记改变。'}</div><div>家庭账本 <b>2026.12.27</b></div></div>`;
}
function focusScreen(){
 const item=THEMES[kind], color=mode==='color';
 return `<div class="focus"><aside class="rail"><button data-do="grid" class="back-all">${ic('grid',16)}全部方案</button><h2>五款${color?'配色':'方案'}</h2><div class="stack variants">${THEMES.map((t,j)=>`<button data-do="kind:${j}" ${selected(j===kind)}>${swatches(t)}<span>${t.name}<small>${color?'保留原版布局':t.lead}</small></span>${j===kind?ic('check',17):''}</button>`).join('')}</div></aside>
 <div class="mobile-switch">${THEMES.map((t,j)=>`<button data-do="kind:${j}" ${selected(j===kind)}><i style="--tone:${j===1?t.swatch[0]:t.swatch[1]}"></i>${t.name}</button>`).join('')}</div>${color?navChoices('mobile-switcher'):''}
 ${device(kind,false)}<aside class="aside"><div><h2>${color?item.name:item.lead}</h2><p>${color?'只换配色，不改布局。点击「看原版」对照金额、分类和保存按钮。':item.tip}</p></div>
 ${navChoices()}<div class="example"><b>${color?'同一份画面':'试试这个动作'}</b><p>${color?'在左边切换颜色，或点「看原版」查看白瓷对照。':item.trial}</p></div>
 <small>${color?'固定示例图，不跟随试记。':'仅使用模拟账目，刷新还原。'}<br>家庭账本 · 2026 年 12 月 27 日</small></aside>
 <div class="small-status">${color?'原版组件静态对照 · 切换上方页面查看':`${item.hint} · 仅示例，刷新还原`}</div></div>`;
}
const originalOverlay = (screen=refName())=>{
 viewer.innerHTML=`<div class="line"><h2 id="originalTitle">白瓷原版 · 1.2.0</h2>${iconBtn('original-close','close','关闭对照')}</div>${tabs(SCREENS,screen,'origpage')}${nativeImage(0,screen)}<p class="original-footer">Flutter 组件渲染 · 固定示例账本</p>`;
 if(!viewer.open)viewer.showModal();
};
function resizeFrames(){
 document.querySelectorAll('.variant .device').forEach(d=>d.style.setProperty('--scale',d.getBoundingClientRect().width/390));
}
function render(keep=false){
 const scrolls={}; if(keep)for(const cl of ['.scroll','.hscroll','.cats']){const x=stage.querySelector(cl);if(x)scrolls[cl]=[x.scrollTop,x.scrollLeft];}
 const active=document.activeElement?.dataset?.do;
 document.querySelectorAll('.mode button').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.do==='mode:'+mode)));
 document.querySelector('.tools [data-do="reset"]').disabled=mode==='color';
 stage.innerHTML=panelIsOpen()?focusScreen():gallery();resizeFrames();
 document.querySelectorAll('.variant [id]').forEach(x=>x.removeAttribute('id'));
 stage.querySelectorAll('.variant .digits').forEach(x=>x.scrollLeft=x.scrollWidth);
 for(const [c,[y,x]] of Object.entries(scrolls)){const el=stage.querySelector(c);if(el){el.scrollTop=y;el.scrollLeft=x;}}
 if(panelIsOpen()&&page==='entry'){
  const group=stage.querySelector('.groups .selected'); if(group){const container=group.parentElement;if(!keep||group.offsetLeft<container.scrollLeft||group.offsetLeft+group.offsetWidth>container.scrollLeft+container.clientWidth)container.scrollLeft=group.offsetLeft-14;}
  const dig=stage.querySelector('.digits');if(dig)dig.scrollLeft=dig.scrollWidth;
 }
 if(modal){const f=stage.querySelector('.sheet input,.sheet textarea')||stage.querySelector('.sheet button');f?.focus({preventScroll:true});if(f?.select)f.select();}
 else if(active&&keyboardFocus){[...document.querySelectorAll('button[data-do]')].find(b=>b.dataset.do===active&&b.getBoundingClientRect().width>0)?.focus({preventScroll:true});}
 if(!keep)window.scrollTo(0,0);
}
let keyboardFocus=false, returnY=0, beforeEdit=null;
function announce(msg){document.querySelector('#announce').textContent=msg;}
function flash(msg){notice=msg;announce(msg);clearTimeout(notificationTimer);notificationTimer=setTimeout(()=>{notice='';stage.querySelector('.toast')?.remove();},1750);}
function alertKey(message){statusMessage=message;announce(message);clearTimeout(statusTimer);statusTimer=setTimeout(()=>{statusMessage='';if(page==='entry'&&!modal)render(true);},2200);}
function resetSample(empty=false){emptyDemo=empty;rows=empty?[]:initialRows();budget=empty?0:500000;draft=defaultDraft();queue=[];journal=pulse=today;sequence=100;page='home';from='home';hide=false;modal='';keyword='';direction='all';scope='month';notice='';statusMessage='';}
function go(name){
 modal=''; notice='';statusMessage='';
 if(name==='entry'){draft=defaultDraft();originPage=page==='entry'?'home':page;queue=[];}
 if(name==='bills'){keyword='';scope='month';direction='all';from='home';}
 page=name;
}
function selectScreen(name){
 if(name==='empty'){if(!emptyDemo&&rows.some(r=>r.id>=100)){modal='toggle-empty';focused=true;return;}resetSample(true);return;}
 if(emptyDemo&&rows.length===0&&name==='home')resetSample();
 if(name==='entry'&&page==='entry')return;
 if(page==='entry'&&draft.note){modal='discard';focused=true;pendingPage=name;return;}
 go(name);
}
let pendingPage='home';
function runKey(k){
 statusMessage='';notice='';
 if(k==='main'){
  const m=actionKey();
  if(m==='返回'){leaveEntry();return;}
  if(m==='保存'){
   const n=asCents(draft.value);if(!n||n>MAX)return;
   const old=rows.find(t=>t.id===draft.id);
   const rec={id:old?.id??sequence++,cents:n,income:draft.income,cat:draft.cat,note:draft.note,day:draft.day,time:old?.time||'20:36'};
   rows=[rec,...rows.filter(t=>t.id!==rec.id)].sort(byTime);queue=[rec.id,...queue.filter(id=>id!==rec.id)];
   console.assert(new Set(rows.map(t=>t.id)).size===rows.length&&buckets().reduce((s,x)=>s+x.n,0)===expense(),'账本新增、编辑、去重');
   const wasDetail=old&&beforeEdit==='detail';beforeEdit=null;
   draft={...draft,id:null,replace:false,value:'',note:''};
   if(rec.day>=21){journal=rec.day;pulse=rec.day;}
   if(wasDetail)page='detail';
   flash(`${old?'已修改':'已记下'} ${rec.cat} ${money(n)}`);
   return;
  }
  k='=';
 }
 const s=draft.replace&&/^[\d.]$/.test(k)?'':draft.value;
 const next=clean(s,k);
 if(next===null){alertKey('请检查金额，最多 9 位整数、2 位小数');return;}
 draft.value=next;draft.replace=false;
}
function leaveEntry(){
 pendingPage=draft.id!==null&&beforeEdit==='detail'?'detail':originPage;
 if(draft.note&&draft.note!==(rows.find(x=>x.id===draft.id)?.note||'')){modal='discard';return;}
 page=pendingPage;draft=defaultDraft();beforeEdit=null;
}
function editRow(id,how){
 const r=rows.find(x=>x.id===id);if(!r)return;
 const repeat=how==='again';beforeEdit=page;
 if(page==='detail')originPage=editFrom;
 draft={...defaultDraft(),id:repeat?null:id,day:repeat?today:r.day,income:r.income,value:plain(r.cents),cat:r.cat,group:dict.get(r.cat).g,note:r.note,replace:true};
 page='entry';
}
function change(action){
 const [op,arg]=action.split(':');let keep=false,restore=false;
 if(op==='original'){originalOverlay(refName());return;}
 if(op==='origpage'){originalOverlay(arg);return;}
 if(op==='original-close'){viewer.close();return;}
 if(op==='quick'){const f=stage.querySelector('#budget');f.value=arg;stage.querySelector('#error').textContent='';return;}
 if(op!=='key')notice='';
 switch(op){
  case 'focus':kind=+arg;focused=true;break;
  case 'kind':kind=+arg;modal='';keep=page!=='home';break;
  case 'grid':focused=false;modal='';break;
  case 'mode':if(mode===arg)return;if(arg==='color')colorPage=refName();mode=arg;modal='';break;
  case 'page':if(mode==='color')colorPage=arg;else selectScreen(arg);break;
  case 'home':case 'settings':case 'stats':case 'entry':case 'bills':go(op);break;
  case 'return-list':page='bills';restore=true;break;
  case 'privacy':hide=!hide;keep=true;break;
  case 'week-list':case 'budget':case 'appearance':case 'calendar':case 'note':case 'range':case 'daily-explain':case 'open-guide':case 'toggle-empty':modal=op;keep=true;break;
  case 'reset':if(!panelIsOpen())focused=true;modal=op;keep=true;break;
  case 'reset-ok':resetSample();flash('已还原示例账本');break;
  case 'switch-data':resetSample(!emptyDemo);break;
  case 'pulse':case 'journal':if(op==='pulse')pulse=+arg;else journal=+arg;modal='';keep=true;break;
  case 'direction':direction=arg;if(['in','out'].includes(scope))scope='month';break;
  case 'scope':
   if(page!=='bills'){from=page;keyword='';}modal='';page='bills';scope=arg;direction=['in','out'].includes(arg)?arg:'all';break;
  case 'detail':returnY=stage.querySelector('.scroll')?.scrollTop||0;editFrom=page;selectedId=+arg;page='detail';break;
  case 'edit':case 'again':case 'fix-last':editRow(+arg,op);break;
  case 'delete':modal='delete';break;
  case 'delete-ok':rows=rows.filter(r=>r.id!==selectedId);queue=queue.filter(r=>r!==selectedId);modal='';page=editFrom;flash('账单已删除');break;
  case 'budget-ok':{
   const n=asCents(stage.querySelector('#budget').value.trim());if(n===null||n<10000){stage.querySelector('#error').textContent='预算至少 100 元，最多两位小数';return;}
   budget=n;modal='';flash('预算已保存');keep=true;break;
  }
  case 'note-ok':draft.note=stage.querySelector('#note').value.trim();modal='';keep=true;break;
  case 'dismiss':case 'backdrop':modal='';keep=true;break;
  case 'discard-ok':modal='';page=pendingPage;draft=defaultDraft();beforeEdit=null;break;
  case 'leave':leaveEntry();break;
  case 'cancel-edit':if(beforeEdit==='detail')page='detail';draft=defaultDraft();beforeEdit=null;break;
  case 'open-date':go('entry');draft.day=+arg;break;
  case 'date':draft.day=+arg;modal='';keep=true;break;
  case 'polarity':if(draft.income!==!!+arg){draft.income=!!+arg;draft.group=+arg?16:-1;draft.cat=+arg?'工资收入':'晚餐';}break;
  case 'group':draft.group=+arg;break;
  case 'cat':draft.cat=arg;keep=true;break;
  case 'key':runKey(arg);keep=true;break;
  default:return;
 }
 render(keep);
 if(restore||op==='home'&&editFrom==='home'&&returnY>0){const scroller=stage.querySelector('.scroll');if(scroller)scroller.scrollTop=returnY;returnY=0;}
 if(op==='kind'||op==='focus')announce(names[kind]+' · '+labels[mode==='color'?colorPage:tabName()]);
}
let colorPage='home';
document.addEventListener('click',e=>{
 const el=e.target.closest('[data-do]');if(e.target===viewer){viewer.close();return;}
 if(!el||el.disabled||el.dataset.do==='backdrop'&&el!==e.target)return;
 change(el.dataset.do);
});
document.addEventListener('pointerdown',()=>keyboardFocus=false);
document.addEventListener('input',e=>{if(e.target.id==='query'){keyword=e.target.value;stage.querySelector('#matches').innerHTML=billResults(kind);}});
document.addEventListener('keydown',event=>{
 if(event.key==='Tab')keyboardFocus=true;
 if(viewer.open)return;
 if(modal){
  if(event.key==='Escape'){event.preventDefault();change('dismiss');return;}
  if(event.key==='Enter'&&event.target.id==='budget'){event.preventDefault();change('budget-ok');return;}
  if(event.key==='Tab'){
   const list=Array.from(stage.querySelectorAll('.sheet button:not(:disabled),.sheet input,.sheet textarea'));
   if(event.shiftKey&&event.target===list[0]||!event.shiftKey&&event.target===list.at(-1)){event.preventDefault();(event.shiftKey?list.at(-1):list[0])?.focus();}
  }return;
 }
 if(event.target.matches('input,textarea')||event.altKey||event.metaKey||event.ctrlKey)return;
 if(event.key==='Escape'&&panelIsOpen()){
  if(page==='entry'&&mode!=='color'){change('leave');return;}
  if(page!=='home'&&mode==='design'){change('home');return;}
  if(wide.matches)change('grid');return;
 }
 if(!panelIsOpen())return;
 if(event.key==='ArrowLeft'||event.key==='ArrowRight'){event.preventDefault();change('kind:'+((kind+(event.key==='ArrowRight'?1:4))%5));return;}
 if(page==='entry'&&mode==='design'){
  const key=event.key==='Backspace'?'back':/^[\d.+\-=]$/.test(event.key)?event.key:event.key==='Enter'&&!event.target.closest('button')?'main':'';
  if(key){event.preventDefault();change('key:'+key);}
 }
});
function readRoute(){
 const [id,pg,type]=location.hash.slice(1).split('/');focused=/^[1-5]$/.test(id);kind=focused?Number(id)-1:0;mode=type==='color'?'color':'design';
 emptyDemo=pg==='empty';page=Object.hasOwn(SCREENS,pg)&&pg!=='empty'?pg:'home';
 if(emptyDemo)resetSample(true);if(page==='entry')draft=demoDraft();colorPage=emptyDemo?'empty':page;
 render();
}
window.addEventListener('hashchange',readRoute);
window.addEventListener('resize',resizeFrames);
for(const query of [wide,phoneWidth])query.addEventListener('change',()=>{if(modal)focused=true;render(true);});
readRoute();
