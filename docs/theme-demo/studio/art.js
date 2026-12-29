// 配色、线性图标与原创情境插图。无远程请求。
const THEMES = [
  {name:'薄荷留白', short:'薄荷', lead:'本月花了多少？', hint:'月支出和剩余预算放在一起', tip:'适合每天记几笔。月支出最醒目，卡片下方直接核对今天的账。', trial:'点一下预算，试试把 5,000 元改成 3,000 元。', swatch:['#c1f4db','#116b50','#fafefa']},
  {name:'午夜节拍', short:'午夜', lead:'最近哪天花得多？', hint:'点亮一周里花得最多的一天', tip:'适合睡前复盘。用一周的高低起伏找出大额消费，金额仍用正负号区分。', trial:'点最高的周三，看看这天买了什么。', swatch:['#171817','#c3fc62','#4a5045']},
  {name:'桃桃手账', short:'桃桃', lead:'今天都记了什么？', hint:'按日回看，给备注多一点位置', tip:'适合把账单当生活记录。翻日期找一顿饭，先看到自己写的备注，分类留在下一行。', trial:'选周六回看电影，再点开这笔账。', swatch:['#ffc6d9','#a72b55','#fff6f3']},
  {name:'蓝调海岸', short:'海岸', lead:'到月底还能花多少？', hint:'剩余预算换算为每天可用额', tip:'适合想控制月度开支的人。把预算剩余平分到余下的日子，包含今天，不把它当作账户余额。',trial:'加一笔支出，看看每天可用额如何变化。', swatch:['#bfe6ff','#1258c3','#fff']},
  {name:'周末小票', short:'小票', lead:'今天的数对得上吗？', hint:'把每天的流水排成一张收据', tip:'适合收工后集中对账。每笔收支按时间列在票面，支出小计留在撕口上方。',trial:'用加法记一笔晚餐，再点这行修改金额。', swatch:['#f9f6ec','#c33520','#23211e']}
];
const ICONS = {
 book:'<path d="M5 19V5a2 2 0 0 1 2-2h12v14H7a2 2 0 1 0 0 4h12M18 18v2M14 3v7l-2-1.5-2 1.5V3"/>',
 left:'<path d="m15 5-7 7 7 7"/>',right:'<path d="m9 5 7 7-7 7"/>',down:'<path d="m6 9 6 6 6-6"/>',
 close:'<path d="m6 6 12 12M18 6 6 18"/>', check:'<path d="m4 12 5 5L20 6"/>',add:'<path d="M12 4v16M4 12h16"/>',
 home:'<path d="m3 10 9-7.5L21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2ZM9 16h6"/>',
 bills:'<path d="M5 3h14v18l-3.5-2-3.5 2-3.5-2L5 21ZM9 8h6M9 13h5"/>',
 stats:'<path d="M3.5 19V11a1.5 1.5 0 0 1 3 0v8M10.5 19V5a1.5 1.5 0 0 1 3 0v14M17.5 19v-6a1.5 1.5 0 0 1 3 0v6"/>',
 settings:'<path d="m10 3 .5-1h3L15 5l3-.3 2 2-1 3 2.8 1.1V14l-2.5 1 .7 3-2.5 2.2-2.7-.8-1.2 2.4h-3.5l-1.2-2.5-3.2.5L4 17.6l.8-2.7L2 13.5V10l2.7-1L4 6.3l2.3-2.2L9 5Z"/><circle cx="12" cy="12" r="3.4"/>',
 date:'<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M7.5 3v4m9-4v4M3 10h18M8 15h3"/>',
 eye:'<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>',
 off:'<path d="m3 3 18 18M9 5.5q8-2 13 6.5l-2 3M5 7q-2 2-3 5c4 7 10 9 16 5M9 10q-1 5 5 5"/>',
 edit:'<path d="m15.5 4.5 4 4M4 20l1-5L17.5 2.5a1.5 1.5 0 0 1 2 0l2 2a1.5 1.5 0 0 1 0 2L9 19ZM13 20h8"/>',
 reset:'<path d="M3 4v6h6M3 10a9 9 0 1 1 1.5 7"/>',compare:'<rect x="2.5" y="4" width="19" height="16" rx="3"/><path d="M12 4v16"/>',
 grid:'<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',
 backspace:'<path d="M9 5h11q2 0 2 2v10q0 2-2 2H9l-7-7Z M12 9l6 6m0-6-6 6"/>',
 next:'<path d="M4 12h16M13 5l7 7-7 7"/>', diag:'<path d="M6 18 18 6M7 6h11v11"/>',
 search:'<circle cx="10" cy="10" r="6.5"/><path d="m15 15 6 6"/>',
 wallet:'<path d="M20 8V6H6a2 2 0 0 1 0-4h12M4 4v14q0 3 3 3h13V9H7M20 13h-4a2 2 0 0 0 0 4h4"/>',
 in:'<path d="M12 4v16m-6-7 6 7 6-7"/>',out:'<path d="M12 20V4m-6 7 6-7 6 7"/>',
 cut:'<path d="M5 5h14v14H5zM8 2v6M16 2v6M8 16v6M16 16v6"/>',
 pin:'<path d="M5 16h5L12 22l2-6h5l-3-4V6l2-2H6l2 2v6Z"/>',
 info:'<circle cx="12" cy="12" r="9"/><path d="M12 11v5m0-9v.4"/>'
};
function ic(name,w=18){return `<svg class="ic" width="${w}" height="${w}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.75" aria-hidden="true">${ICONS[name]}</svg>`;}
function bar(){return `<div class="system" aria-hidden="true"><b>20:36</b><svg width="69" height="13" fill="currentColor" viewBox="0 0 69 13"><rect y="8" width="3" height="5" rx="1"/><rect x="4.5" y="6" width="3" height="7" rx="1"/><rect x="9" y="3.5" width="3" height="9.5" rx="1"/><rect x="13.5" y="1" width="3" height="12" rx="1"/><path d="M22 4a13 13 0 0 1 18 0l-2 2a10 10 0 0 0-14 0Zm3.5 3.5a8 8 0 0 1 11 0l-2 2a5 5 0 0 0-7 0Zm3.5 3a3 3 0 0 1 4 0L31 13Z"/><rect x="45" y="1.5" width="21" height="10.5" rx="2.5" opacity=".75" fill="none" stroke="currentColor"/><rect x="46.5" y="3" width="16.5" height="7.5" rx="1.5"/><rect x="67.5" y="5" width="1.5" height="4" rx=".75"/></svg></div>`;}
// 一只从手账里抽出来的纸钱包：插页、票根、零钱及折面。
const WALLET=`<svg viewBox="0 0 160 140" aria-hidden="true" class="walletArt">
  <ellipse cx="84" cy="121" rx="54" ry="7" fill="#abdcca"/>
  <g transform="rotate(11 84 78)" stroke-linejoin="round">
   <path fill="#14533e" d="M22 53Q22 46 33 42L96 19Q105 15 107 23L111 37H125Q134 37 134 49V95L39 116Z"/>
   <path fill="#2aa977" d="M22 52q2-6 16-7l82-7q14 0 14 8v57l-96 8Z"/>
   <g transform="rotate(-18 73 49)"><rect x="38" y="22" width="80" height="64" rx="5" fill="#faffee"/><path d="M50 32h26m-26 7h54m-54 6h47m-47 7h16" stroke="#8cb9a1" stroke-width="3"/><path d="M94 22v20l6-6 6 6V22" fill="#ff805b"/></g>
   <path d="M21 55Q21 49 28 49l95 6Q134 56 134 64v47q0 9-10 8l-91-6q-12-1-12-10Z" fill="#23865c"/>
   <path d="M21 54q3 4 9 4l94 5q6 0 6 8v42q0 9-9 8l-88-4q-12-1-12-10Z" fill="#4fc895"/>
   <path d="M22 107q0 9 11 10l89 4q7 0 8-7L23 60Z" fill="#38b483"/>
   <path d="M135 77h-24a11 11 0 0 0-1 22h25q4 0 4-4V81q0-4-4-4Z" fill="#135640"/><circle cx="111" cy="88" r="4.5" fill="#cef990"/>
   <path d="M35 70q-5 0-5 6v27q0 5 7 5l60 4" stroke="#c6f5d8" stroke-width="1.6" stroke-dasharray="2 4" fill="none"/>
  </g>
  <g transform="rotate(-18 43 106)"><ellipse cx="39" cy="108" rx="23" ry="25" fill="#cd8020"/><ellipse cx="35" cy="106" rx="22" ry="24" fill="#ffce59" stroke="#ffdf80" stroke-width="2"/><ellipse cx="35" cy="106" rx="16.5" ry="18" fill="none" stroke="#eaa32c" stroke-width="2"/><path d="m27 96 8 10 8-10m-8 10v11m-7-11h14m-14 5h14" stroke="#a65c16" stroke-linecap="round" stroke-width="2.8" fill="none"/></g>
  <path d="m138 21 3 8 8 3-8 3-3 8-3-8-8-3 8-3Z" fill="#148459"/><path d="m20 10 2 6 6 2-6 2-2 6-2-6-6-2 6-2Z" fill="#fff"/>
</svg>`;
// 桃桃和它的铅笔；耳朵、尾巴、脸、书页均用轮廓绘制。
const CAT=`<svg viewBox="0 0 170 142" class="catArt" aria-hidden="true"><g stroke="#572338" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">
 <path d="M129 113c48 5 33-47 19-29-7 10 7 18-20 18" fill="#fffaf3"/>
 <path d="M47 127Q42 76 94 74q47 2 45 52" fill="#fffaf3"/>
 <path d="M50 83q-16-3-12-25l7-37q2-13 11-6l21 12q12-3 24 0l22-13q9-6 10 6l6 35q7 36-51 35-25 0-38-7Z" fill="#fffbf2"/>
 <path d="m49 38 3-15 14 9m48-1 12-9 3 15" fill="#ffaaba" stroke="none"/>
 <path d="M78 27q8-3 20 0l-2 11q-4 10-7-1-2 11-7 3Z" fill="#ea8973" stroke="none"/>
 <path d="M66 53v6m43-6v6" stroke-width="5"/><path d="M80 64q4 7 9 0 4 7 9 0m-11-4h4m-3 1 1 2" fill="none" stroke-width="2.5"/>
 <path d="m40 62-15-4m16 11-15 2m112-9 14-3m-14 10 13 3" stroke-width="2"/>
 <g fill="#ffa6b5" stroke="none"><ellipse cx="58" cy="66" rx="8" ry="4"/><ellipse cx="117" cy="66" rx="8" ry="4"/></g>
 <path d="M39 101q22-7 44 5 21-13 52-6l6 28q-31-5-55 7-20-10-56-5Z" fill="#ed668f"/>
 <path d="M40 93q22-5 44 6 22-12 49-7l6 30q-29-5-54 8-21-11-52-5Z" fill="#fffcf2"/><path d="m84 99 1 31" fill="none"/>
 <path d="m96 107 22-5m-22 13 14-4m-58-6 18 3m-21 5 13 2" stroke="#d8959e" stroke-width="2"/>
 <path d="m125 95 15-36 8 4-15 36-8 8Z" fill="#ffcc4d" stroke-width="2.5"/>
 <path d="M137 92c20 7 12 26-4 18-13-7-4-23 4-18ZM41 94c-16-5-22 14-7 18 12 3 20-13 7-18Z" fill="#fffbf2"/>
 </g><path fill="#da3f73" d="M12 43C-5 31 6 20 13 29c7-13 21 0-1 14Zm137-27c-7-9 3-16 6-6 9-6 13 6-4 9Z"/></svg>`;
const SEA=`<svg viewBox="0 0 390 208" preserveAspectRatio="none" class="seaArt" aria-hidden="true">
<path fill="#e8f7ff" d="M182 107c5-16 32-15 37-7 1-20 21-23 32-15 2-29 40-47 64-15 18-14 38-10 42 5q24-14 33-8v52H182Z"/>
<path fill="#fffdf3" d="M267 37q3-10 13-6c4-17 25-15 28-3q11-3 15 9ZM195 79q3-6 13-6c2-12 19-11 22 1q10-1 12 5Z"/>
<circle cx="341" cy="59" r="22" fill="#ffce61"/>
<path fill="#87bfeb" d="m122 138 67-31 25 7 39-20 40 16 40-5 47-17 10-5v69Z"/>
<path fill="#5094db" d="M0 125q38-7 67-1t66 1q32-8 51-4t56 10q46-20 79-19t71-23v53H0Z"/>
<path fill="#2274d5" d="M0 131h390v77H0Z"/><path fill="#4aa7f1" d="M0 131h390v15l-63 6-138-2-54-4-65 11-70-5Z"/>
<path fill="#0957b3" d="M390 109q-32 13-43 10-9-1-25 6l-12 6h80ZM0 109l36 6 15 9 47 7H0Z"/>
<g stroke="#eefaff" stroke-linecap="round" stroke-width="1.3" opacity=".84"><path d="M35 139h37m42 0h19m28 4h58m-31 8h32m-143-1h13m-77 14h43m51 14h50m-40 7h20m104-18h94m-81 5h39m12 14h38m-50 7h24m30-53h33"/></g>
<g transform="translate(271 96)"><path d="M0-12v71" fill="none" stroke="#073768" stroke-width="2"/><path d="M-4-8v58h-37Q-27 41-4-8Z" fill="#fff"/><path d="M3 6v44h22Q16 36 3 6Z" fill="#ff8354"/><path d="M-44 55h73l-9 10h-54Z" fill="#113867"/><path d="M-42 55h70l-4 4h-62Z" fill="#fff"/><path d="M1-12 17-8 1-4Z" fill="#f35425"/></g>
<path d="m235 56q6-6 13 0 2-8 10-7m-32 12q3-3 8 0 1-5 5-5" fill="none" stroke="#144583" stroke-width="1.9" stroke-linecap="round"/>
<path fill="#0b488d" d="M0 169q26-9 51 8l10 3 28 17 34 11H0Zm390-27-21 1-14 19-23 3-8 9-17 3-12 31h95Z"/>
<path fill="#12635e" d="M0 154q20-11 23 6 12-4 17 13 17-7 19 8l21 9 8 18H0Zm390 7q-13-3-18 8-12-3-21 13l-18 9-12 17h69Z"/>
<path fill="#52ac83" d="M0 168q14-8 27 6l14 12q20 2 29 22H0Zm390 6-23 15-18 19h41Z"/>
</svg>`;
function barcode(date,amount){
 const key=`${date}${amount}`;let x=0,rects='';
 for(let i=0;i<84;i++){
   const d=Number(key[i%key.length]); const w=1+((d+i*3)%5)*.54;
   rects+=`<rect x="${x}" y="0" width="${w}" height="28"/>`;x+=w+1+(d+i)%3;
 }
 return `<svg aria-hidden="true" class="barcode" viewBox="0 0 ${x} 28" fill="currentColor" preserveAspectRatio="none">${rects}</svg>`;
}
