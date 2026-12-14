// TourData types (mirror of HomeScanCore TourData / shared/tour-data.schema.json) and loading.
export type V2 = [number, number]; // world [x, z]
export type V3 = [number, number, number];
export type Lang = 'pt' | 'en';
export type OpeningKind = 'door' | 'window' | 'opening';

export interface Wall { id: string; start: V2; end: V2; baseY: number; height: number; thickness: number }
export interface Opening { id: string; wallId: string; kind: OpeningKind; offset: number; width: number; sill: number; height: number }
export interface RoomObject { category: string; center: V3; size: V3; yaw: number }
export interface Room {
  id: string; name: string; kind: string; floorIndex: number; material: string; area: number; exterior: boolean;
  floorY: number; floor: V2[]; label: V2; walls: Wall[]; openings: Opening[]; objects: RoomObject[];
}
export interface SpotRef { id: string; roomId: string; position: V3; pano: string; coverage: [number, number] }
export interface Contact { name: string; agency?: string; phone?: string; whatsapp?: string; logo?: string }
export interface TourData {
  schemaVersion: 1;
  generator: string;
  lang: Lang;
  showAddress: boolean;
  project: {
    title: string; reference?: string; address?: string; tipologia: string;
    areaInterior: number; areaExterior: number; roomCount: number; spotCount: number; floorCount: number;
  };
  contact?: Contact;
  floors: { index: number; elevation: number; area: number }[];
  rooms: Room[];
  spots: SpotRef[];
  bounds: { min: V3; max: V3 };
}

// The marker is matched by pattern so the bundle never contains it literally (exports replace the one in index.html).
const MARKER_RE = /^__HOMESCAN_[A-Z]+_[A-Z]+__$/;

export class TourDataError extends Error {}

const isNum = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);
const isVec = (v: unknown, n: number) => Array.isArray(v) && v.length === n && v.every(isNum);

/** Validates the shape we rely on; throws a readable error instead of failing deep inside three.js. */
export function parseTourData(json: unknown): TourData {
  const d = json as Partial<TourData> | null;
  if (!d || typeof d !== 'object') throw new TourDataError('Tour data is not an object');
  if (d.schemaVersion !== 1) throw new TourDataError(`Unsupported schemaVersion ${String(d.schemaVersion)}`);
  for (const k of ['generator', 'lang', 'showAddress', 'project', 'floors', 'rooms', 'spots', 'bounds'] as const) {
    if (!(k in d)) throw new TourDataError(`Missing "${k}"`);
  }
  if (d.lang !== 'pt' && d.lang !== 'en') throw new TourDataError(`Bad lang ${String(d.lang)}`);
  if (!Array.isArray(d.rooms) || !Array.isArray(d.spots)) throw new TourDataError('rooms/spots must be arrays');
  d.rooms.forEach((r, i) => {
    if (typeof r.id !== 'string' || typeof r.name !== 'string') throw new TourDataError(`rooms[${i}] needs id and name`);
    if (!Array.isArray(r.floor) || !r.floor.every((p) => isVec(p, 2))) throw new TourDataError(`rooms[${i}].floor must be [x, z] pairs`);
    if (!isVec(r.label, 2)) throw new TourDataError(`rooms[${i}].label must be [x, z]`);
    r.walls.forEach((w, j) => {
      if (!isVec(w.start, 2) || !isVec(w.end, 2) || ![w.baseY, w.height, w.thickness].every(isNum)) throw new TourDataError(`rooms[${i}].walls[${j}] invalid`);
    });
  });
  d.spots.forEach((s, i) => {
    if (!isVec(s.position, 3) || typeof s.pano !== 'string') throw new TourDataError(`spots[${i}] invalid`);
    if (!d.rooms!.some((r) => r.id === s.roomId)) throw new TourDataError(`spots[${i}].roomId ${s.roomId} not found`);
  });
  if (!isVec(d.bounds?.min, 3) || !isVec(d.bounds?.max, 3)) throw new TourDataError('bounds invalid');
  return d as TourData;
}

/** Reads the embedded JSON; in dev (marker not replaced) fetches the demo fixture. */
export async function loadTourData(doc: Document = document): Promise<{ data: TourData; base: string }> {
  const el = doc.getElementById('tour-data');
  const text = el?.textContent?.trim() ?? '';
  if (text && !MARKER_RE.test(text)) return { data: parseTourData(JSON.parse(text)), base: '' };
  const res = await fetch('fixture/tour-data.json');
  if (!res.ok) throw new TourDataError('No tour data embedded and no dev fixture available');
  return { data: parseTourData(await res.json()), base: 'fixture/' };
}

/** Resolves a spot's pano to a loadable URL (data URLs pass through). */
export function panoURL(spot: SpotRef, base: string): string {
  return /^(data:|blob:|https?:|file:)/.test(spot.pano) ? spot.pano : base + spot.pano;
}

/** Same escaping Core applies: safe inside <script type="application/json">. */
export function escapeForScript(json: string): string {
  return json.replace(/<\//g, '<\\/').replace(/<!--/g, '<\\u0021--').replace(/\u2028/g, '\\u2028').replace(/\u2029/g, '\\u2029');
}

export function floorsOf(d: TourData): number[] {
  return [...new Set(d.rooms.map((r) => r.floorIndex))].sort((a, b) => a - b);
}
