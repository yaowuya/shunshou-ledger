'use strict';
const stage = document.getElementById('stage');
const dialog = document.getElementById('panel');
const narrow = matchMedia('(max-width:679px)');
let active = 'keypad', mode = 'live';
let modal='', tempFilter=null;
const iconOnly = (cmd, label, shape, size=18) => buttons(cmd,icon(shape,size),'icon-btn',`aria-label="${escapeHtml(label)}" title="${escapeHtml(label)}"`);
const muted = s => `<span class="muted">${s}</span>`;
const input = (id, title, value, clear) => `<div class="searchbox">${icon('search',18)}<input type="text" id="${id}" value="${escapeHtml(value)}" aria-label="${title}" placeholder="${title}" maxlength="80" autocomplete="off" spellcheck="false"><button class="clear-search" data-cmd="${clear}" aria-label="清除${title}" ${value ? '' : 'hidden'}>${icon('close',15)}</button></div>`;
const tab = (cmd, text, selected) => buttons(cmd, text, 'tab', `aria-pressed="${selected}"`);

function visibleCats() {
  const text = state.search.trim().toLowerCase();
  if (!text && state.group < 0) return state.common;
  return [...catalog].filter(([name,cat]) => cat.income===state.draft.income && (text
    ? (name+' '+cat.title).toLowerCase().includes(text)
    : cat.group === state.group)).map(([name]) => name);
}
function displayCats() {
  const found = visibleCats();
  return found.length ? found.map(name => {
    const c = catalog.get(name), on = state.draft.cat === name;
    return buttons('cat:'+name, `${glyph(name)}<span>${name}</span>${on?`<i>${icon('check',12)}</i>`:''}`, 'pick',
      `aria-label="${c.title}，${name}" title="${c.title} / ${name}" aria-pressed="${on}"`);
  }).join('') : `<div class="no-data">${icon('search',24)}<b>找不到这个${state.draft.income?'收入':'支出'}分类</b>${buttons('clear-cat','清除搜索','link')}</div>`;
}
function categoryView(){
  const group = state.group < 0 ? '常用' : CATALOG[state.group][0];
  const count = [...catalog.values()].filter(c=>c.income===state.draft.income).length;
  return `${flatTitle('category','选择分类')}
   <div class="row picker-tools">
     ${buttons('groups',group+icon('down',15),'choose-group','aria-label="浏览分类分组"')}
     ${input('find-category',`搜索 ${count} 个${state.draft.income?'收入':'支出'}分类`,state.search,'clear-cat')}
   </div>
   <div class="cat-grid" id="cat-grid" aria-label="可选分类">${displayCats()}</div>
   <div class="selection-status"><span id="cat-count">${state.search.trim()?`找到 ${visibleCats().length} 项`:'当前分类'}</span><b>${catalog.get(state.draft.cat)?.title} / ${state.draft.cat}</b>${buttons('to-keypad','填金额'+icon('right',15),'link mobile-cta')}</div>`;
}
function plainExpr(value) { return value.replace('-', '−'); }
function keypadView(){
  const d = state.draft;
  const editing = d.id !== null;
  const estimate = inspectAmount(d.text);
  const invalid = !estimate.ready;
  const side = d.income ? '收入' : '支出';
  const action = estimate.pending ? '计算' : editing ? '确认修改' : `保存${side}`;
  const expression = plainExpr(d.text);
  const subtitle = state.message || estimate.error || (estimate.pending ? '算式预览' : editing ? '修改原记录，不会新增' : d.last ? `原算式 ${plainExpr(d.last)}` : '输入金额');
  const key=(code,label,aria='',classes='')=>buttons(`key:${code}`,label,`padkey ${classes}`,aria?`aria-label="${aria}"`:'');
  return `${flatTitle('keypad',editing?'修改账单':'记一笔',editing?`<span class="counter">原金额 ${yuan(findRow(d.id).cents)}</span>`:'')}
   <div class="polarity">${tab('direction:out','支出',!d.income)}${tab('direction:in','收入',d.income)}</div>
   <div class="amount-box">
     <div class="row amount-top">
       ${buttons('pick-page',`${glyph(d.cat)}<span>${d.cat}</span>${icon('down',15)}`,'pick-current','aria-label="切换分类"')}
       ${editing?buttons('cancel-edit','取消修改','link'):buttons('date',icon('calendar',16)+dateText(d.day)+icon('down',13),'date-btn','aria-label="选择日期"')}
     </div>
     <div class="formula"><span>¥</span><input id="expression" type="text" inputmode="none" autocomplete="off" aria-label="金额或加减算式" aria-describedby="calc-status" placeholder="0.00" value="${expression}" class="value ${expression.length>13?'xl':expression.length>8?'long':''}"></div>
     <div class="row calc" id="calc-status"><span class="${state.message||estimate.error?'warning':''}">${escapeHtml(subtitle)}</span>${estimate.ready?`<span>${estimate.pending?'合计':side} <b class="num">${yuan(estimate.value)}</b></span>`:''}</div>
   </div>
   <div class="entry-options">
    ${editing?buttons('date',icon('calendar',16)+dateText(d.day),'note-date'):buttons('date-prev',icon('history',16)+(d.day===26?'改为今天':'记到昨天'),'note-date')}
    ${buttons('note',icon('note',16)+`<span>${escapeHtml(d.note||'添加备注')}</span>`,'note-button','aria-label="编辑备注"')}
   </div>
   <div class="keys" aria-label="数字键盘">
    ${['1','2','3'].map(k=>key(k,k)).join('')}${key('del',icon('del',23),'退格','secondary')}
    ${['4','5','6'].map(k=>key(k,k)).join('')}${key('+',icon('plus',24),'加号','operator')}
    ${['7','8','9'].map(k=>key(k,k)).join('')}${key('-',icon('minus',24),'减号','operator')}
    ${key('.','.', '小数点')}${key('0','0')}${key('00','00','两个零')}${key('clear','清零','','clear')}
   </div>
   <button class="commit ${estimate.pending?'evaluate':''}" data-cmd="commit" ${invalid?'disabled':''}>${icon(estimate.pending?'equal':'check',21)}<span>${action}</span>${estimate.ready&&!estimate.pending?`<span class="num">${yuan(estimate.value)}</span>`:''}</button>`;
}
function recordLine(r, variant='recent'){
  const stamp = `${r.day===today?'':dateText(r.day)+' · '}${r.time}`;
  return `<div class="tx ${variant}" data-id="${r.id}">
     ${glyph(r.cat)}<div class="tx-main"><b>${r.cat}</b><small>${escapeHtml(r.note||stamp)}</small></div>
     <span class="num ${r.income?'income':''}">${signed(r)}</span>
     ${variant==='recent'?buttons('edit:'+r.id, state.draft.id===r.id?'修改中':'修改','edit-link',`aria-label="修改${r.cat} ${yuan(r.cents)}"`):''}
     ${iconOnly('more:'+r.id,`${r.cat}的更多操作`,'more',19)}
    </div>`;
}
function recentView(){
  const rows = recentRows(), spent=total(rows), received=total(rows,true);
  return `${flatTitle('recent','本次已记',countText(rows.length))}
    <div class="receipt-top"><div class="hstack">${icon(rows.length?'done':'list',18)}<span>${rows.length?'已保存':'待记账'}</span></div>
      <div class="summary">${spent||!received?`支出 <span class="num">${yuan(spent)}</span>`:''}${received?`<span class="income">收入 <span class="num">${yuan(received)}</span></span>`:''}</div>
    </div>
    <div class="tx-stack">${rows.length?rows.slice(0,3).map(r=>recordLine(r)).join(''):'<div class="no-data">本次还没有记录</div>'}</div>
    <div class="row more-rows">${state.removed?buttons('undo',icon('undo',16)+'撤销删除','link'):muted(rows.length>3?'最近 3 笔':'点「修改」回填金额')}
     ${buttons('all-recent',`查看全部${rows.length?' '+rows.length+' 笔':''}`+icon('right',14),'link')}</div>`;
}
function budgetView(){
  const {limit,spent,balance,daily,percent} = plan();
  const datePercent = today/monthLength*100;
  const over = balance < 0;
  return `${flatTitle('budget','12 月预算')}
   <div class="row balance">
     <div class="balance-text ${over?'warning':''}"><span>${over?'已超出':'还可用'}</span>${money(Math.abs(balance))}</div>
     ${buttons('budget-edit',icon('edit',15)+'调整','pale')}
   </div>
   <div class="meter ${over?'over':''}" role="img" tabindex="0" aria-label="已用预算 ${percent.toFixed(1)}%，本月第 ${today} 天，共 ${monthLength} 天">
     <div class="row meter-labels"><strong>已用 ${percent.toFixed(1)}%</strong><span>刻度 · 本月第 ${today}/${monthLength} 天</span></div>
     <div class="track"><i style="width:${Math.min(100,percent)}%"></i><b style="left:${datePercent}%"></b></div>
     <div class="scale row"><span>已花 ${yuan(spent)}</span><span>预算 ${yuan(limit)}</span></div>
     <span class="bubble">已用 ${percent.toFixed(1)}% · 本月已过 ${datePercent.toFixed(1)}%</span>
   </div>
   <button data-cmd="budget-info" class="daily ${over?'is-over':''}">${icon(over?'warning':'calendar',17)}<span>${over?'超支后不再分配每日额度':`含今天还剩 ${leftDays} 天`}</span>${over?'':`<strong>每天约 ${yuan(daily)}</strong>`}${icon('info',15)}</button>`;
}
function filterTags(f) {
  const tags=[];
  if(f.range!=='all')tags.push(['range',ranges[f.range]]);
  if(f.direction!=='both')tags.push(['direction',directions[f.direction]]);
  if(f.group!==-1)tags.push(['group',CATALOG[f.group][0]]);
  return tags.map(([key,label])=>buttons(`remove-tag:${key}`,label+icon('close',14),'filter-tag',`aria-label="移除条件 ${label}"`)).join('');
}
function filteredAmount(rows){
  const incoming=total(rows,true),outgoing=total(rows);
  return `<span class="result-cell"><b>${rows.length} 笔</b>${outgoing||!incoming?`<span>支出 <b class="num">${yuan(outgoing)}</b></span>`:''}${incoming?`<span class="income">收入 <b class="num">${yuan(incoming)}</b></span>`:''}</span>`;
}
function filterResult(){
  const rows=matches();
  return rows.length?buttons('list',filteredAmount(rows)+`<span class="result-link">明细${icon('right',15)}</span>`,'result','aria-label="查看筛选结果 '+rows.length+' 笔"'):
    `<div class="no-hit row"><span>没有符合条件的账单</span>${buttons('clear-filter','清空条件','link')}</div>`;
}
function filterPreview() {
  return matches().slice(0,2).map(r=>recordLine(r,'preview')).join('');
}
function filterView(){
  const tags=filterTags(state.filter);
  return `${flatTitle('filter','明细筛选')}
    ${input('query','搜索分类、金额或备注',state.filter.word,'clear-word')}
    <div class="filter-tags">${tags}${buttons('filter-options',icon('filter',16)+(tags?'筛选':'添加条件'),'filter-more')}
    ${tags||state.filter.word?buttons('clear-filter','清空','reset-filters'):''}</div>
    <div id="filter-result" aria-live="polite">${filterResult()}</div>
    <div class="filter-preview">${filterPreview()}</div>`;
}
const views={category:categoryView,keypad:keypadView,recent:recentView,budget:budgetView,filter:filterView};
function component(key){
  return `<section class="live-demo ${key} ${key==='keypad'&&state.draft.id!==null?'editing':''} ${active===key?'current':''}" id="demo-${key}" aria-label="${demos[key].title}" style="--area:${key}" data-ui>${views[key]()}</section>`;
}
function compareView(key){
  const demo=demos[key];
  return `<article class="side old">
    <div class="side-top"><h3>原版<span class="version">1.2.0 · 截图</span></h3>${buttons('original',icon('expand',15)+'看整页','link')}</div>
    <div class="frame"><img src="original/${key}.webp" alt="顺手记原版${demo.title}，Flutter 渲染截图"></div>
    <p class="why">${demo.before}</p>
   </article>
   <article class="side new"><div class="side-top"><h3>优化版</h3><span class="chip-label">${icon('grid',15)}可以试用</span></div>
    ${component(key)}<p class="why">${demo.after}</p></article>
   <div class="trial"><b>试一试</b><span>${demo.try}</span></div>`;
}
function paneHints(){
 const d=state.draft;
 if(d.id!==null)return '修改'+d.cat+' · 原金额 '+yuan(findRow(d.id).cents)+'，不会新增';
 if(!d.text && state.recent.length>3)return '已记入账本，可以接着记下一笔';
 if(!d.text)return '输入金额，或从已记回执里选一笔修改';
 if(inspectAmount(d.text).pending)return '先点「计算」，确认金额后再保存';
 return '确认保存后，回执和预算会一起更新';
}
function render(keepFocus=false){
  const lastFocused = document.activeElement?.dataset.cmd;
  const split = mode==='compare';
  document.querySelector('main').classList.toggle('split',split);
  for(const b of document.querySelectorAll('.modes [data-cmd]')) b.setAttribute('aria-pressed',String(mode===b.dataset.cmd));
  const mobileOrder=['keypad','category','recent','budget','filter'];
  document.getElementById('parts').innerHTML=(narrow.matches?mobileOrder:codes).map(k=>{
    const d=demos[k];
    return buttons('part:'+k,`${icon(d.icon,17)}<span class="long">${d.title}</span><span class="short">${d.tab}</span>`,'',`aria-label="${d.title}" aria-pressed="${active===k}"`);
  }).join('');
  const hints={category:'试着搜索「演」，不用逐组翻找',keypad:paneHints(),recent:'点「修改」改金额，更多操作里可以删除',budget:'把预算改成 3,000 元，看看超支状态',filter:'去掉一个条件，看看还剩哪几笔'};
  document.getElementById('context').innerHTML=split?`<div class="intro"><h2>${demos[active].subject}</h2></div>`:
    `<div class="intro"><div class="bookname"><h2>家庭账本</h2><span>12 月 27 日 · 周日</span></div><div class="hstack">${icon('info',16)}<span>${narrow.matches?hints[active]:paneHints()}</span></div></div>`;
  stage.className=split?'stage':'stage board';
  stage.innerHTML=split?compareView(active):codes.map(component).join('');
  document.getElementById('foot').innerHTML=`${icon('lock',14)}<span>仅使用模拟数据，刷新后还原。${split?'原版是固定画面，优化版会保留本次试记。':'五个组件共用同一本账。'}</span><span class="push">${split?'白瓷主题':'点组件右上角的「对照」查看原版'}</span>`;
  if(keepFocus&&lastFocused) [...document.querySelectorAll('button[data-cmd]')].find(b=>b.dataset.cmd===lastFocused&&b.offsetWidth>0)?.focus({preventScroll:true});
  const field=document.getElementById('expression');
  if(field)field.scrollLeft=field.scrollWidth;
}
