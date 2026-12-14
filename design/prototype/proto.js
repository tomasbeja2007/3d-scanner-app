// Home Scan — iOS screen prototypes (visual spec for SwiftUI). index.html?screen=<id>&lang=<en|pt>
// Strings come from the app's own catalog (strings.js, generated from ios/Localization) so the
// prototypes show exactly the copy the app ships.
/* global PT */
const params = new URLSearchParams(location.search);
const lang = params.get('lang') === 'pt' ? 'pt' : 'en';
const screen = params.get('screen') ?? 'projects';

/** Localise like the app: key with %@/%lld placeholders, plurals for { one, other }. */
function t(key, ...args) {
  const entry = PT[key];
  let v = typeof entry === 'object' ? entry : lang === 'pt' ? (entry ?? key) : key;
  if (typeof v === 'object') {
    const forms = (lang === 'pt' ? v.pt : v.en) ?? { other: key };
    v = args[0] === 1 && forms.one ? forms.one : forms.other;
  }
  let i = 0;
  return v.replace(/%(\d+)\$(lld|@)|%(lld|@)/g, (_, pos) => String(args[pos ? Number(pos) - 1 : i++]));
}
const num = (n, d = 1) => n.toLocaleString(lang === 'pt' ? 'pt-PT' : 'en-GB', { minimumFractionDigits: d, maximumFractionDigits: d });
const area = (m2) => `${num(m2)} m²`;
const bytes = (b) => (b >= 1e6 ? `${num(b / 1e6, 1)} MB` : `${Math.round(b / 1e3)} KB`);
const roomName = (pt) => (lang === 'pt' ? pt : ({ Sala: 'Living room', Cozinha: 'Kitchen', Hall: 'Hall', Quarto: 'Bedroom', 'Quarto 2': 'Bedroom 2', 'Casa de banho': 'Bathroom', Varanda: 'Balcony', Corredor: 'Corridor', Arrumos: 'Storage', 'Escritório': 'Office', Lavandaria: 'Laundry' }[pt] ?? pt));
const material = (m) => ({ wood: ['Madeira', 'Wood'], laminate: ['Flutuante', 'Laminate'], tile: ['Mosaico', 'Tile'], microcement: ['Microcimento', 'Microcement'], carpet: ['Alcatifa', 'Carpet'], other: ['Outro', 'Other'] }[m][lang === 'pt' ? 0 : 1]);
const R = '../renders/';
const A = './assets/';

// SF Symbol stand-ins (1.8 px strokes).
const I = {
  gear: '<circle cx="12" cy="12" r="3.2"/><path d="M12 2.8v2.6M12 18.6v2.6M2.8 12h2.6M18.6 12h2.6M5.5 5.5l1.8 1.8M16.7 16.7l1.8 1.8M5.5 18.5l1.8-1.8M16.7 7.3l1.8-1.8"/><circle cx="12" cy="12" r="6.6"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  viewfinder: '<path d="M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16"/><circle cx="12" cy="12" r="3"/>',
  check: '<path d="M5 12.5l4.2 4.2L19 7"/>',
  xmark: '<path d="M6 6l12 12M18 6L6 18"/>',
  share: '<path d="M12 3v12M7.5 7.5L12 3l4.5 4.5M5 11v8.5A1.5 1.5 0 0 0 6.5 21h11a1.5 1.5 0 0 0 1.5-1.5V11"/>',
  folder: '<path d="M3 7.5A1.5 1.5 0 0 1 4.5 6H9l2 2h8.5A1.5 1.5 0 0 1 21 9.5v8a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 17.5z"/>',
  chevron: '<path d="M9 5l7 7-7 7"/>',
  back: '<path d="M15 5l-7 7 7 7"/>',
  pano: '<path d="M3 7c6 2 12 2 18 0v10c-6-2-12-2-18 0z"/>',
  arrow: '<path d="M5 12h14M13 6l6 6-6 6"/>',
  ellipsis: '<circle cx="6" cy="12" r="1.3" fill="currentColor"/><circle cx="12" cy="12" r="1.3" fill="currentColor"/><circle cx="18" cy="12" r="1.3" fill="currentColor"/>',
  eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
  walk: '<circle cx="13" cy="4.5" r="1.8"/><path d="M10 21l2.5-6 2.5 2.5V21M12.5 15l-1-5 3.5 2.5 3 .5M11.5 10L8 11.5 7 15"/>',
  cube: '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M4 7.5l8 4.5 8-4.5M12 12v9"/>',
  warn: '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17v.5"/>',
  doc: '<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M12 11v6M9 14l3 3 3-3"/>',
  turn: '<path d="M6 19v-6a4 4 0 0 1 4-4h8M14 5l4 4-4 4"/>',
  photo: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="10" r="1.6"/><path d="M21 16l-5-5-8 8"/>',
  disk: '<rect x="3" y="7" width="18" height="10" rx="2"/><circle cx="17" cy="12" r="1" fill="currentColor"/>',
  trash: '<path d="M4 7h16M9 7V4.5h6V7M6 7l1 13h10l1-13"/>',
  bulb: '<path d="M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 10.9V16h7v-2.1A6 6 0 0 0 12 3z"/>',
  house: '<path d="M4 11l8-7 8 7v9H4z"/><path d="M10 20v-6h4v6"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/>',
  lang: '<path d="M4 5h9v7H8l-4 3zM13 9h7v7h-2l-3 3v-3h-2"/>',
  pin: '<path d="M12 21s7-6.5 7-12a7 7 0 0 0-14 0c0 5.5 7 12 7 12z"/><circle cx="12" cy="9" r="2.5"/>',
  person: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="11" r="2"/><path d="M5.5 16.5c.8-2 2-3 3.5-3s2.7 1 3.5 3M14 10h4M14 13h4"/>',
  location: '<circle cx="12" cy="12" r="9"/><path d="M12 6l3 9-3-2-3 2z"/>',
  split: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M12 5v14"/>',
  dashed: '<rect x="3" y="3" width="12" height="12" rx="2" stroke-dasharray="2 2"/><rect x="9" y="9" width="12" height="12" rx="2"/>',
};
const icon = (name, cls = 'icon', style = '') => `<svg class="${cls}" style="${style}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${I[name]}</svg>`;

const statusBar = (light = true) => `<div class="status" style="color:${light ? 'var(--text-primary)' : '#000'}"><span>9:41</span>
  <span style="display:flex;gap:6px;align-items:center"><svg viewBox="0 0 18 12" fill="currentColor"><rect x="0" y="8" width="3" height="4" rx="1"/><rect x="5" y="5.5" width="3" height="6.5" rx="1"/><rect x="10" y="3" width="3" height="9" rx="1"/><rect x="15" y="0" width="3" height="12" rx="1"/></svg>
  <svg viewBox="0 0 26 12"><rect x="0.5" y="0.5" width="22" height="11" rx="3.5" fill="none" stroke="currentColor" opacity=".4"/><rect x="2" y="2" width="16" height="8" rx="2" fill="currentColor"/><rect x="24" y="4" width="1.5" height="4" rx=".7" fill="currentColor" opacity=".4"/></svg></span></div>`;
const home = '<div class="home-ind"></div>';
const btn = (label, kind = 'primary', ic = '', extra = '') => `<button class="btn ${kind}" ${extra}>${ic ? icon(ic) : ''}${label}</button>`;
const sectionH = (title, trailing = '') => `<div class="section-h"><span>${title}</span><span>${trailing}</span></div>`;
const ring = (p, size = 56, w = 3, label = '') => {
  const r = (size - w) / 2, c = 2 * Math.PI * r;
  return `<span class="ring" style="width:${size}px;height:${size}px"><svg width="${size}" height="${size}"><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="var(--line-hairline)" stroke-width="${w}"/><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="var(--accent)" stroke-width="${w}" stroke-linecap="round" stroke-dasharray="${c * p} ${c}"/></svg>${label ? `<span class="mono" style="font-size:${size < 64 ? 11 : 13}px">${label}</span>` : ''}</span>`;
};
const metric = (v, l) => `<div><div class="metric">${v}</div><div class="caption ter">${l}</div></div>`;

// The demo fixture (same numbers as the viewer renders and the app's demo home).
/* global DEMO_TOUR */
const DEMO = { title: DEMO_TOUR.project.title, address: DEMO_TOUR.project.address, ref: DEMO_TOUR.project.reference,
  rooms: DEMO_TOUR.rooms.filter((x) => !x.exterior).map((x) => [x.name, x.material, x.area, DEMO_TOUR.spots.includes(x.id)]),
  balcony: DEMO_TOUR.project.areaExterior };
const interior = DEMO_TOUR.project.areaInterior;
const roomArea = (id) => DEMO_TOUR.rooms.find((x) => x.id === id).area;
const approx = (v) => `<span class="approx">≈</span>${v}`;
const floorColor = (m) => `var(--floor-${m})`;

const screens = {
  welcome: () => `${statusBar()}
    <div style="position:absolute;inset:54px 0 0 0;display:flex;flex-direction:column">
      <img class="art" src="${R}welcome.png" style="height:220px;object-fit:contain;margin-top:16px">
      <div style="padding:24px 20px 0">
        <div class="display">${t('Scan a home in minutes')}</div>
        <div style="display:flex;flex-direction:column;gap:16px;margin-top:20px">
          ${[['cube', 'Walk each room with your iPhone. Walls, doors and windows appear as you go.'], ['pano', 'Add 360° photos from the spots buyers will see the home from.'], ['share', 'Share a floor plan with m², a 3D model and a tour that opens offline.']].map(([i, s]) =>
            `<div style="display:flex;gap:12px">${icon(i, 'icon', 'color:var(--text-secondary);width:24px;height:24px')}<div class="body sec">${t(s)}</div></div>`).join('')}
        </div>
        <div class="footnote ter" style="margin-top:20px">${t('Everything stays on this iPhone. No account needed.')}</div>
      </div>
      <div style="margin-top:auto;padding:0 20px 42px;display:flex;flex-direction:column;gap:8px">
        ${btn(t('Get started'), 'primary', 'arrow')}${btn(t('Explore the demo home'), 'ghost')}
      </div>
    </div>${home}`,

  projects: () => `${statusBar()}
    <div class="scroll">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-top:8px;margin-bottom:16px"><div class="title1">${t('Projects')}</div><span class="circle-btn sec">${icon('gear', 'icon', 'width:24px;height:24px')}</span></div>
      ${projectCard(DEMO.title, `≈ ${area(interior)} · ${t('%lld rooms', DEMO.rooms.length)}`, lang === 'pt' ? 'Há 2 horas' : '2 hours ago', `${A}hero-${lang}.png`, false)}
      <div style="height:16px"></div>
      ${projectCard('T3 Benfica', `≈ ${area(96.4)} · ${t('%lld rooms', 8)}`, lang === 'pt' ? 'Ontem' : 'Yesterday', `${A}hero2-${lang}.png`, false)}
    </div>
    <div class="bottom-bar fade-top">${btn(t('New scan'), 'primary', 'plus')}</div>${home}`,

  'projects-empty': () => `${statusBar()}
    <div class="scroll">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-top:8px"><div class="title1">${t('Projects')}</div><span class="circle-btn sec">${icon('gear', 'icon', 'width:24px;height:24px')}</span></div>
      <div style="display:flex;flex-direction:column;align-items:center;text-align:center;gap:16px;padding:64px 24px 24px">
        <img class="art" src="${R}empty-state.png" style="width:220px">
        <div class="title2">${t('No homes yet')}</div>
        <div class="subhead sec" style="max-width:300px">${t('Start a new scan, or open the demo home to see what you will get.')}</div>
      </div>
      ${btn(t('Open the demo home'), 'secondary')}
    </div>
    <div class="bottom-bar">${btn(t('New scan'), 'primary', 'plus')}</div>${home}`,

  'new-scan': () => `${statusBar()}<div style="position:absolute;inset:0;background:#000"></div>
    <div class="sheet" style="top:54px">
      <div class="sheet-bar"><span class="act">${t('Cancel')}</span><span class="title">${t('New scan')}</span><span class="act"></span></div>
      <div style="padding:8px 20px 0;display:flex;flex-direction:column;gap:20px">
        <div style="display:flex;flex-direction:column;gap:12px">
          ${sectionH(t('Home'))}
          <div><div class="field-l">${t('Name')}</div><div class="field focus">T2 Almada<span class="caret"></span></div></div>
          <div><div class="field-l">${t('Reference (optional)')}</div><div class="field"><span class="ph">${t('e.g. REF-0423')}</span></div></div>
          <div><div class="field-l">${t('Address (optional)')}</div><div class="field"><span class="ph">${t('e.g. Rua Capitão Leitão 12, Almada')}</span></div></div>
        </div>
        <div>
          ${sectionH(t('Floors'))}
          <div class="chips"><span class="chip sel">1</span><span class="chip">2</span><span class="chip">3</span><span class="chip">4</span></div>
          <div class="footnote ter" style="margin-top:12px">${t('Used to suggest the floor of each room. You can add floors later.')}</div>
        </div>
        <div>
          ${sectionH(t('Before you start'))}
          <div style="display:flex;gap:12px">
            ${[['tip-do', 'Lights on, doors open', true], ['tip-dont', "Don't rush or point at the floor", false]].map(([img, s, ok]) => `<div style="flex:1"><img class="art" src="${R}${img}.png" style="width:100%;height:96px;object-fit:cover;border-radius:12px"><div class="footnote" style="display:flex;gap:6px;margin-top:8px;color:${ok ? 'var(--text-primary)' : 'var(--text-secondary)'}">${icon(ok ? 'check' : 'xmark', 'icon', `width:16px;height:16px;color:${ok ? 'var(--accent)' : 'var(--danger)'}`)}${t(s)}</div></div>`).join('')}
          </div>
        </div>
      </div>
      <div class="bottom-bar" style="background:var(--bg-raised)">${btn(t('Start scanning'), 'primary', 'viewfinder')}</div>
    </div>${home}`,

  scanning: () => `<div class="camera" style="background-image:url(${A}cam-sala.jpg)"></div>
    <div style="position:absolute;left:0;right:0;bottom:0;height:220px;background:linear-gradient(transparent,rgba(0,0,0,.6))"></div>
    <svg style="position:absolute;inset:0" width="393" height="852" viewBox="0 0 393 852" fill="none" stroke="#fff" stroke-width="2.5" stroke-linejoin="round">
      <path d="M-10 610 L120 520 L310 540 L420 640" opacity=".95"/><path d="M120 520 L120 210 M310 540 L310 225" opacity=".95"/><path d="M120 210 L310 225" opacity=".6"/>
      <rect x="150" y="330" width="70" height="150" stroke="#fff" opacity=".9"/><path d="M235 300 h55 v80 h-55 z" opacity=".9"/>
      
    </svg>
    ${statusBar()}
    <div style="position:absolute;top:62px;left:16px;right:16px;display:flex;justify-content:space-between;align-items:center">
      <span class="circle-btn glass">${icon('xmark')}</span>
      <span class="glass hud"><span class="dot" style="width:8px;height:8px;background:var(--warn)"></span><span class="subhead semi">${t('Scanning room %lld', 1)}</span></span>
      <span style="width:44px"></span>
    </div>
    <div style="position:absolute;top:122px;left:0;right:0;display:flex;justify-content:center"><span class="glass hud">${icon('arrow', 'icon', 'color:var(--warn);transform:rotate(-45deg)')}<span class="subhead semi">${t('Move closer to the wall')}</span></span></div>
    <div style="position:absolute;bottom:112px;left:0;right:0;display:flex;justify-content:center">
      <span class="glass" style="display:flex;gap:16px;padding:10px 16px;border-radius:999px">${[[5, 'Walls'], [3, 'Openings'], [4, 'Objects']].map(([n, l]) => `<span style="min-width:64px;text-align:center"><div class="metric">${n}</div><div class="caption sec" style="font-size:11px">${t(l)}</div></span>`).join('')}</span>
    </div>
    <div class="bottom-bar" style="padding-bottom:34px">${btn(t('Done with this room'), 'primary', 'check')}</div>${home}`,

  review: () => `${statusBar()}
    <div class="scroll" style="padding-top:20px">
      <div class="title1">${t('Room captured')}</div>
      <div style="display:flex;gap:8px;align-items:baseline;margin-top:4px"><span class="metric">${approx(area(roomArea('sala')))}</span><span class="subhead sec">${t('%lld walls · %lld openings', 6, 4)}</span></div>
      <div class="card" style="padding:0;height:260px;margin-top:24px;overflow:hidden;background:url(${A}room-${lang}.png) center/cover"></div>
      <div style="margin-top:24px">${sectionH(t('Name'))}
        <div class="chips">${['Sala', 'Cozinha', 'Quarto', 'Casa de banho', 'Hall', 'Corredor', 'Varanda', 'Arrumos', 'Escritório', 'Lavandaria'].map((n) => `<span class="chip ${n === 'Sala' ? 'sel' : ''}">${roomName(n)}</span>`).join('')}<span class="chip">${t('Other')}</span></div>
        <div class="footnote ter" style="margin-top:12px">${t('Saved as %@', roomName('Sala'))}</div></div>
      <div style="margin-top:24px">${sectionH(t('Floor'))}
        <div class="chips">${['wood', 'laminate', 'tile', 'microcement', 'carpet', 'other'].map((m) => `<span class="chip ${m === 'wood' ? 'sel' : ''}" style="padding-left:9px"><span class="swatch" style="background:${floorColor(m)}"></span>${material(m)}</span>`).join('')}</div></div>
    </div>
    <div class="bottom-bar" style="background:var(--bg-raised);display:flex;gap:12px">${btn(t('Scan again'), 'secondary fit')}${btn(t('Keep room'), 'primary')}</div>${home}`,

  between: () => `<div class="camera" style="background-image:url(${A}cam-hall.jpg)"></div><div style="position:absolute;inset:0;background:rgba(0,0,0,.35)"></div>${statusBar()}
    <div style="position:absolute;left:8px;right:8px;bottom:8px;background:var(--bg-raised);border-radius:28px;padding:20px;display:flex;flex-direction:column;gap:16px">
      <div style="display:flex;justify-content:space-between;align-items:flex-start"><div><div class="title2">${t('Room saved')}</div><div class="subhead sec">${t('%lld rooms · ≈ %@', 2, area(roomArea('sala') + roomArea('cozinha')))}</div></div>
        <span style="display:flex;gap:6px;align-items:center">${ring(0.3, 16, 2)}<span class="caption ter">${t('Joining rooms')}</span></span></div>
      <div class="row" style="background:var(--bg-elevated);border-radius:16px;padding:12px;min-height:0"><span style="width:32px;height:32px;border-radius:50%;background:var(--floor-tile)"></span><div style="flex:1"><div class="headline">${roomName('Cozinha')}</div><div class="subhead sec">≈ ${area(roomArea('cozinha'))}</div></div></div>
      <div class="footnote ter">${t('Walk to the next room with the iPhone pointing ahead so it keeps track of where you are.')}</div>
      <div style="display:flex;flex-direction:column;gap:8px">${btn(t('Scan the next room'), 'primary', 'viewfinder')}${btn(t('Add a 360° photo here'), 'secondary', 'pano')}${btn(t('Finish for now'), 'ghost')}</div>
      <div style="height:18px"></div>
    </div>${home}`,

  spot: () => `<div class="camera" style="background-image:url(${A}cam-sala.jpg);background-position:30% center"></div>
    <div style="position:absolute;left:0;right:0;top:0;height:140px;background:linear-gradient(rgba(0,0,0,.5),transparent)"></div>
    <div style="position:absolute;left:0;right:0;bottom:0;height:200px;background:linear-gradient(transparent,rgba(0,0,0,.6))"></div>${statusBar()}
    ${[[196, 426, 'captured'], [80, 430, 'captured'], [312, 424, 'aligned'], [420, 428, 'pending'], [196, 226, 'pending'], [60, 236, 'captured'], [330, 232, 'pending'], [196, 640, 'pending']].map(([x, y, s]) => `<span class="target ${s}" style="left:${x}px;top:${y}px">${s === 'captured' ? icon('check', 'icon', 'color:var(--onAccent);width:16px;height:16px') : ''}</span>`).join('')}
    <span style="position:absolute;left:196px;top:426px;width:46px;height:46px;border-radius:50%;transform:translate(-50%,-50%);box-shadow:inset 0 0 0 2px rgba(255,255,255,.8)"></span>
    <div style="position:absolute;top:62px;left:16px;right:16px;display:flex;justify-content:space-between;align-items:center">
      <span class="circle-btn glass">${icon('xmark')}</span>
      <span class="glass" style="border-radius:50%;padding:0;display:flex">${ring(11 / 29, 60, 3, '11/29')}</span>
    </div>
    <div style="position:absolute;top:126px;left:0;right:0;display:flex;justify-content:center"><span class="glass hud">${icon('turn', 'icon', 'color:var(--warn)')}<span class="subhead semi">${t('Turn slowly to the next dot')}</span></span></div>
    <div class="footnote sec" style="position:absolute;bottom:104px;left:24px;right:24px;text-align:center;color:#fff;text-shadow:0 1px 3px rgba(0,0,0,.6)">${t('Keep the iPhone in one spot and turn slowly. Exposure is locked so the photo stays even.')}</div>
    <div class="bottom-bar" style="display:flex;justify-content:center"><span class="glass hud headline" style="padding:14px 24px">${t('Finish now')}</span></div>${home}`,

  'spot-review': () => `${statusBar()}
    <div class="scroll" style="padding-top:32px;display:flex;flex-direction:column;gap:16px">
      <div><div class="title1">${t('Check the 360° photo')}</div><div class="subhead sec">${roomName('Sala')}</div></div>
      <img src="${A}pano-sala.jpg" style="width:100%;height:240px;object-fit:cover;object-position:30% 50%;border-radius:12px">
      <div class="footnote sec" style="display:flex;gap:6px;align-items:center">${icon('person', 'icon', 'width:16px;height:16px')}${t('%lld faces blurred', 1)}</div>
      <div class="subhead sec">${t('Look for doubled edges or missing patches. If you see them, take it again and turn more slowly.')}</div>
    </div>
    <div class="bottom-bar" style="display:flex;gap:12px">${btn(t('Take again'), 'secondary fit')}${btn(t('Keep 360°'), 'primary', 'check')}</div>${home}`,

  relocalisation: () => `<div class="camera" style="background-image:url(${A}cam-hall.jpg)"></div>${statusBar()}
    <div style="position:absolute;top:62px;left:16px"><span class="circle-btn glass">${icon('xmark')}</span></div>
    <div class="card" style="position:absolute;left:20px;right:20px;bottom:42px;padding:20px;display:flex;flex-direction:column;gap:12px">
      <div style="display:flex;gap:12px;align-items:center">${ring(0.25, 28, 3)}<div class="headline">${t('Finding where you left off')}</div></div>
      <div class="subhead sec">${t('Stand in a room you already scanned and slowly point the iPhone at its walls and furniture.')}</div>
    </div>${home}`,

  'relocalisation-late': () => `<div class="camera" style="background-image:url(${A}cam-hall.jpg)"></div>${statusBar()}
    <div style="position:absolute;top:62px;left:16px"><span class="circle-btn glass">${icon('xmark')}</span></div>
    <div class="card" style="position:absolute;left:20px;right:20px;bottom:42px;padding:20px;display:flex;flex-direction:column;gap:12px">
      <div style="display:flex;gap:12px;align-items:center">${icon('warn', 'icon', 'color:var(--warn);width:28px;height:28px')}<div class="headline">${t('Still looking')}</div></div>
      <div class="subhead sec">${t('Stand in a room you already scanned and slowly point the iPhone at its walls and furniture.')}</div>
      <div class="divider"></div>
      <div class="footnote sec">${t('Still not found. You can scan the next rooms as a separate part of the home. Its plan is placed next to the others.')}</div>
      ${btn(t('Continue as a separate part'), 'secondary')}
    </div>${home}`,

  project: () => `${statusBar()}
    <div style="position:absolute;top:54px;left:0;right:0" class="navbar"><span style="display:flex;align-items:center;color:var(--text-primary)">${icon('back', 'icon', 'width:24px;height:24px')}</span><span class="title" style="max-width:250px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${DEMO.title}</span><span class="circle-btn">${icon('ellipsis')}</span></div>
    <div style="position:absolute;top:98px;left:0;right:0;height:420px;background:var(--bg-raised) url(${A}hero-tall-${lang}.png) center/cover">
      <div style="position:absolute;bottom:16px;left:50%;transform:translateX(-50%);display:flex;gap:4px;padding:4px" class="glass">
        ${[['3D', true], ['Plan', false], ['360°', false]].map(([l, on]) => `<span style="height:36px;padding:0 16px;border-radius:999px;display:flex;align-items:center;font:600 15px Inter;${on ? 'background:var(--bg-elevated);color:var(--text-primary)' : 'color:var(--text-secondary)'}">${t(l)}</span>`).join('')}
      </div>
    </div>
    <div style="position:absolute;top:542px;left:20px;right:20px;display:flex;flex-direction:column;gap:24px">
      <div class="card"><div style="display:grid;grid-template-columns:1fr 1fr;gap:16px">${metric('T2', t('Type'))}${metric(approx(area(interior)), t('Usable area'))}${metric(String(DEMO.rooms.length), t('Rooms'))}${metric(String(DEMO_TOUR.spots.length), t('360° photos'))}${metric(approx(area(DEMO.balcony)), t('Outdoor area'))}</div>
        <div class="divider" style="margin:12px 0"></div><div class="subhead sec">${DEMO.address}</div><div class="footnote mono ter">${DEMO.ref}</div></div>
    </div>
    <div class="bottom-bar fade-top" style="display:flex;gap:12px">${btn(t('Continue scanning'), 'secondary fit')}${btn(t('Export'), 'primary')}</div>${home}`,

  'project-rooms': () => `${statusBar()}
    <div style="position:absolute;top:54px;left:0;right:0" class="navbar"><span style="display:flex;align-items:center">${icon('back', 'icon', 'width:24px;height:24px')}</span><span class="title" style="max-width:250px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${DEMO.title}</span><span class="circle-btn">${icon('ellipsis')}</span></div>
    <div style="position:absolute;top:110px;left:20px;right:20px;display:flex;flex-direction:column;gap:24px">
      <div>${sectionH(t('To check'))}
        <div style="display:flex;gap:12px;padding:12px;background:var(--bg-card);border-radius:16px">${icon('dashed', 'icon', 'color:var(--warn);width:24px')}<div><div class="subhead semi">${t('Rooms placed side by side')}</div><div class="footnote sec">${t('Rooms could not be joined into one model. Plans and tours still work; the USDZ uses our own model.')}</div></div></div></div>
      <div>${sectionH(t('Rooms'), `≈ ${area(interior)}`)}
        <div class="card" style="padding:0">${DEMO.rooms.map(([n, m, a, pano], i) => `${i ? '<div class="divider" style="margin-left:56px"></div>' : ''}<div class="row" style="padding:0 16px"><span class="swatch" style="width:28px;height:28px;border-radius:6px;background:${floorColor(m)}"></span><div style="flex:1"><div class="body">${roomName(n)}</div><div class="footnote ter">${material(m)}</div></div>${pano ? icon('pano', 'icon', 'color:var(--text-tertiary);width:16px') : ''}<span class="subhead sec" style="font-variant-numeric:tabular-nums">≈ ${area(a)}</span></div>`).join('')}</div></div>
    </div>
    <div class="bottom-bar fade-top" style="display:flex;gap:12px">${btn(t('Export'), 'secondary fit')}${btn(t('Continue scanning'), 'primary')}</div>${home}`,

  export: () => exportSheet(false),
  'export-done': () => exportSheet(true),

  settings: () => `${statusBar()}
    <div class="scroll">
      <div class="navbar" style="padding-left:0">${icon('back', 'icon', 'width:24px;height:24px')}<span></span><span></span></div>
      <div class="title1" style="margin:4px 0 20px">${t('Settings')}</div>
      ${settingsGroup(t('Your contact card'), [
        ['person', t('Name'), '<span class="sec">Ana Ribeiro</span>'],
        ['house', t('Agency'), '<span class="sec">Imobiliária Exemplo</span>'],
        ['info', t('Phone'), '<span class="sec">+351 912 345 678</span>'],
        ['photo', t('Logo'), `<span class="ter">${t('Add')}</span>`],
      ], t('Shown in the tours you share, with buttons to call or message you on WhatsApp.'))}
      <div style="height:24px"></div>
      ${settingsGroup(t('Export defaults'), [
        ['lang', t('Language of the files'), `<span class="sec">${lang === 'pt' ? 'Português' : 'English'} ⌄</span>`],
        ['pin', t('Show the address'), '<span class="toggle on"></span>'],
        ['person', t('Contact card in the tour'), '<span class="toggle on"></span>'],
      ])}
      <div style="height:24px"></div>
      ${settingsGroup(t('Storage'), [
        ['disk', `${t('Used by Home Scan')}<div class="footnote ter">${t('%@ free on this iPhone', lang === 'pt' ? '41,2 GB' : '41.2 GB')}</div>`, `<span class="subhead sec mono">${lang === 'pt' ? '286,4 MB' : '286.4 MB'}</span>`],
        ['trash', `<span class="dng">${t('Remove old exports')}</span>`, ''],
      ])}
    </div>${home}`,
};

function projectCard(title, meta, when, img, demo) {
  return `<div class="card" style="padding:0;overflow:hidden"><div style="height:168px;background:var(--bg-elevated) url(${img}) center/cover"></div>
    <div style="padding:16px;display:flex;flex-direction:column;gap:4px"><div style="display:flex;justify-content:space-between"><span class="headline">${title}</span>${demo ? `<span class="status-chip"><span class="dot" style="background:var(--text-tertiary)"></span>${t('Demo')}</span>` : ''}</div>
    <div class="subhead sec">${meta}</div><div class="footnote ter">${when}</div></div></div>`;
}

function settingsGroup(title, rows, footer = '') {
  return `${sectionH(title)}<div class="card" style="padding:0 16px">${rows.map(([ic, label, trailing], i) => `${i ? '<div class="divider"></div>' : ''}<div class="row" style="min-height:52px">${ic ? `<span style="width:28px;height:28px;border-radius:8px;background:var(--bg-elevated);display:flex;align-items:center;justify-content:center;color:var(--text-secondary)">${icon(ic, 'icon', 'width:16px;height:16px')}</span>` : ''}<div class="body" style="flex:1">${label}</div>${trailing}</div>`).join('')}</div>${footer ? `<div class="footnote ter" style="margin-top:8px;padding:0 4px">${footer}</div>` : ''}`;
}

function exportSheet(done) {
  const rows = [
    ['tour', 'Offline tour', 'Opens offline in any browser', 9.4e6, true],
    ['plan', 'Floor plan (PDF)', 'A4 at 1:100 with m², one page per floor', 6e4, true],
    ['plan', 'Floor plan (image)', 'For WhatsApp and listing sites', 4.2e5, true],
    ['cube', '3D model (USDZ)', 'Opens on iPhone, iPad and Mac', 1.6e6, true],
    ['pano', '360° photos', 'JPEG with 360° metadata, for listing sites', 7.4e6, true],
  ];
  const total = rows.reduce((a, r) => a + r[3], 0);
  const states = ['done', 'done', 'done', 'done', 'done'];
  return `${statusBar()}<div style="position:absolute;inset:0;background:#000"></div>
  <div class="sheet" style="top:54px">
    <div class="sheet-bar"><span class="act">${t('Close')}</span><span class="title">${t('Export')}</span><span class="act"></span></div>
    <div style="padding:8px 20px 0;display:flex;flex-direction:column;gap:24px">
      ${done ? `<div style="display:flex;gap:16px;align-items:center">${icon('check', 'icon', 'color:var(--onAccent);background:var(--accent);border-radius:50%;padding:9px;width:44px;height:44px')}<div><div class="title2">${t('Exported. %lld files ready to share.', 5)}</div><div class="footnote sec">${t('Shared as one zip')}</div></div></div>` : ''}
      <div>${sectionH(t('Language of the files'))}
        <div class="chips"><span class="chip ${lang === 'pt' ? 'sel' : ''}">Português</span><span class="chip ${lang === 'en' ? 'sel' : ''}">English</span></div>
        <div class="card" style="padding:0 16px;margin-top:12px;box-shadow:none">
          <div class="row"><div style="flex:1"><div class="body">${t('Contact card in the tour')}</div><div class="footnote ter">Ana Ribeiro</div></div><span class="toggle on"></span></div>
          <div class="divider"></div>
          <div class="row"><div style="flex:1"><div class="body">${t('Show the address')}</div><div class="footnote ter">${t('Turn off for listings that hide it')}</div></div><span class="toggle on"></span></div>
        </div></div>
      <div>${sectionH(t('Most used'))}
        <div style="border-radius:20px;overflow:hidden">${rows.map(([art, title, sub, size], i) => `${i ? '<div class="divider" style="margin-left:68px"></div>' : ''}<div class="row" style="background:var(--bg-card);padding:0 16px;min-height:68px">
          <img src="${R}format-${art}.png" style="width:44px;height:44px;border-radius:10px">
          <div style="flex:1;min-width:0"><div class="body">${t(title)}</div><div class="footnote ter">${t(sub)}</div></div>
          ${done ? `<span class="caption ter mono">${bytes(size * 0.93)}</span>${icon('check', 'icon', 'color:var(--bg-base);background:var(--text-secondary);border-radius:50%;padding:3px;width:22px;height:22px')}` : `<span class="caption ter mono">≈ ${bytes(size)}</span><span class="check on">${icon('check', 'icon', 'color:var(--bg-base);width:16px;height:16px')}</span>`}
        </div>`).join('')}</div></div>
      <div class="section-h" style="margin:0"><span>${t('More formats')}</span><span>${icon('chevron', 'icon', 'width:14px;height:14px;transform:rotate(90deg)')}</span></div>
    </div>
    <div class="bottom-bar" style="background:var(--bg-raised);display:flex;flex-direction:column;gap:8px;align-items:center">
      ${done ? `${btn(t('Share'), 'primary', 'share')}${btn(t('Save to Files'), 'ghost')}`
        : `<div class="footnote sec">${t('%lld files · about %@%@', 5, bytes(total), t(' · shared as one zip'))}</div>${btn(t('Export'), 'primary', 'doc')}`}
    </div>
  </div>${home}`;
}

document.documentElement.lang = lang === 'pt' ? 'pt-PT' : 'en';
document.getElementById('phone').innerHTML = (screens[screen] ?? screens.projects)();
document.fonts.ready.then(() => Promise.all([...document.images].map((i) => (i.complete ? 0 : new Promise((r) => { i.onload = i.onerror = r; }))))).then(() => { document.body.dataset.ready = '1'; });
window.SCREENS = Object.keys(screens);
