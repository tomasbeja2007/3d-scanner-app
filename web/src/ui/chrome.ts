// Viewer chrome: header, mode switcher, rooms drawer, contact card, labels, language, fullscreen, a11y.
import * as THREE from 'three';
import type { Lang, Room, TourData } from '../data';
import { floorsOf } from '../data';
import type { Mode, Viewer } from '../viewer';
import { PlanView } from '../modes/planta';
import { PanoOverlay } from '../modes/pano360';
import { floorName, formatArea, materialName, roomName, roomsCount, t } from '../i18n/strings';
import { ICONS } from './icons';

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

export interface ChromeOptions { lang: Lang; embedded: boolean }

export class Chrome {
  lang: Lang;
  mode: Mode = 'dollhouse';
  readonly stage = document.createElement('div');
  readonly plan: PlanView;
  readonly overlay: PanoOverlay | null = null;
  private labels = document.createElement('div');
  private header = document.createElement('header');
  private bar = document.createElement('nav');
  private drawer = document.createElement('aside');
  private contactCard = document.createElement('div');
  private scrim = document.createElement('div');
  private live = document.createElement('div');
  private footer = document.createElement('footer');
  private labelEls = new Map<string, HTMLElement>();
  private lastFocus: HTMLElement | null = null;
  onLang?: (l: Lang) => void;

  constructor(private root: HTMLElement, private data: TourData, private viewer: Viewer | null, opts: ChromeOptions) {
    this.lang = opts.lang;
    document.body.classList.toggle('embedded', opts.embedded);
    this.stage.className = 'stage';
    this.labels.className = 'labels';
    this.labels.setAttribute('aria-hidden', 'true');
    this.live.className = 'sr-only';
    this.live.setAttribute('aria-live', 'polite');
    this.scrim.className = 'scrim';
    this.drawer.className = 'drawer glass';
    this.drawer.setAttribute('role', 'dialog');
    this.drawer.setAttribute('aria-modal', 'true');
    this.contactCard.className = 'contact-card glass';
    this.contactCard.setAttribute('role', 'dialog');
    this.contactCard.setAttribute('aria-modal', 'true');
    this.header.className = 'top';
    this.bar.className = 'bar';
    this.footer.className = 'foot';

    this.plan = new PlanView(data, this.lang, {
      onSpot: (id) => { if (this.viewer) void this.viewer.openPano(id); },
      onRoom: (id) => { this.plan.highlight(id); this.announceRoom(id); },
    });
    if (viewer) {
      this.overlay = new PanoOverlay(viewer, data, this.lang);
      this.stage.append(this.labels, this.overlay.el);
      for (const r of data.rooms) {
        const el = document.createElement('div');
        el.className = 'room-label';
        this.labels.append(el);
        this.labelEls.set(r.id, el);
      }
      viewer.on({
        modeChanged: (m) => this.onMode(m),
        frame: () => this.frame(),
        roomTapped: (id) => { viewer.focusRoom(id); this.announceRoom(id); },
        spotChanged: (s) => { if (s) this.say(t(this.lang, 'announceSpot', { room: this.roomLabel(s.roomId) })); },
      });
    }
    this.stage.append(this.plan.el);
    root.append(this.stage, this.header, this.bar, this.footer, this.scrim, this.drawer, this.contactCard, this.live);
    root.removeAttribute('aria-busy');
    this.render();
    this.bind();
    this.onMode(viewer ? 'dollhouse' : 'plan');
  }

  private roomLabel(id: string) {
    const r = this.data.rooms.find((x) => x.id === id);
    return r ? roomName(r.name, this.data.lang, this.lang) : '';
  }
  private say(s: string) { this.live.textContent = ''; requestAnimationFrame(() => { this.live.textContent = s; }); }
  private announceRoom(id: string) {
    const r = this.data.rooms.find((x) => x.id === id);
    if (r) this.say(t(this.lang, 'announceRoom', { room: this.roomLabel(id), area: formatArea(r.area, this.lang, true) }));
  }

  setLang(l: Lang) {
    this.lang = l;
    document.documentElement.lang = l === 'pt' ? 'pt-PT' : 'en-GB';
    this.plan.setLang(l);
    this.overlay?.setLang(l);
    this.render();
    this.onMode(this.mode, true);
    this.onLang?.(l);
  }

  // ---------------------------------------------------------------- markup
  private render() {
    const d = this.data, L = this.lang, p = d.project;
    const interior = p.areaInterior;
    const meta = [p.tipologia, formatArea(interior, L, true), roomsCount(p.roomCount, L), p.spotCount > 0 ? `${p.spotCount} × 360°` : ''].filter(Boolean).join(' · ');
    this.header.innerHTML = `
      <div class="title-block">
        <h1>${esc(p.title)}</h1>
        <p class="meta mono">${esc(meta)}</p>
        ${d.showAddress && p.address ? `<p class="addr">${esc(p.address)}</p>` : ''}
      </div>
      <div class="top-actions">
        <div class="seg small glass" role="group" aria-label="${esc(t(L, 'language'))}">
          <button type="button" data-lang="pt" aria-pressed="${L === 'pt'}" lang="pt-PT">PT</button>
          <button type="button" data-lang="en" aria-pressed="${L === 'en'}" lang="en-GB">EN</button>
        </div>
        <button type="button" class="icon-btn glass" data-act="fullscreen" aria-label="${esc(t(L, document.fullscreenElement ? 'exitFullscreen' : 'fullscreen'))}">${document.fullscreenElement ? ICONS.shrink : ICONS.expand}</button>
      </div>`;
    const hasSpots = d.spots.length > 0 && !!this.viewer;
    const modes: [Mode, string, string][] = [];
    if (this.viewer) modes.push(['dollhouse', t(L, 'modeDollhouse'), ICONS.cube]);
    modes.push(['plan', t(L, 'modePlan'), ICONS.plan]);
    if (hasSpots) modes.push(['pano', t(L, 'modePano'), ICONS.pano]);
    this.bar.setAttribute('aria-label', t(L, 'modesLabel'));
    this.bar.innerHTML = `
      <button type="button" class="pill glass" data-act="rooms" aria-haspopup="dialog" aria-label="${esc(t(L, 'openRooms'))}">${ICONS.rooms}<span class="lbl">${esc(t(L, 'rooms'))}</span></button>
      <div class="seg modes glass" role="tablist" aria-label="${esc(t(L, 'modesLabel'))}">
        ${modes.map(([m, label, icon]) => `<button type="button" role="tab" data-mode="${m}" aria-selected="${m === this.mode}">${icon}<span>${esc(label)}</span></button>`).join('')}
      </div>
      ${d.contact ? `<button type="button" class="pill glass" data-act="contact" aria-haspopup="dialog" aria-label="${esc(t(L, 'openContact'))}">${ICONS.person}<span class="lbl">${esc(t(L, 'contact'))}</span></button>` : '<span class="pill-spacer"></span>'}`;
    this.footer.innerHTML = `<span>${esc(t(L, 'disclaimer'))}</span><span class="dot">·</span><span>${esc(t(L, 'madeWith'))}</span>`;
    this.renderDrawer();
    this.renderContact();
  }

  private renderDrawer() {
    const d = this.data, L = this.lang;
    const floors = floorsOf(d);
    const spotRooms = new Set(d.spots.map((s) => s.roomId));
    const row = (r: Room) => `
      <li><button type="button" class="room-row" data-room="${esc(r.id)}">
        <span class="swatch" style="background: var(--floor-${esc(r.material)}, var(--floor-other))"></span>
        <span class="rname">${esc(roomName(r.name, d.lang, L))}<small>${esc(materialName(r.material, L))}${r.exterior ? ` · ${esc(t(L, 'exteriorArea').toLowerCase())}` : ''}</small></span>
        ${spotRooms.has(r.id) && this.viewer ? `<span class="badge mono">360°</span>` : ''}
        <span class="rarea mono">${esc(formatArea(r.area, L))}</span>
      </button></li>`;
    const p = d.project;
    this.drawer.setAttribute('aria-label', t(L, 'rooms'));
    this.drawer.innerHTML = `
      <div class="drawer-head">
        <h2>${esc(t(L, 'rooms'))}</h2>
        <button type="button" class="icon-btn" data-act="close" aria-label="${esc(t(L, 'closeRooms'))}">${ICONS.close}</button>
      </div>
      <div class="drawer-body">
        ${floors.map((f) => `${floors.length > 1 ? `<h3>${esc(floorName(f, L))}</h3>` : ''}<ul>${d.rooms.filter((r) => r.floorIndex === f).map(row).join('')}</ul>`).join('')}
      </div>
      <div class="drawer-foot">
        <div><span>${esc(t(L, 'interiorArea'))}</span><b class="mono">${esc(formatArea(p.areaInterior, L, true))}</b></div>
        ${p.areaExterior > 0.05 ? `<div><span>${esc(t(L, 'exteriorArea'))}</span><b class="mono">${esc(formatArea(p.areaExterior, L, true))}</b></div>` : ''}
      </div>`;
  }

  private renderContact() {
    const c = this.data.contact, L = this.lang;
    if (!c) { this.contactCard.innerHTML = ''; return; }
    const digits = (c.whatsapp ?? c.phone ?? '').replace(/[^\d]/g, '');
    const msg = t(L, 'whatsappMessage', { title: this.data.project.title });
    const initials = c.name.split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0]!.toUpperCase()).join('');
    const logo = c.logo && /^data:image\/(png|jpeg|svg\+xml);base64,/.test(c.logo) ? `<img class="logo" src="${esc(c.logo)}" alt="">` : `<span class="avatar" aria-hidden="true">${esc(initials)}</span>`;
    this.contactCard.setAttribute('aria-label', t(L, 'contact'));
    this.contactCard.innerHTML = `
      <button type="button" class="icon-btn close" data-act="close" aria-label="${esc(t(L, 'close'))}">${ICONS.close}</button>
      <div class="who">${logo}<div><h2>${esc(c.name)}</h2>${c.agency ? `<p>${esc(c.agency)}</p>` : ''}</div></div>
      ${c.phone ? `<p class="phone mono">${esc(c.phone)}</p>` : ''}
      <div class="actions">
        ${c.phone ? `<a class="btn secondary" href="tel:${esc(c.phone.replace(/[^\d+]/g, ''))}">${ICONS.phone}<span>${esc(t(L, 'call'))}</span></a>` : ''}
        ${digits ? `<a class="btn primary" target="_blank" rel="noopener" href="https://wa.me/${digits}?text=${encodeURIComponent(msg)}">${ICONS.chat}<span>${esc(t(L, 'whatsapp'))}</span></a>` : ''}
      </div>
      <p class="ref mono">${this.data.project.reference ? `${esc(t(L, 'reference'))} ${esc(this.data.project.reference)}` : ''}</p>`;
  }

  // ---------------------------------------------------------------- behaviour
  private bind() {
    this.root.addEventListener('click', (e) => {
      const el = (e.target as Element).closest<HTMLElement>('[data-act],[data-mode],[data-lang],[data-room]');
      if (!el) return;
      if (el.dataset.mode) this.go(el.dataset.mode as Mode);
      else if (el.dataset.lang) this.setLang(el.dataset.lang as Lang);
      else if (el.dataset.room && el.closest('.drawer')) this.pickRoom(el.dataset.room);
      else if (el.dataset.act === 'rooms') this.open(this.drawer, el);
      else if (el.dataset.act === 'contact') this.open(this.contactCard, el);
      else if (el.dataset.act === 'close') this.closeAll();
      else if (el.dataset.act === 'fullscreen') void this.toggleFullscreen();
    });
    this.scrim.addEventListener('click', () => this.closeAll());
    document.addEventListener('fullscreenchange', () => this.render());
    window.addEventListener('keydown', (e) => this.key(e));
    this.bar.addEventListener('keydown', (e) => {
      const tabs = [...this.bar.querySelectorAll<HTMLButtonElement>('[data-mode]')];
      const i = tabs.indexOf(document.activeElement as HTMLButtonElement);
      if (i < 0 || (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight')) return;
      e.preventDefault(); e.stopPropagation();
      const next = tabs[(i + (e.key === 'ArrowRight' ? 1 : tabs.length - 1)) % tabs.length]!;
      next.focus(); next.click();
    });
  }

  go(m: Mode) {
    if (!this.viewer) { this.onMode('plan'); return; }
    if (m === 'plan') { this.viewer.setMode('plan'); return; }
    this.viewer.setMode(m);
  }

  private pickRoom(id: string) {
    this.closeAll();
    const v = this.viewer;
    if (!v) { this.plan.highlight(id); this.announceRoom(id); return; }
    const spot = this.data.spots.find((s) => s.roomId === id);
    if (this.mode === 'pano' && spot) { void v.hopTo(spot.id); return; }
    if (this.mode === 'plan') { this.plan.highlight(id); this.announceRoom(id); return; }
    v.focusRoom(id);
    this.announceRoom(id);
  }

  private open(panel: HTMLElement, from: HTMLElement) {
    this.lastFocus = from;
    panel.classList.add('on');
    this.scrim.classList.add('on');
    panel.querySelector<HTMLElement>('button, a')?.focus();
  }
  closeAll() {
    const was = this.drawer.classList.contains('on') || this.contactCard.classList.contains('on');
    this.drawer.classList.remove('on');
    this.contactCard.classList.remove('on');
    this.scrim.classList.remove('on');
    if (was) this.lastFocus?.focus();
  }
  openRooms() { this.open(this.drawer, this.bar.querySelector('[data-act="rooms"]')!); }
  openContact() { const b = this.bar.querySelector<HTMLElement>('[data-act="contact"]'); if (b) this.open(this.contactCard, b); }

  private async toggleFullscreen() {
    try {
      if (document.fullscreenElement) await document.exitFullscreen();
      else await document.documentElement.requestFullscreen();
    } catch { /* not allowed here (iOS Safari): ignore */ }
  }

  private key(e: KeyboardEvent) {
    if (e.target instanceof HTMLInputElement) return;
    const v = this.viewer;
    if (e.key === 'Escape') {
      if (this.scrim.classList.contains('on')) { this.closeAll(); return; }
      if (this.mode === 'pano') this.go('dollhouse');
      return;
    }
    if (this.scrim.classList.contains('on')) {
      if (e.key === 'Tab') this.trapFocus(e);
      return;
    }
    const step = 8 * (Math.PI / 180);
    if (e.key === '1' && v) this.go('dollhouse');
    else if (e.key === '2') this.go('plan');
    else if (e.key === '3' && v && this.data.spots.length) this.go('pano');
    else if (!v || (document.activeElement && document.activeElement !== document.body && !(document.activeElement as HTMLElement).classList.contains('gl'))) return;
    else if (this.mode === 'pano') {
      if (e.key === 'ArrowLeft') v.look(-step, 0); else if (e.key === 'ArrowRight') v.look(step, 0);
      else if (e.key === 'ArrowUp') v.look(0, step); else if (e.key === 'ArrowDown') v.look(0, -step);
      else if (e.key === '+' || e.key === '=') v.zoom(0.9); else if (e.key === '-') v.zoom(1.1);
      else return;
      e.preventDefault();
    } else if (this.mode === 'dollhouse') {
      if (e.key === 'ArrowLeft') v.orbit(-step, 0); else if (e.key === 'ArrowRight') v.orbit(step, 0);
      else if (e.key === 'ArrowUp') v.orbit(0, -step); else if (e.key === 'ArrowDown') v.orbit(0, step);
      else if (e.key === '+' || e.key === '=') v.zoom(0.85); else if (e.key === '-') v.zoom(1.15);
      else return;
      e.preventDefault();
    } else if (this.mode === 'plan') {
      if (e.key === '+' || e.key === '=') this.plan.zoom(0.85); else if (e.key === '-') this.plan.zoom(1.15); else return;
      e.preventDefault();
    }
  }
  private trapFocus(e: KeyboardEvent) {
    const panel = this.drawer.classList.contains('on') ? this.drawer : this.contactCard;
    const f = [...panel.querySelectorAll<HTMLElement>('button, a[href]')];
    if (!f.length) return;
    const first = f[0]!, last = f[f.length - 1]!;
    if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
    else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
  }

  private onMode(m: Mode, silent = false) {
    const changed = m !== this.mode;
    this.mode = m;
    document.body.dataset.view = m;
    this.bar.querySelectorAll<HTMLElement>('[data-mode]').forEach((b) => b.setAttribute('aria-selected', String(b.dataset.mode === m)));
    this.plan.el.classList.toggle('on', m === 'plan');
    if (m !== 'dollhouse') this.labels.classList.remove('on');
    this.overlay?.show(m === 'pano');
    if (!silent && changed) {
      const name = m === 'dollhouse' ? t(this.lang, 'modeDollhouse') : m === 'plan' ? t(this.lang, 'modePlan') : t(this.lang, 'modePano');
      this.say(t(this.lang, 'announceMode', { mode: name }));
    }
  }

  // ---------------------------------------------------------------- per frame
  private frame() {
    const v = this.viewer!;
    document.body.classList.toggle('in-pano', v.pano.opacity > 0.5);
    this.overlay?.update();
    const showLabels = v.mode === 'dollhouse' && !v.animKind;
    this.labels.classList.toggle('on', showLabels || v.animKind === 'focus');
    if (!showLabels && v.animKind !== 'focus') return;
    const zoomed = v.distanceToTarget() < v.fitDist * 0.72;
    for (const r of this.data.rooms) {
      const el = this.labelEls.get(r.id)!;
      const visible = v.house.rooms.get(r.id)?.group.visible ?? false;
      const p = visible && (zoomed || v.focused === r.id) ? v.project(new THREE.Vector3(r.label[0], r.floorY + 0.05, r.label[1])) : null;
      if (!p) { el.classList.remove('on'); continue; }
      const text = `${roomName(r.name, this.data.lang, this.lang)}|${formatArea(r.area, this.lang)}`;
      if (el.dataset.text !== text) {
        el.dataset.text = text;
        const [n, a] = text.split('|');
        el.innerHTML = `<b>${esc(n!)}</b><span class="mono">${esc(a!)}</span>`;
      }
      el.classList.add('on');
      el.style.transform = `translate(${p.x.toFixed(1)}px, ${p.y.toFixed(1)}px) translate(-50%, -50%)`;
    }
  }
}
