import { describe, expect, it } from 'vitest';
import { STRINGS, formatArea, roomName, materialName, floorName } from '../../src/i18n/strings';

const BRAZILIAN = /\b(você|voce|tela|celular|arquivo|baixar|aplicativo|cadastr\w*|banheiro|ônibus|equipe)\b/i;

describe('viewer copy', () => {
  it('has the same keys in pt and en', () => {
    expect(Object.keys(STRINGS.pt).sort()).toEqual(Object.keys(STRINGS.en).sort());
  });
  it('has no empty strings', () => {
    for (const lang of ['pt', 'en'] as const) for (const [k, v] of Object.entries(STRINGS[lang])) expect(v.trim(), `${lang}.${k}`).not.toBe('');
  });
  it('uses the same placeholders in both languages', () => {
    for (const k of Object.keys(STRINGS.pt) as (keyof typeof STRINGS.pt)[]) {
      const ph = (s: string) => (s.match(/\{\w+\}/g) ?? []).sort();
      expect(ph(STRINGS.en[k]), k).toEqual(ph(STRINGS.pt[k]));
    }
  });
  it('is pt-PT, never Brazilian', () => {
    for (const [k, v] of Object.entries(STRINGS.pt)) expect(BRAZILIAN.test(v), `pt.${k}: ${v}`).toBe(false);
  });
  it('has no exclamation marks or emoji in UI copy (the WhatsApp greeting is the agent\'s message, not UI)', () => {
    for (const lang of ['pt', 'en'] as const) for (const [k, v] of Object.entries(STRINGS[lang])) {
      if (k === 'whatsappMessage') continue;
      expect(v.includes('!'), `${lang}.${k}`).toBe(false);
      expect(/\p{Extended_Pictographic}/u.test(v), `${lang}.${k}`).toBe(false);
    }
  });
  it('keeps the WhatsApp greeting from the spec', () => {
    expect(STRINGS.pt.whatsappMessage).toBe('Olá! Vi o tour 3D do imóvel {title}. Gostava de saber mais.');
  });
});

describe('formatting', () => {
  it('formats areas like Core (1 decimal, locale separator, no grouping)', () => {
    expect(formatArea(21.94, 'pt')).toBe('21,9\u00a0m²');
    expect(formatArea(21.94, 'en')).toBe('21.9\u00a0m²');
    expect(formatArea(1234.5, 'pt', true)).toBe('≈ 1234,5\u00a0m²');
  });
  it('translates room names both ways and keeps numbers', () => {
    expect(roomName('Quarto 2', 'pt', 'en')).toBe('Bedroom 2');
    expect(roomName('Casa de banho', 'pt', 'en')).toBe('Bathroom');
    expect(roomName('Living room', 'en', 'pt')).toBe('Sala');
    expect(roomName('Sótão do avô', 'pt', 'en')).toBe('Sótão do avô');
    expect(roomName('Sala', 'pt', 'pt')).toBe('Sala');
  });
  it('names materials and floors', () => {
    expect(materialName('laminate', 'pt')).toBe('Flutuante');
    expect(materialName('unknown', 'en')).toBe('Other');
    expect(floorName(0, 'pt')).toBe('Rés-do-chão');
    expect(floorName(1, 'pt')).toBe('1.º andar');
    expect(floorName(-1, 'en')).toBe('Basement 1');
  });
});
