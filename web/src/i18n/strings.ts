// Viewer copy, EN + pt-PT (informal "tu", sentence case, no exclamation marks).
// tests/unit/i18n.test.ts checks both tables have the same keys and no Brazilian forms.
import type { Lang } from '../data';

export const STRINGS = {
  pt: {
    modeDollhouse: 'Maquete',
    modePlan: 'Planta',
    modePano: '360°',
    modesLabel: 'Modo de visualização',
    rooms: 'Divisões',
    openRooms: 'Ver divisões',
    closeRooms: 'Fechar divisões',
    contact: 'Contacto',
    openContact: 'Ver contacto',
    close: 'Fechar',
    call: 'Ligar',
    whatsapp: 'WhatsApp',
    whatsappMessage: 'Olá! Vi o tour 3D do imóvel {title}. Gostava de saber mais.',
    fullscreen: 'Ecrã inteiro',
    exitFullscreen: 'Sair do ecrã inteiro',
    language: 'Idioma',
    madeWith: 'Feito com Home Scan',
    disclaimer: 'Áreas aproximadas. Não é uma medição oficial.',
    interiorArea: 'Área útil',
    exteriorArea: 'Exterior',
    floor: 'Piso',
    floorGround: 'Rés-do-chão',
    total: 'Total',
    useMotion: 'Usar movimento',
    motionOn: 'Movimento ativo',
    motionDenied: 'Sem acesso ao movimento. Arrasta para olhar à volta.',
    dragHint: 'Arrasta para olhar à volta',
    backToModel: 'Voltar à maquete',
    goTo: 'Ir para {room}',
    spotIn: 'Foto 360° · {room}',
    noSpots: 'Este imóvel não tem fotos 360°.',
    noSpotsHint: 'Explora a maquete ou a planta.',
    loading: 'A preparar o tour',
    loadError: 'Não foi possível abrir este tour.',
    loadErrorHint: 'Pede ao agente que volte a exportar o ficheiro.',
    noWebGL: 'Este navegador não mostra 3D.',
    noWebGLHint: 'Abre a planta ou experimenta outro navegador.',
    announceMode: 'Modo {mode}',
    announceRoom: '{room}, {area}',
    announceSpot: 'Foto 360° em {room}',
    roomsCount: '{n} divisões',
    roomsCountOne: '1 divisão',
    zoomIn: 'Aproximar',
    zoomOut: 'Afastar',
    resetView: 'Repor vista',
    minimap: 'Mapa',
    reference: 'Ref.',
    keyboardHelp: 'Setas para rodar, + e − para aproximar, 1 2 3 para mudar de modo.',
  },
  en: {
    modeDollhouse: 'Dollhouse',
    modePlan: 'Floor plan',
    modePano: '360°',
    modesLabel: 'View mode',
    rooms: 'Rooms',
    openRooms: 'Show rooms',
    closeRooms: 'Close rooms',
    contact: 'Contact',
    openContact: 'Show contact',
    close: 'Close',
    call: 'Call',
    whatsapp: 'WhatsApp',
    whatsappMessage: 'Hi, I saw the 3D tour of {title}. I would like to know more.',
    fullscreen: 'Full screen',
    exitFullscreen: 'Exit full screen',
    language: 'Language',
    madeWith: 'Made with Home Scan',
    disclaimer: 'Approximate areas. Not an official measurement.',
    interiorArea: 'Interior area',
    exteriorArea: 'Exterior',
    floor: 'Floor',
    floorGround: 'Ground floor',
    total: 'Total',
    useMotion: 'Use motion',
    motionOn: 'Motion on',
    motionDenied: 'No access to motion. Drag to look around.',
    dragHint: 'Drag to look around',
    backToModel: 'Back to dollhouse',
    goTo: 'Go to {room}',
    spotIn: '360° photo · {room}',
    noSpots: 'This home has no 360° photos.',
    noSpotsHint: 'Explore the dollhouse or the floor plan.',
    loading: 'Preparing the tour',
    loadError: 'This tour could not be opened.',
    loadErrorHint: 'Ask the agent to export the file again.',
    noWebGL: 'This browser cannot show 3D.',
    noWebGLHint: 'Open the floor plan or try another browser.',
    announceMode: '{mode} mode',
    announceRoom: '{room}, {area}',
    announceSpot: '360° photo in {room}',
    roomsCount: '{n} rooms',
    roomsCountOne: '1 room',
    zoomIn: 'Zoom in',
    zoomOut: 'Zoom out',
    resetView: 'Reset view',
    minimap: 'Map',
    reference: 'Ref.',
    keyboardHelp: 'Arrow keys to rotate, + and − to zoom, 1 2 3 to switch mode.',
  },
} as const;

export type StringKey = keyof (typeof STRINGS)['pt'];

export function t(lang: Lang, key: StringKey, vars: Record<string, string | number> = {}): string {
  return STRINGS[lang][key].replace(/\{(\w+)\}/g, (_, k: string) => String(vars[k] ?? `{${k}}`));
}

const locale = (lang: Lang) => (lang === 'pt' ? 'pt-PT' : 'en-GB');

/** "21,9 m²" / "21.9 m²" — same rules as Core's CoreStrings.area (1 decimal, no grouping). */
export function formatArea(value: number, lang: Lang, approximate = false): string {
  const n = new Intl.NumberFormat(locale(lang), { minimumFractionDigits: 1, maximumFractionDigits: 1, useGrouping: false }).format(value);
  return (approximate ? '≈ ' : '') + n + '\u00a0m²';
}
export function formatNumber(value: number, lang: Lang, digits = 1): string {
  return new Intl.NumberFormat(locale(lang), { minimumFractionDigits: digits, maximumFractionDigits: digits, useGrouping: false }).format(value);
}

// Room names: Core stores names in the export language. These maps let the PT/EN toggle translate them;
// mirror RoomNaming.displayName in HomeScanCore.
const PT_TO_EN: Record<string, string> = {
  Sala: 'Living room', 'Sala de jantar': 'Dining room', Cozinha: 'Kitchen', Quarto: 'Bedroom', Suite: 'Suite', 'Suíte': 'Suite',
  'Casa de banho': 'Bathroom', Hall: 'Hall', Entrada: 'Entrance', Corredor: 'Corridor', Varanda: 'Balcony', 'Terraço': 'Terrace',
  Arrumos: 'Storage', Despensa: 'Pantry', 'Escritório': 'Office', Lavandaria: 'Laundry', 'Divisão': 'Room',
};
const EN_TO_PT: Record<string, string> = Object.fromEntries(
  Object.entries(PT_TO_EN).filter(([pt]) => !['Suíte', 'Entrada', 'Despensa'].includes(pt)).map(([pt, en]) => [en, pt]),
);

/** Translates "Quarto 2" ↔ "Bedroom 2"; unknown names (custom labels) are left as typed. */
export function roomName(name: string, from: Lang, to: Lang): string {
  if (from === to) return name;
  const map = from === 'pt' ? PT_TO_EN : EN_TO_PT;
  const exact = map[name];
  if (exact) return exact;
  const m = /^(.*?)\s+(\d+)$/.exec(name);
  if (m && map[m[1]!]) return `${map[m[1]!]} ${m[2]}`;
  return name;
}

const MATERIALS: Record<Lang, Record<string, string>> = {
  pt: { wood: 'Madeira', laminate: 'Flutuante', tile: 'Mosaico', microcement: 'Microcimento', carpet: 'Alcatifa', other: 'Outro' },
  en: { wood: 'Wood', laminate: 'Laminate', tile: 'Tile', microcement: 'Microcement', carpet: 'Carpet', other: 'Other' },
};
export const materialName = (m: string, lang: Lang) => MATERIALS[lang][m] ?? MATERIALS[lang]['other']!;

export function floorName(index: number, lang: Lang): string {
  if (index === 0) return t(lang, 'floorGround');
  if (lang === 'pt') return index > 0 ? `${index}.º andar` : `Cave ${-index}`;
  return index > 0 ? `Floor ${index}` : `Basement ${-index}`;
}

export function roomsCount(n: number, lang: Lang) {
  return n === 1 ? t(lang, 'roomsCountOne') : t(lang, 'roomsCount', { n });
}
