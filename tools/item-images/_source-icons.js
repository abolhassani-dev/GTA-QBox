// each icon: 100x100 SVG body
const bag = (fill, inner) => `
  <defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".55"/><stop offset="1" stop-color="#cfd8dc" stop-opacity=".35"/></linearGradient></defs>
  <rect x="22" y="14" width="56" height="74" rx="6" fill="url(#bg)" stroke="#90a4ae" stroke-width="2"/>
  <rect x="22" y="14" width="56" height="9" rx="3" fill="#e53935"/><rect x="22" y="23" width="56" height="2" fill="#b71c1c"/>
  ${inner}
  <path d="M30 30 L36 30 L36 80" stroke="#fff" stroke-opacity=".7" stroke-width="3" fill="none" stroke-linecap="round"/>`;
const bud = (c1, c2, x=50, y=55, s=1) => `
  <g transform="translate(${x} ${y}) scale(${s})">
    <ellipse cx="0" cy="0" rx="17" ry="22" fill="${c1}"/>
    <ellipse cx="-9" cy="-6" rx="9" ry="12" fill="${c2}"/><ellipse cx="9" cy="-4" rx="9" ry="13" fill="${c2}"/>
    <ellipse cx="0" cy="-14" rx="8" ry="10" fill="${c2}"/><ellipse cx="0" cy="8" rx="11" ry="12" fill="${c2}" opacity=".8"/>
    <g stroke="#ff9800" stroke-width="1.6" stroke-linecap="round"><path d="M-6 -10 l-4 -4"/><path d="M5 -2 l5 -3"/><path d="M-3 6 l-5 2"/><path d="M6 10 l4 3"/><path d="M1 -18 l1 -5"/></g>
    <g fill="#fff" opacity=".55"><circle cx="-8" cy="-2" r="1.2"/><circle cx="6" cy="-10" r="1"/><circle cx="3" cy="6" r="1.2"/><circle cx="-4" cy="12" r="1"/></g>
  </g>`;
const shroom = (cap, x=50, y=50, s=1, dry=false) => `
  <g transform="translate(${x} ${y}) scale(${s})">
    <path d="M-7 4 C-8 18 -5 30 0 32 C5 30 8 18 7 4 Z" fill="${dry?'#bcaaa4':'#f5f0e6'}" stroke="#a1887f" stroke-width="1.5"/>
    <path d="M-26 6 C-26 -16 26 -16 26 6 C14 2 -14 2 -26 6 Z" fill="${cap}" stroke="#5d4037" stroke-width="1.5"/>
    <g fill="#fff3e0" opacity=".85"><circle cx="-12" cy="-4" r="2.6"/><circle cx="6" cy="-8" r="2"/><circle cx="14" cy="-1" r="2.3"/></g>
  </g>`;
const leaf = (x, y, r, c) => `<g transform="translate(${x} ${y}) rotate(${r})"><path d="M0 0 C-12 -10 -12 -30 0 -40 C12 -30 12 -10 0 0 Z" fill="${c}" stroke="#1b5e20" stroke-width="1.5"/><path d="M0 -2 L0 -36" stroke="#1b5e20" stroke-width="1.2"/></g>`;
const pot = (body, rim, deco='') => `
  <defs><linearGradient id="pg" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="${body}" stop-opacity=".75"/><stop offset=".45" stop-color="${body}"/><stop offset="1" stop-color="${body}" stop-opacity=".6"/></linearGradient></defs>
  <path d="M24 34 L76 34 L68 88 L32 88 Z" fill="url(#pg)" stroke="#263238" stroke-width="2"/>
  <rect x="20" y="26" width="60" height="11" rx="3" fill="${rim}" stroke="#263238" stroke-width="2"/>
  <ellipse cx="50" cy="28" rx="27" ry="3" fill="#4e342e" opacity=".9"/>${deco}`;

module.exports = {
  mars_seed: `
    <rect x="22" y="16" width="56" height="70" rx="5" fill="#c8a165" stroke="#6d4c41" stroke-width="2"/>
    <rect x="22" y="16" width="56" height="12" rx="4" fill="#8d6e63"/>
    ${leaf(50,66,0,'#43a047')}${leaf(50,66,-40,'#66bb6a')}${leaf(50,66,40,'#66bb6a')}
    <g fill="#5d4037"><ellipse cx="34" cy="78" rx="4" ry="2.6"/><ellipse cx="46" cy="80" rx="4" ry="2.6"/><ellipse cx="62" cy="78" rx="4" ry="2.6"/></g>`,
  mars_weed_seed: null,
  mars_weed_wet: `${bud('#2e7d32','#43a047',50,55,1.25)}<g fill="#81d4fa" opacity=".8"><path d="M30 30 q3 5 0 7 q-3 -2 0 -7z"/><path d="M72 40 q3 5 0 7 q-3 -2 0 -7z"/></g>`,
  mars_weed_dry: bud('#827717','#9e9d24',50,55,1.25),
  mars_weed_bag: bag('', bud('#558b2f','#7cb342',50,60,0.95)),
  mars_joint: `
    <g transform="rotate(-30 50 50)">
      <path d="M14 50 L78 44 L80 56 L14 54 Z" fill="#f5f5f5" stroke="#9e9e9e" stroke-width="1.5"/>
      <path d="M14 50 L24 49.2 L24 54.2 L14 54 Z" fill="#d7ccc8"/>
      <ellipse cx="79" cy="50" rx="3" ry="6.2" fill="#ff7043"/><ellipse cx="80" cy="50" rx="1.6" ry="3.5" fill="#ffeb3b"/>
      <path d="M84 46 q8 -6 4 -14 q-4 -8 4 -14" stroke="#b0bec5" stroke-width="2.5" fill="none" opacity=".8" stroke-linecap="round"/>
    </g>`,
  mars_shroom_fresh: `${shroom('#c62828',42,44,1.05)}${shroom('#d84315',66,60,0.75)}`,
  mars_shroom_dry: `${shroom('#8d6e63',42,46,0.95,true)}${shroom('#795548',64,62,0.7,true)}`,
  mars_shroom_bag: bag('', `${shroom('#8d6e63',44,56,0.62,true)}${shroom('#795548',58,68,0.5,true)}`),
  mars_coca_leaf: `${leaf(50,86,-25,'#2e7d32')}${leaf(50,86,0,'#388e3c')}${leaf(50,86,25,'#43a047')}${leaf(50,86,-55,'#4caf50')}${leaf(50,86,55,'#4caf50')}`,
  mars_cocaine_bag: bag('', `<path d="M28 84 C30 60 70 60 72 84 Z" fill="#fafafa" stroke="#e0e0e0" stroke-width="1.5"/><g fill="#eceff1"><circle cx="44" cy="70" r="3"/><circle cx="58" cy="74" r="2.5"/></g>`),
  mars_chemicals: `
    <path d="M40 14 L60 14 L60 34 L80 78 C84 86 78 90 72 90 L28 90 C22 90 16 86 20 78 L40 34 Z" fill="#e3f2fd" stroke="#455a64" stroke-width="2.2"/>
    <path d="M27 66 L73 66 L78 78 C80 84 76 86 72 86 L28 86 C24 86 20 84 22 78 Z" fill="#76ff03" opacity=".85"/>
    <rect x="37" y="10" width="26" height="6" rx="2" fill="#455a64"/>
    <g transform="translate(50 50)"><path d="M0 -10 L10 7 L-10 7 Z" fill="#ffd600" stroke="#212121" stroke-width="1.5"/><rect x="-1" y="-4" width="2" height="6" fill="#212121"/><circle cx="0" cy="4.5" r="1.1" fill="#212121"/></g>
    <g fill="#fff" opacity=".8"><circle cx="40" cy="76" r="2"/><circle cx="56" cy="72" r="1.6"/><circle cx="62" cy="80" r="2.2"/></g>`,
  mars_pot_plastic: pot('#424242', '#616161'),
  mars_pot_fabric: pot('#6d6a5c', '#7d7a6a', `<g stroke="#4e4b40" stroke-width="1.2" stroke-dasharray="3 3" fill="none"><path d="M30 46 L70 46"/><path d="M32 66 L68 66"/></g><rect x="44" y="50" width="12" height="8" rx="1.5" fill="#a1887f"/>`),
  mars_pot_smart: pot('#1565c0', '#1e88e5', `<rect x="40" y="52" width="20" height="13" rx="2" fill="#0d1b2a" stroke="#90caf9" stroke-width="1.2"/><path d="M44 61 l4 -5 l3 3 l5 -6" stroke="#00e676" stroke-width="1.6" fill="none"/><circle cx="62" cy="47" r="2.2" fill="#00e676"/>`),
  mars_grow_lamp: `
    <defs><radialGradient id="glow"><stop offset="0" stop-color="#fff59d" stop-opacity=".95"/><stop offset="1" stop-color="#fff59d" stop-opacity="0"/></radialGradient></defs>
    <circle cx="50" cy="40" r="34" fill="url(#glow)"/>
    <path d="M50 46 L50 84" stroke="#455a64" stroke-width="4"/><path d="M34 90 L66 90 L60 84 L40 84 Z" fill="#37474f"/>
    <path d="M26 22 L74 22 L66 44 L34 44 Z" fill="#263238" stroke="#111" stroke-width="2"/>
    <rect x="34" y="40" width="32" height="5" rx="2" fill="#ffee58"/>
    <g stroke="#ffee58" stroke-width="2" opacity=".85" stroke-linecap="round"><path d="M40 50 l-6 10"/><path d="M50 50 l0 12"/><path d="M60 50 l6 10"/></g>`,
  // pawn shop goods (only used if the server has no image with this name)
  laptop: `<rect x="20" y="22" width="60" height="40" rx="3" fill="#263238" stroke="#90a4ae" stroke-width="2"/><rect x="25" y="27" width="50" height="30" fill="#42a5f5"/><path d="M12 66 L88 66 L82 76 L18 76 Z" fill="#b0bec5" stroke="#78909c" stroke-width="2"/><rect x="42" y="68" width="16" height="3" rx="1" fill="#78909c"/>`,
  tablet: `<rect x="24" y="14" width="52" height="72" rx="6" fill="#212121" stroke="#9e9e9e" stroke-width="2"/><rect x="29" y="20" width="42" height="58" rx="2" fill="#7e57c2"/><circle cx="50" cy="82" r="2" fill="#9e9e9e"/>`,
  iphone: `<rect x="32" y="12" width="36" height="76" rx="8" fill="#eceff1" stroke="#90a4ae" stroke-width="2"/><rect x="36" y="18" width="28" height="62" rx="4" fill="#111"/><rect x="44" y="20" width="12" height="3" rx="1.5" fill="#333"/><g fill="#29b6f6"><rect x="39" y="30" width="7" height="7" rx="2"/><rect x="49" y="30" width="7" height="7" rx="2" fill="#66bb6a"/><rect x="39" y="40" width="7" height="7" rx="2" fill="#ffa726"/><rect x="49" y="40" width="7" height="7" rx="2" fill="#ef5350"/></g>`,
  samsungphone: `<rect x="32" y="12" width="36" height="76" rx="6" fill="#1a237e" stroke="#5c6bc0" stroke-width="2"/><rect x="35" y="16" width="30" height="68" rx="3" fill="#0d47a1"/><circle cx="50" cy="19" r="1.5" fill="#111"/><path d="M38 60 q12 -18 24 0" stroke="#90caf9" stroke-width="2" fill="none"/>`,
  microwave: `<rect x="12" y="24" width="76" height="52" rx="5" fill="#cfd8dc" stroke="#607d8b" stroke-width="2"/><rect x="18" y="30" width="48" height="40" rx="3" fill="#37474f"/><rect x="22" y="34" width="40" height="32" rx="2" fill="#546e7a" opacity=".7"/><rect x="70" y="32" width="12" height="8" rx="1" fill="#00e676"/><g fill="#607d8b"><circle cx="76" cy="50" r="3"/><circle cx="76" cy="60" r="3"/></g>`,
  painting: `<rect x="14" y="18" width="72" height="62" rx="2" fill="#8d6e63" stroke="#4e342e" stroke-width="3"/><rect x="21" y="25" width="58" height="48" fill="#ffe0b2"/><circle cx="64" cy="38" r="7" fill="#ffb300"/><path d="M21 73 L40 48 L52 62 L60 54 L79 73 Z" fill="#43a047"/><path d="M21 73 L32 60 L44 73 Z" fill="#2e7d32"/>`,
};
