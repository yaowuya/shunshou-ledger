'use strict';
const drawings = {
  grid:'<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>',
  compare:'<rect x="2.5" y="4" width="19" height="16" rx="3"/><path d="M12 4v16M6 10h2m8 4h2"/>',
  reset:'<path d="M3 4v6h6M3 10a9 9 0 1 1 1.5 7"/>',
  info:'<circle cx="12" cy="12" r="9"/><path d="M12 16v-5m0-3.4v.2"/>',
  help:'<circle cx="12" cy="12" r="9"/><path d="M9.4 9a2.65 2.65 0 1 1 4.1 2.2c-1.2.8-1.5 1.2-1.5 2.5m0 3v.1"/>',
  right:'<path d="m9 5 7 7-7 7"/>',left:'<path d="m15 5-7 7 7 7"/>',down:'<path d="m6 9 6 6 6-6"/>',
  edit:'<path d="m14.5 5.5 4 4M4 20l1-5L17.5 2.5a1.5 1.5 0 0 1 2 0l2 2a1.5 1.5 0 0 1 0 2L9 19ZM13 20h8"/>',
  plus:'<path d="M4 12h16m-8-8v16"/>',minus:'<path d="M4 12h16"/>',equal:'<path d="M5 9h14M5 15h14"/>',
  close:'<path d="m6 6 12 12M18 6 6 18"/>',check:'<path stroke-width="2.3" d="m4 12 5 5L20 6"/>',
  del:'<path d="M9 5h11q2 0 2 2v10q0 2-2 2H9l-7-7Z M12 9l6 6m0-6-6 6"/>',
  trash:'<path d="M3 6h18m-16 0 1 14a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1l1-14M9 3h6m-5 7v7m4-7v7"/>',
  search:'<circle cx="10.2" cy="10.2" r="6.8"/><path d="m15.2 15.3 5.3 5.2"/>',
  calendar:'<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M7.5 3v4m9-4v4M3 10h18M8 15h3"/>',
  note:'<path d="M6 3h12a2 2 0 0 1 2 2v10l-6 6H6a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Zm8 18v-4a2 2 0 0 1 2-2h4M8 8h8m-8 4h5"/>',
  more:'<g fill="currentColor" stroke="none"><circle cx="5" cy="12" r="1.65"/><circle cx="12" cy="12" r="1.65"/><circle cx="19" cy="12" r="1.65"/></g>',
  history:'<path d="M3 4v6h6M3 10a9 9 0 1 1 1.5 7M12 7v5l3 2"/>',
  next:'<path d="M4 12h16M13 5l7 7-7 7"/>',
  filter:'<path d="M3 7h4m5 0h9M3 17h10m5 0h3"/><circle cx="9.5" cy="7" r="2.5"/><circle cx="15.5" cy="17" r="2.5"/>',
  list:'<path d="M4 3h16v18l-4-2.5-4 2.5-4-2.5L4 21ZM8 8h8m-8 5h5"/>',
  wallet:'<rect x="3" y="6" width="18" height="14" rx="3"/><path d="M19 6V4q-.5-2-3-1L5 6m16 5h-5a2 2 0 1 0 0 4h5"/>',
  warning:'<path d="M10.2 4a2.1 2.1 0 0 1 3.6 0l8 14a2.05 2.05 0 0 1-1.8 3H4a2.05 2.05 0 0 1-1.8-3ZM12 9v4m0 3v.2"/>',
  done:'<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>',
  keyboard:'<rect x="3" y="2.5" width="18" height="19" rx="3"/><path d="M7 7h10M7 12h1m3.5 0h1m3.5 0h1M7 16.5h1m3.5 0h1m3.5 0h1"/>',
  undo:'<path d="M4 10h10a6 6 0 1 1 0 12h-3M9 5l-5 5 5 5" transform="translate(0 -2)"/>',
  lock:'<rect x="4.5" y="10" width="15" height="11" rx="3"/><path d="M7 10V7a5 5 0 0 1 10 0v3m-5 5v2"/>',
  expand:'<path d="M4 9V4h5m6 0h5v5m0 6v5h-5m-6 0H4v-5"/>'
};
function icon(key, size=18) {
  return `<svg class="icon" viewBox="0 0 24 24" width="${size}" height="${size}" stroke="currentColor" stroke-width="1.75" fill="none" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true">${drawings[key]}</svg>`;
}
function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, char => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' })[char]);
}
function glyph(cat) {
  const svg = catalog.get(cat)?.svg;
  if (!svg) return icon('grid',21);
  const tone = svg.includes('#FDBA74') ? 'orange' : svg.includes('#A7F3D0') ? 'green' : svg.includes('#BAC8FF') ? 'blue' : 'ink';
  return `<span aria-hidden="true" class="glyph ${tone}">${svg}</span>`;
}
function money(n) {
  const [whole,decimal] = amountText(n).split('.');
  return `<span class="big-amount${whole.length>8?' longer':whole.length>6?' long':''}" aria-label="${yuan(n)}"><span class="currency">${n<0?'−':''}¥</span>${whole}<span class="decimal">.${decimal}</span></span>`;
}
const demos = {
  category: {
    title:'分类选择', tab:'分类', icon:'grid',
    subject:'不用猜「演唱会」在哪一类',
    before:'常用分类一眼能选到。不常用的项目要先横滑大类，再在网格里找。',
    after:'保留常用的四列位置，增加跨分类搜索。浏览大类不会替你换成第一项。',
    try:'输入「演」，选中「演唱会」。金额不变，分类变成「休闲娱乐 / 演唱会」。'
  },
  keypad: {
    title:'金额键盘',tab:'金额',icon:'keyboard',
    subject:'把「算完」和「记上」分开',
    before:'加减号挤在同一格。输入 18+5 时，金额区只显示算式。',
    after:'加减号各占一格。输入时就能核对结果，蓝色先算，黑色再存；负数不会被记成支出。',
    try:'晚餐 18 元加 5 元小菜，点「计算」再点「保存」。只按一次还没入账。'
  },
  recent: {
    title:'已记回执',tab:'已记',icon:'list',
    subject:'改一笔，不必猜叉号的意思',
    before:'点标签可以回填，旁边的 × 用于移除。两种操作紧挨在同一个小标签里。',
    after:'金额旁明确写「修改」，删除收到更多菜单里。删前确认，删错后还能撤销最近一次。',
    try:'把饮料酒水从 16.50 元改为 15 元。笔数不变，预算会多回 1.50 元。'
  },
  budget: {
    title:'预算进度',tab:'预算',icon:'wallet',
    subject:'剩下的钱，平均每天能用多少？',
    before:'原版有预算总额、剩余金额和已用进度，超支也会明确提示差额。',
    after:'加上今天在本月的位置，再把余额平分到剩下的天数。预算用完时不显示负的每日额度。',
    try:'把月预算调整到 3,000 元，观察超支差额。取消不改原值，保存才会更新。'
  },
  filter: {
    title:'明细筛选',tab:'筛选',icon:'filter',
    subject:'只去掉一个条件，其他条件留着',
    before:'收起筛选后会保留结果和条件摘要。要改一个条件，通常需要回到选择区。',
    after:'每个条件可以分别移除。输入关键词时同时更新笔数与金额，零结果时也能继续输入。',
    try:'先看近 7 天的三餐，输入「饭」。再移除时间条件，关键词和分类都会保留。'
  }
};
const codes = Object.keys(demos);
const buttons = (cmd,label,cls='',extra='')=>`<button class="${cls}" data-cmd="${cmd}" ${extra}>${label}</button>`;
const bare = (cmd,key,label,cls='')=>buttons(cmd,icon(key),`bare ${cls}`,`aria-label="${escapeHtml(label)}" title="${escapeHtml(label)}"`);
const comparison = k => buttons('versus:'+k,icon('compare',16)+'对照','compare-link',`aria-label="对照${demos[k].title}原版"`);
const countText = (n) => `<span class="counter">${n} 笔</span>`;
function flatTitle(key, name, extra='') {
  return `<div class="section-head"><h2>${name}${extra}</h2>${mode==='live'?comparison(key):''}</div>`;
}
