import './ui/fonts.css';
import './ui/tokens.css';
import './ui/styles.css';
import { loadTourData, type Lang, TourDataError } from './data';
import { Viewer, webglAvailable } from './viewer';
import { Chrome } from './ui/chrome';
import { installBridge, inApp, post } from './bridge';
import { t } from './i18n/strings';

declare global {
  interface Window {
    /** Test hooks (Playwright). Not part of the public API. */
    __hs?: { viewer: Viewer | null; chrome: Chrome; ready: boolean };
  }
}

async function boot() {
  const app = document.getElementById('app')!;
  const params = new URLSearchParams(location.search);
  const browserLang: Lang = (navigator.language || '').toLowerCase().startsWith('pt') ? 'pt' : 'en';
  app.innerHTML = `<div class="status"><span class="spinner" aria-hidden="true"></span><p>${t(browserLang, 'loading')}</p></div>`;
  let loaded;
  try {
    loaded = await loadTourData();
  } catch (e) {
    const L = browserLang;
    app.innerHTML = `<div class="status" role="alert"><h1>${t(L, 'loadError')}</h1><p>${t(L, 'loadErrorHint')}</p></div>`;
    app.removeAttribute('aria-busy');
    post({ type: 'error', message: e instanceof TourDataError ? e.message : String(e) });
    return;
  }
  const { data, base } = loaded;
  const lp = params.get('lang');
  const lang: Lang = lp === 'pt' || lp === 'en' ? lp : data.lang;
  document.documentElement.lang = lang === 'pt' ? 'pt-PT' : 'en-GB';
  document.title = data.project.title;
  app.innerHTML = '';
  const embedded = params.has('embed') || inApp();
  const hasGL = webglAvailable() && !params.has('nogl');
  const holder = document.createElement('div');
  let viewer: Viewer | null = null;
  if (hasGL) {
    try {
      holder.className = 'gl-holder';
      app.append(holder);
      viewer = new Viewer(holder, data, base);
    } catch { viewer = null; holder.remove(); }
  }
  const chrome = new Chrome(app, data, viewer, { lang, embedded });
  if (viewer) { chrome.stage.prepend(holder); }
  if (params.has('test')) { viewer?.pause(); document.body.classList.add('test'); }
  if (params.get('reduced') === '1' && viewer) viewer.reducedMotion = true;
  installBridge(viewer, chrome, data);
  window.__hs = { viewer, chrome, ready: true };
  if (!viewer) {
    const note = document.createElement('p');
    note.className = 'nogl-note glass';
    note.textContent = `${t(lang, 'noWebGL')} ${t(lang, 'noWebGLHint')}`;
    chrome.stage.append(note);
  }
}

void boot();
