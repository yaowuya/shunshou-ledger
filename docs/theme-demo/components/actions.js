'use strict';

const $ = selector => document.querySelector(selector);
const all = selector => [...document.querySelectorAll(selector)];
const toast = $('#toast');
let toastTimer, keyboardNav=false, focusOnClose='', caret=null, committing=false;
const amountPattern = /^\d{1,9}(?:\.\d{0,2})?(?:[+\-](?:\d{1,9}(?:\.\d{0,2})?)?)?$/;
function notify(text, undo=false){
  clearTimeout(toastTimer);
  toast.innerHTML=`${icon('done',19)}<span>${escapeHtml(text)}</span>${undo?buttons('undo','撤销'):''}`;
  toast.hidden=false;
  toastTimer=setTimeout(()=>toast.hidden=true,undo?5500:2100);
}
function anchor(key){
  return all('button[data-cmd]').find(b=>b.dataset.cmd===key&&b.getClientRects().length);
}
function navigate(next, part=active){
  const key=codes.includes(part)?part:'keypad';
  const nextHash = next==='compare' ? '#'+key : '#live/'+key;
  if(location.hash!==nextHash)history.pushState(null,'',nextHash);
  route();
}
function route(){
  if(dialog.open)cancelPanel(true);
  const [part, target]=location.hash.slice(1).split('/');
  mode=codes.includes(part)?'compare':'live';
  active=mode==='compare'?part:codes.includes(target)?target:'keypad';
  render(keyboardNav);
  window.scrollTo(0,0);
}
function refresh(part=active, resetScroll=false){
  const keepSelection=$('#cat-grid')?.scrollTop || 0;
  if(part!==active && (narrow.matches||mode==='compare')){navigate(mode,part);return;}
  active=part;
  render(keyboardNav);
  if(!resetScroll && $('#cat-grid'))$('#cat-grid').scrollTop=keepSelection;
}
function modalBody(title,content){
  return `<section class="pop"><div class="row pop-head"><h2 id="dialog-title">${title}</h2>${iconOnly('dismiss','关闭','close',20)}</div>${content}</section>`;
}
function actions(cmd,label,negative=false){
  return `<div class="dialog-actions">${buttons('dismiss','取消')}${buttons(cmd,label,'primary'+(negative?' danger':''))}</div>`;
}
function optionGroup(choices,current,cmd){
  return `<div class="options">${Object.entries(choices).map(([k,label])=>tab(cmd+':'+k,label,k===current)).join('')}</div>`;
}
function budgetPreview(s){
  const n=cents(s.trim());
  if(n===null||n<10000)return '<span class="warning">预算至少 100 元，最多保留两位小数</span>';
  const {balance,daily}=plan(n);
  return balance<0?`按此预算，已超出 <b class="warning">${yuan(-balance)}</b>`:
    `可用 <strong>${yuan(balance)}</strong>，每天约 <strong>${yuan(daily)}</strong>`;
}
function recordMeta(r){
  return `<div class="summary-record tx">${glyph(r.cat)}<div class="tx-main"><b>${r.cat}</b><small>${dateText(r.day)} ${r.time} · ${catalog.get(r.cat).title}</small>
    ${r.note?`<small>${escapeHtml(r.note)}</small>`:''}</div><span class="num ${r.income?'income':''}">${signed(r)}</span></div>`;
}
function openPanel(which,id=-1){
  let out='';
  if(!dialog.open)focusOnClose=document.activeElement?.dataset?.cmd||'';
  modal=which;
  switch(which){
    case 'guide':
      out=modalBody('试记一顿晚餐',`<p>家庭账本里有 37 笔示例记录，其中 36 笔在 12 月。下面五个控件可以配合使用。</p>
        <div class="guide-list">${Object.entries(demos).map(([k,d])=>buttons('hint:'+k,`${icon(d.icon,19)}<span><b>${d.title}</b><small>${d.try}</small></span>${icon('right',16)}`,'wide-row')).join('')}</div>
        <p class="note">示例日期固定为 2026 年 12 月 27 日。只在本页试用，不会读取、上传或修改个人账本。</p>`);break;
    case 'reset':
      out=modalBody('还原示例？', '<p>本次试记、预算调整和筛选条件都会还原。不影响 App 中的账目。</p>'+actions('reset-ok','还原示例'));break;
    case 'original':
      out=modalBody('原版 · '+demos[active].title,`<img class="fullshot" src="original/${active}-full.webp" alt="1.2.0 原版完整页面，固定测试样本">`);break;
    case 'groups': {
      const groups=CATALOG.map(([name,items],k)=>[k,name,items.length]).filter(([k])=>(k>=16)===state.draft.income);
      if(!state.draft.income)groups.unshift([-1,'常用',state.common.length]);
      out=modalBody(state.draft.income?'浏览收入分类':'浏览支出分类',`<div class="group-menu">${groups.map(([k,name,n])=>buttons(`group:${k}`,`${name} <span>${n}</span>`,'',`aria-pressed="${k===state.group}"`)).join('')}</div><p class="note">只浏览分组不会改变当前选择。点选具体分类后，才会用于这笔账。</p>`);break;
    }
    case 'note':
      out=modalBody('编辑备注',`<label>本笔备注<textarea id="note" rows="3" maxlength="2000" placeholder="例如：多加一份小菜">${escapeHtml(state.draft.note)}</textarea></label>`+actions('apply-note','完成'));break;
    case 'date':
      out=modalBody('2026 年 12 月',`<div class="date-grid">${[...'一二三四五六日'].map(x=>`<span>${x}</span>`).join('')}<span></span>${Array.from({length:monthLength},(_,i)=>buttons('date-set:'+(i+1),i+1,'tab',`aria-pressed="${i+1===state.draft.day}" ${i>=today?'disabled':''}`)).join('')}</div><p class="note">演示日期：12 月 27 日。可以补记本月更早的账目。</p>`);break;
    case 'budget-edit':
      out=modalBody('调整 12 月预算',`<label>每月预算金额（元）<input type="text" id="budget-value" inputmode="decimal" value="${fixed(state.budget)}" maxlength="12" autocomplete="off" aria-describedby="budget-preview"></label>
      <div class="options budget-presets">${[3000,4000,5000,6000].map(n=>buttons('preset:'+n,`¥${n.toLocaleString('en-US')}`,'tab')).join('')}</div>
      <p class="preview-plan" id="budget-preview" aria-live="polite">${budgetPreview(fixed(state.budget))}</p>${actions('budget-apply','保存预算')}`);break;
    case 'budget-info': {
      const p=plan();
      out=modalBody('这条刻度怎么看？',`<p>蓝色进度表示已经用掉的预算，超过上限时整条变成橙色。黑色短线表示今天在本月的位置。</p><div class="note"><p>已花 ${yuan(p.spent)} / ${yuan(p.limit)}，占 ${p.percent.toFixed(1)}%。</p><p>今天是第 27 天，占本月 31 天的 ${(today/monthLength*100).toFixed(1)}%。</p></div>
        <h3>每日参考额度</h3><p>${p.balance<0?'本月超出预算 '+yuan(-p.balance)+'，不再显示每日额度。':`${yuan(p.balance)} ÷ ${leftDays} 天（含今天）≈ ${yuan(p.daily)}。向下取整到分。`}</p><p>这里只计算本月支出，收入不增加预算。这是参考额度，并非账户余额。</p>${buttons('budget-edit','调整月预算','primary full')}`);break;
    }
    case 'filter-options': {
      const f=tempFilter;
      const groups=CATALOG.map(([label],value)=>({label,value})).filter(g=>f.direction==='both'||(g.value>=16)===(f.direction==='in'));
      groups.unshift({label:'全部分类',value:-1});
      out=modalBody('筛选明细',`<h3>日期</h3>${optionGroup(ranges,f.range,'set-range')}
        <h3>收支</h3>${optionGroup(directions,f.direction,'set-type')}
        <label>分类<select id="filter-group">${groups.map(g=>`<option value="${g.value}" ${g.value===f.group?'selected':''}>${g.label}</option>`).join('')}</select></label>
        ${f.word?`<p class="note">保留搜索：${escapeHtml(f.word)}</p>`:''}
        <div class="dialog-actions">${buttons('options-reset','清空条件')}${buttons('filter-apply',`查看 ${matches(f).length} 笔`,'primary')}</div>`);break;
    }
    case 'all-recent':case 'list': {
      const items=which==='all-recent'?recentRows():matches();
      let previousDate;
      const content=items.map(r=>{
        const day=previousDate===r.day||which==='all-recent'?'':`<div class="group-label">${dateText(r.day)} · 周${weekday(r.day)}</div>`;
        previousDate=r.day;return day+recordLine(r,'result-row');
      }).join('');
      out=modalBody(which==='all-recent'?'本次已记':'筛选结果',`<div class="summary-record">${filteredAmount(items)}</div><div class="list-scroller">${content||'<p>没有账单</p>'}</div>`);break;
    }
    case 'more':case 'confirm-delete': {
      const row=findRow(id);if(!row)return;
      const body=recordMeta(row);
      if(which==='more')out=modalBody('账单操作',body+
        buttons('edit:'+id,icon('edit')+'修改这笔','wide-row')+
        buttons('copy:'+id,icon('plus')+'再记一笔','wide-row')+
        buttons('confirm-delete:'+id,icon('trash')+'删除这笔账单','wide-row danger-copy'));
      else out=modalBody('删除这笔账单？',body+'<p>删除后，明细和预算将重新计算。可以撤销最近一次删除。</p>'+actions('delete-ok:'+id,'确认删除',true));
      break;
    }
    case 'swap-edit':
      out=modalBody('放弃当前修改？','<p>放弃后会打开另一笔账单，原账单保持不变。</p>'+actions('swap-ok:'+id,'放弃修改',true));break;
    case 'copy-confirm':
      out=modalBody('用这笔替换输入框内容？',recordMeta(findRow(id))+'<p>仅填入输入框，不会直接保存。正在填写的内容将被替换。</p>'+actions('copy-ok:'+id,'替换内容'));break;
    default:return;
  }
  dialog.innerHTML=out;
  if(!dialog.open)dialog.showModal();
  dialog.scrollTop=0;
  const field=dialog.querySelector('input,textarea');
  if(field){field.focus();if(field.tagName==='INPUT')field.select();}
  else if(keyboardNav)dialog.querySelector('button')?.focus({preventScroll:true});
}
function cancelPanel(silent=false){
  if(dialog.open)dialog.close();
  modal='';dialog.replaceChildren();
  if(!silent && keyboardNav && focusOnClose)anchor(focusOnClose)?.focus({preventScroll:true});
}
function takeEdit(id) {
  if(!findRow(id))return;
  cancelPanel(true);openEdit(id);caret=null;refresh('keypad',true);
  const field=$('#expression');if(field){field.focus({preventScroll:true});field.select();}
  $('#demo-keypad')?.scrollIntoView({block:'nearest'});
}
function setCaret(field){
  if(!field)return;
  caret={ start:field.selectionStart, end:field.selectionEnd };
}
function updateKeyboard(restoreFocus=false){
  const el=$('#demo-keypad');if(!el)return;
  const last=document.activeElement?.dataset.cmd;
  el.innerHTML=keypadView();
  if(mode==='live')$('#context .hstack span').textContent=paneHints();
  const field=$('#expression');
  if(restoreFocus)field.focus({preventScroll:true});
  else if(keyboardNav&&last)anchor(last)?.focus({preventScroll:true});
  if(caret)field.setSelectionRange(caret.start,caret.end);
  else field.setSelectionRange(field.value.length,field.value.length);
  if(!caret||caret.end===field.value.length)field.scrollLeft=field.scrollWidth;
}
function hitKey(key,retainFocus=false){
  const d=state.draft;
  let message='';
  if(caret && (!d.replace || key==='del') && !['clear','='].includes(key) && (caret.start!==caret.end || caret.end<d.text.length)){
    const {start,end}=caret;
    const from=key==='del'&&start===end?Math.max(start-1,0):start;
    const insert=key==='del'?'':key;
    let next=d.text.slice(0,from)+insert+d.text.slice(end), pos=from+insert.length;
    if(next.startsWith('.')){next='0'+next;pos++;}
    if(!next||amountPattern.test(next)){
      d.text=next;d.last='';d.replace=false;caret={start:pos,end:pos};
    }else message='请检查算式与小数位数';
  }else{
    caret=null;
    if(key==='00'){
      const trial={...d};message=keyStroke(trial,'0')||keyStroke(trial,'0');
      if(!message)Object.assign(d,trial);
    }else message=keyStroke(d,key);
  }
  state.message=message;
  updateKeyboard(retainFocus);
}
function commit(){
  const result=inspectAmount(state.draft.text);
  if(committing||!result.ready)return;
  if(result.pending){hitKey('=');return;}
  committing=true;
  const saved=saveDraft();caret=null;
  if(saved){
    const {edited,row}=saved;
    refresh(narrow.matches||mode==='compare'?'recent':'keypad');
    notify(`${edited?'已修改':'已记下'} · ${row.cat} ${yuan(row.cents)}`);
  }
  committing=false;
}
function chooseDirection(incoming){
  if(state.draft.income===incoming)return;
  Object.assign(state.draft,{income:incoming,cat:incoming?'工资收入':'晚餐'});
  state.group=incoming?16:-1;state.search='';refresh('keypad',true);
}
function handle(cmd){
  const [action,arg]=cmd.split(':');
  switch(action){
    case 'live':case 'compare':navigate(action);break;
    case 'versus':navigate('compare',arg);break;
    case 'part':navigate(mode,arg);break;
    case 'hint':cancelPanel(true);navigate('compare',arg);break;
    case 'to-keypad':navigate(mode,'keypad');break;
    case 'pick-page':
      if(mode==='compare'||narrow.matches)navigate(mode,'category');
      else {$('#find-category').focus();$('#find-category').select();}
      break;
    case 'guide':case 'original':case 'reset':case 'note':case 'date':case 'groups':
    case 'budget-edit':case 'budget-info':case 'all-recent':case 'list':openPanel(action);break;
    case 'dismiss':cancelPanel();break;
    case 'reset-ok':
      cancelPanel(true);state=newDemo();caret=null;refresh(active,true);notify('示例已还原');break;
    case 'group':
      state.group=Number(arg);state.search='';cancelPanel(true);refresh('category',true);break;
    case 'cat':
      state.draft.cat=arg;state.message='';
      if(state.search){state.group=catalog.get(arg).group;state.search='';}
      if(mode==='live'&&narrow.matches)navigate('live','keypad');
      else refresh('category',true);
      $('#cat-grid .pick[aria-pressed="true"]')?.scrollIntoView({block:'nearest'});
      break;
    case 'clear-cat':state.search='';refresh('category',true);$('#find-category')?.focus({preventScroll:true});break;
    case 'direction':chooseDirection(arg==='in');break;
    case 'key':hitKey(arg);break;
    case 'commit':commit();break;
    case 'date-prev':state.draft.day=state.draft.day===26?today:26;refresh('keypad');break;
    case 'date-set':state.draft.day=Number(arg);cancelPanel(true);refresh('keypad');break;
    case 'apply-note':state.draft.note=$('#note').value.trim();cancelPanel(true);refresh('keypad');break;
    case 'cancel-edit':restoreDraft();caret=null;refresh('keypad',true);break;
    case 'more':case 'confirm-delete':openPanel(action,Number(arg));break;
    case 'edit':
      if(state.draft.id!==null&&state.draft.id!==Number(arg))openPanel('swap-edit',Number(arg));
      else if(state.draft.id===Number(arg)){cancelPanel(true);navigate(mode,'keypad');}
      else takeEdit(Number(arg));
      break;
    case 'swap-ok':takeEdit(Number(arg));break;
    case 'copy':openPanel('copy-confirm',Number(arg));break;
    case 'copy-ok': {
      const r=findRow(Number(arg));if(!r)break;
      cancelPanel(true);restoreDraft();caret=null;
      Object.assign(state.draft,{cat:r.cat,income:r.income,text:fixed(r.cents),note:r.note,replace:true,day:today,id:null,last:''});
      state.group=catalog.get(r.cat).group;state.search='';refresh('keypad',true);notify('内容已填入，尚未保存');break;
    }
    case 'delete-ok':cancelPanel(true);removeItem(Number(arg));caret=null;refresh();notify('已删除一笔',true);break;
    case 'undo':if(state.removed){undoDelete();refresh();notify('已恢复该笔账单');}break;
    case 'preset':{
      const f=$('#budget-value');f.value=arg;$('#budget-preview').innerHTML=budgetPreview(arg);break;
    }
    case 'budget-apply':{
      const field=$('#budget-value');const n=cents(field.value.trim());
      if(!n||n<10000){field.focus();$('#budget-preview').innerHTML=budgetPreview(field.value);break;}
      state.budget=n;cancelPanel(true);refresh('budget');notify('预算已更新');break;
    }
    case 'clear-word':state.filter.word='';refresh('filter');$('#query')?.focus({preventScroll:true});break;
    case 'filter-options':tempFilter={...state.filter};openPanel(action);break;
    case 'set-range':tempFilter.range=arg;openPanel('filter-options');if(keyboardNav)anchor(cmd)?.focus();break;
    case 'set-type':
      tempFilter.direction=arg;
      if(tempFilter.group>=0&&arg!=='both'&&(tempFilter.group>=16)!==(arg==='in'))tempFilter.group=-1;
      openPanel('filter-options');if(keyboardNav)anchor(cmd)?.focus();break;
    case 'options-reset':tempFilter=noFilter();openPanel('filter-options');break;
    case 'filter-apply':state.filter={...tempFilter};cancelPanel(true);refresh('filter');break;
    case 'remove-tag':state.filter[arg]=noFilter()[arg];refresh('filter');break;
    case 'clear-filter':state.filter=noFilter();refresh('filter');break;
  }
}
function updateFilterOutput(){
  $('#filter-result').innerHTML=filterResult();
  $('.filter-preview').innerHTML=filterPreview();
  const needed=!!(state.filter.word||filterTags(state.filter));
  if(needed&&!$('.reset-filters'))$('.filter-tags').insertAdjacentHTML('beforeend',buttons('clear-filter','清空','reset-filters'));
  if(!needed)$('.reset-filters')?.remove();
}
document.addEventListener('input',({target:t})=>{
  if(t.id==='find-category'){
    state.search=t.value;$('#cat-grid').innerHTML=displayCats();$('#cat-grid').scrollTop=0;
    $('#cat-count').textContent=t.value.trim()?`找到 ${visibleCats().length} 项`:'当前分类';
    t.nextElementSibling.hidden=!t.value;
  }else if(t.id==='query'){
    state.filter.word=t.value;t.nextElementSibling.hidden=!t.value;updateFilterOutput();
  }else if(t.id==='budget-value'){
    $('#budget-preview').innerHTML=budgetPreview(t.value);
  }else if(t.id==='expression'){
    const text=t.value.replaceAll('−','-');
    if(!text || amountPattern.test(text)){
      Object.assign(state.draft,{text,last:'',replace:false});state.message='';setCaret(t);
    }else state.message='输入无效，原金额已保留';
    updateKeyboard(true);
  }
});
document.addEventListener('change',({target})=>{
  if(target.id==='filter-group'){
    tempFilter.group=Number(target.value);
    $('[data-cmd="filter-apply"]').textContent=`查看 ${matches(tempFilter).length} 笔`;
  }
});
document.addEventListener('paste',event=>{
  if(event.target.id!=='expression')return;
  event.preventDefault();
  const field=event.target, raw=event.clipboardData?.getData('text/plain')??'';
  const next=(field.value.slice(0,field.selectionStart)+raw+field.value.slice(field.selectionEnd)).replaceAll('−','-');
  if(!raw||/[\r\n]/.test(raw)||!amountPattern.test(next)){
    state.message='只接受单行金额或算式，原值已保留';setCaret(field);updateKeyboard(true);return;
  }
  state.draft.text=next;state.draft.replace=false;state.draft.last='';state.message='';
  const end=field.selectionStart+raw.length;caret={start:end,end};updateKeyboard(true);
});
document.addEventListener('pointerdown',e=>{
  keyboardNav=false;
  if(e.target.closest('#expression'))state.draft.replace=false;
  if(document.activeElement?.id==='expression'&&e.target.closest('.padkey'))setCaret(document.activeElement);
});
document.addEventListener('pointerup',e=>{if(e.target.id==='expression')setCaret(e.target);});
document.addEventListener('keyup',e=>{if(e.target.id==='expression')setCaret(e.target);});
document.addEventListener('keydown',e=>{
  if(e.key==='Tab')keyboardNav=true;
  if(e.isComposing||e.ctrlKey||e.metaKey||e.altKey)return;
  if(dialog.open){if(e.key==='Enter'&&e.target.id==='budget-value'){e.preventDefault();handle('budget-apply');}return;}
  if(e.key==='Escape'&&mode==='compare'){e.preventDefault();navigate('live');return;}
  const inField=e.target.id==='expression';
  if(!inField&&e.target.matches('input,select,textarea'))return;
  if(!$('#expression')?.getClientRects().length)return;
  if(e.key==='Enter'&&!e.target.closest('button')){e.preventDefault();if(!e.repeat)commit();return;}
  const key=e.key==='Backspace'?'del':e.key==='Delete'?'clear':/^[0-9+.=\-]$/.test(e.key)?e.key:'';
  if(!key)return;
  e.preventDefault();if(inField)setCaret(e.target);hitKey(key,inField);
});
let lastTapSaved = false;
document.addEventListener('click',e=>{
  const button=e.target.closest('button[data-cmd]');
  if(button&&!button.disabled){
    // 同一位置的“计算 → 保存”是两个有效动作。仅阻止已成功保存后的重复提交。
    const submit = button.dataset.cmd==='commit';
    if(submit && e.detail>1 && lastTapSaved)return;
    lastTapSaved = submit && !inspectAmount(state.draft.text).pending;
    handle(button.dataset.cmd);
  }else if(e.target===dialog)cancelPanel();
});
dialog.addEventListener('cancel',event=>{event.preventDefault();cancelPanel();});
window.addEventListener('hashchange',route);
narrow.addEventListener('change',()=>{if(!dialog.open)render()});
for(const [key,symbol] of Object.entries({live:'grid',compare:'compare',guide:'help',reset:'reset'})){
  const b=anchor(key);b.innerHTML=icon(symbol,17)+`<span>${b.textContent}</span>`;
}
route();
