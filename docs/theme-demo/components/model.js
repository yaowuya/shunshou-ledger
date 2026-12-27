'use strict';

// 演示时钟和账本完全在本页中。所有费用、预算、算式均以分为整数单位。
const today = 27;
const year = 2026;
const month = 12;
const monthLength = new Date(year, month, 0).getDate();
const leftDays = monthLength - today + 1;
const maxCents = 99999999999;
const catalog = new Map();
CATALOG.forEach(([title, items], group) => {
  for (const [name, svg] of items) catalog.set(name, { group, title, svg, income: group >= 16 });
});
const weekday = d => '日一二三四五六'[new Date(year, month - 1, d).getDay()];
const dateText = d => d === today ? '今天' : d === today - 1 ? '昨天' : d === today - 2 ? '前天' : d > 0 ? `12 月 ${d} 日` : '11 月 29 日';
const byTime = (a, b) => b.day - a.day || b.time.localeCompare(a.time) || b.id - a.id;
const initial = () => SAMPLE.map(([day, time, cat, cents, note], id) => ({
  day, time, cat, cents, note, id, income: catalog.get(cat).income,
})).sort(byTime);
const blank = () => ({ id: null, income: false, cat: '晚餐', day: today, text: '', note: '', replace: false, last: '' });
const noFilter = () => ({ range: 'all', direction: 'both', group: -1, word: '' });
const startingFilter = () => ({ ...noFilter(), range: 'week', group: 0 });
const ranges = { all: '全部日期', month: '本月', week: '近 7 天', today: '今天', yesterday: '昨天' };
const directions = { both: '全部', out: '支出', in: '收入' };
const total = (items, income = false) => items.reduce((a, r) => a + (r.income === income ? r.cents : 0), 0);
const amountText = n => (Math.abs(n) / 100).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const yuan = n => `${n < 0 ? '−' : ''}¥${amountText(n)}`;
const signed = r => (r.income ? '+' : '−') + yuan(r.cents);
const fixed = n => (n / 100).toFixed(2);

function cents(text) {
  if (!/^\d{1,9}(?:\.\d{0,2})?$/.test(text)) return null;
  const [whole, part = ''] = text.split('.');
  return Number(whole) * 100 + Number(part.padEnd(2, '0'));
}
function inspectAmount(s) {
  const [left, op, right] = s.split(/([+\-])/);
  const pending = !!op;
  if (!s) return { value: 0, pending, ready: false, error: '' };
  if (pending && !right) return { value: null, pending, ready: false, error: '请输入第二个金额' };
  const value = cents(left) + (op === '-' ? -1 : 1) * (cents(right || '0') || 0);
  const error = value > maxCents ? '金额超过上限，请修改' : value <= 0 ? '金额需大于 0 元' : '';
  return { pending, value, ready: !error, error };
}
function keyStroke(d, key) {
  const t = d.replace && /^[0-9.]$/.test(key) ? '' : d.text;
  let next = t;
  const result = inspectAmount(t);
  const last = t.split(/[+\-]/).pop();
  if (key === 'clear') next = '';
  else if (key === 'del') next = t.slice(0, -1);
  else if (key === '+' || key === '-') {
    if (!t) return '请先输入一个金额';
    if (!last) next = t.slice(0, -1) + key;
    else if (!result.pending) next = t + key;
    else if (result.ready) next = fixed(result.value) + key;
    else return result.error;
  } else if (key === '=') {
    if (!result.pending || !result.ready) return result.error;
    next = fixed(result.value);
  } else if (/^[0-9.]$/.test(key)) {
    if (key === '.' && last.includes('.')) return '每个金额只能有一个小数点';
    const piece = key === '.' && !last ? '0.' : key;
    next = (last === '0' && key !== '.' ? t.slice(0, -1) : t) + piece;
    if (!/^\d{1,9}(?:\.\d{0,2})?(?:[+\-]\d{1,9}(?:\.\d{0,2})?)?$/.test(next)) {
      return '最多 9 位整数、2 位小数';
    }
  } else return '';
  d.last = key === '=' ? t : '';
  d.text = next;
  d.replace = false;
  return '';
}
function commonFor(items) {
  // 一次连记期间序号固定，不因新增或修改在手指下面跳位。
  const stats = new Map();
  for (const r of items.filter(x => !x.income)) stats.set(r.cat, (stats.get(r.cat) || 0) + 1);
  const ranked = [...stats].sort((a, b) => b[1] - a[1]).map(([cat]) => cat);
  const common = [...new Set([...ranked, '早餐','中餐','晚餐','日常用品','买菜','打车','零食','医疗','地铁','水果','超市购物','手机话费'])].slice(0, 12);
  if (!common.includes('晚餐')) common[11] = '晚餐';
  return common;
}
function newDemo() {
  const rows = initial();
  return {
    rows, common: commonFor(rows), recent: rows.filter(r => r.day === today).map(r => r.id),
    budget: 500000, draft: { ...blank(), text: '18+5', replace: true }, backup: null,
    group: -1, search: '', filter: startingFilter(), removed: null, nextId: 100, message: '',
  };
}
let state = newDemo();
function plan(limit = state.budget) {
  const spent = total(state.rows.filter(r => r.day > 0));
  const balance = limit - spent;
  return { limit, spent, balance, daily: Math.floor(Math.max(0, balance) / leftDays), percent: limit ? spent * 100 / limit : 0 };
}
function matches(filter = state.filter) {
  const word = filter.word.trim().toLowerCase().replaceAll(',', '');
  return state.rows.filter(r => {
    if (filter.range === 'week' && (r.day < today - 6 || r.day > today)) return false;
    if (filter.range === 'today' && r.day !== today) return false;
    if (filter.range === 'yesterday' && r.day !== today - 1) return false;
    if (filter.range === 'month' && r.day < 1) return false;
    if (filter.group !== -1 && filter.group !== catalog.get(r.cat).group) return false;
    if (filter.direction !== 'both' && r.income !== (filter.direction === 'in')) return false;
    const text = [r.cat, catalog.get(r.cat).title, r.note, fixed(r.cents)].join(' ').toLowerCase();
    return !word || text.includes(word);
  });
}
const findRow = id => state.rows.find(x => x.id === id);
const recentRows = () => state.recent.map(findRow).filter(Boolean);
function saveDraft() {
  const d = state.draft;
  const result = inspectAmount(d.text);
  if (result.pending || !result.ready || !d.cat || catalog.get(d.cat)?.income !== d.income) return null;
  const old = d.id === null ? null : findRow(d.id);
  if (d.id !== null && !old) return null;
  const row = { id: old ? old.id : state.nextId++, time: old?.time ?? '20:36', day: d.day,
    cents: result.value, cat: d.cat, income: d.income, note: d.note.trim() };
  state.rows = [row, ...state.rows.filter(t => t.id !== row.id)].sort(byTime);
  state.recent = [row.id, ...state.recent.filter(id => id !== row.id)];
  if (old) restoreDraft();
  else state.draft = { ...blank(), cat: row.cat, day: row.day, income: row.income };
  state.message = '';
  return { row, edited: !!old };
}
function openEdit(id) {
  const r = findRow(id);
  if (!r) return;
  if (!state.backup) state.backup = { draft: state.draft, group: state.group, search: state.search };
  state.draft = { ...blank(), cat:r.cat, day:r.day, income:r.income, text:fixed(r.cents), note:r.note, id, replace:true };
  state.group = r.income || !state.common.includes(r.cat) ? catalog.get(r.cat).group : -1;
  state.search = ''; state.message = '';
}
function restoreDraft() {
  if (state.backup) Object.assign(state, state.backup);
  else state.draft = blank();
  state.backup = null; state.message = '';
}
function removeItem(id) {
  const row = findRow(id);
  if (!row) return;
  if (state.draft.id === id) restoreDraft();
  state.removed = { row, index: state.recent.indexOf(id) };
  state.rows = state.rows.filter(r => r.id !== id);
  state.recent = state.recent.filter(k => k !== id);
}
function undoDelete(){
  if (!state.removed) return;
  const {row, index} = state.removed;
  if (!findRow(row.id)) {
    state.rows.push(row); state.rows.sort(byTime);
    if (index >= 0) state.recent.splice(index, 0, row.id);
  }
  state.removed = null;
}
console.assert(catalog.size === 144 && state.rows.length === 37 && new Set(state.rows.map(r => r.id)).size === 37, '示例账本完整');
console.assert(plan().spent === 351180 && plan().daily === 29764 && total(recentRows()) === 5250, '预算与本日示例');
console.assert(matches().length === 7 && total(matches())===19130, '近七天三餐');
console.assert(inspectAmount('18+5').value===2300 && !inspectAmount('0-5').ready && cents('0.01')===1, '分与运算');
