// In-app bridge (WKWebView): window.HomeScanViewer for Swift → JS, and
// window.webkit.messageHandlers.homescan for JS → Swift. Harmless in a normal browser.
import type { TourData } from './data';
import type { Mode, Viewer } from './viewer';
import type { Chrome } from './ui/chrome';

type Message =
  | { type: 'ready'; rooms: number; spots: number; webgl: boolean }
  | { type: 'modeChanged'; mode: Mode }
  | { type: 'spotTapped'; spotId: string }
  | { type: 'roomTapped'; roomId: string }
  | { type: 'error'; message: string };

interface WebKitWindow { webkit?: { messageHandlers?: { homescan?: { postMessage(m: unknown): void } } } }

export function post(m: Message) {
  try { (window as unknown as WebKitWindow).webkit?.messageHandlers?.homescan?.postMessage(m); } catch { /* not in the app */ }
  window.dispatchEvent(new CustomEvent('homescan', { detail: m }));
}

export const inApp = () => !!(window as unknown as WebKitWindow).webkit?.messageHandlers?.homescan;

export interface HomeScanViewerAPI {
  setMode(mode: Mode): void;
  focusRoom(roomId: string): void;
  diveTo(spotId: string): Promise<void>;
  singleRoom(roomId: string | null): void;
  pano(spotId: string): Promise<void>;
  captureCover(): Promise<string>;
  setLanguage(lang: 'pt' | 'en'): void;
}

declare global { interface Window { HomeScanViewer?: HomeScanViewerAPI } }

export function installBridge(viewer: Viewer | null, chrome: Chrome, data: TourData) {
  const api: HomeScanViewerAPI = {
    setMode: (m) => chrome.go(m),
    focusRoom: (id) => viewer?.focusRoom(id),
    diveTo: (id) => viewer?.diveTo(id) ?? Promise.resolve(),
    singleRoom: (id) => {
      viewer?.house.setSingleRoom(id);
      if (viewer && id) viewer.focusRoom(id); else viewer?.fit();
    },
    pano: (id) => viewer?.openPano(id) ?? Promise.resolve(),
    captureCover: () => viewer?.captureCover() ?? Promise.reject(new Error('WebGL unavailable')),
    setLanguage: (l) => chrome.setLang(l),
  };
  window.HomeScanViewer = api;
  viewer?.on({
    modeChanged: (mode) => post({ type: 'modeChanged', mode }),
    spotTapped: (spotId) => post({ type: 'spotTapped', spotId }),
    roomTapped: (roomId) => post({ type: 'roomTapped', roomId }),
  });
  post({ type: 'ready', rooms: data.rooms.length, spots: data.spots.length, webgl: !!viewer });
}
