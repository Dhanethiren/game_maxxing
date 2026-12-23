#!/usr/bin/env node
/*
 * Draws the Block Cubs app icon and store graphics from tool/icon/cub.js.
 *
 *   node tool/generate_icons.js      (needs Playwright with Chromium)
 *
 * Writes the Android launcher icons (legacy, adaptive background, foreground
 * and monochrome), all iOS sizes, the web icons, store/icon-512.png and
 * store/feature-graphic.png.
 */
'use strict';
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { cub, rays, mono } = require('./icon/cub.js');

const root = path.join(__dirname, '..');
const RES = path.join(root, 'android/app/src/main/res');
const IOS = path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset');
const HERO = '#ffa51f', PINK = '#ff5f9e', TEAL = '#25c9b4';

// All icon art is drawn on a 512 x 512 canvas.
const sky = `<defs><radialGradient id="sky" cx=".5" cy=".42" r=".75"><stop offset="0" stop-color="#c39cff"/><stop offset=".6" stop-color="#7c46ea"/><stop offset="1" stop-color="#4a1fb0"/></radialGradient></defs>
  <rect width="512" height="512" fill="url(#sky)"/>${rays(256, 250, 440, 16, '#fff', 0.12)}`;
const side = (x, y, s) =>
  cub(x, y, s, PINK, { face: 'none', ears: false }) + cub(512 - x - s, y, s, TEAL, { face: 'none', ears: false });
const icon = sky + side(-92, 348, 220) + cub(84, 106, 344, HERO);
// Adaptive layers: launchers show the middle 72 of 108 units and may cut that
// to a circle, so the cub fits the central 66.
const layerBack = sky + side(14, 350, 150);
const layerFront = cub(136, 144, 240, HERO);
const layerMono = mono(146, 154, 220);

const font = fs.readFileSync(path.join(root, 'assets/fonts/Fredoka-Bold.ttf')).toString('base64');
const cloud = (x, y, s, o = 0.9) => `<g transform="translate(${x} ${y}) scale(${s})" fill="#fff" opacity="${o}"><path d="M-84 30a15 15 0 0 1 0 -30a24 24 0 0 1 28 -18a34 34 0 0 1 52 -10a40 40 0 0 1 60 14a27 27 0 0 1 28 14a15 15 0 0 1 0 30z"/></g>`;
const letters = [...'Block Cubs'].map((ch, i) => {
  const xs = [0, 66, 98, 163, 219, 283, 318, 393, 458, 524];
  const k = i - 4.5;
  const a = `transform="translate(${xs[i]} ${k * k * 1.4 - (i % 2 ? -3 : 3)}) rotate(${k * 1.4 + (i % 2 ? 1.6 : -1.6)})"`;
  return { ch, a, fill: i > 5 ? '#ffd23c' : '#fff' };
});
const word = (attrs) => letters.map(({ ch, a, fill }) => `<text ${a} ${attrs || `fill="${fill}"`}>${ch}</text>`).join('');
const feature = `<defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8f63f0"/><stop offset=".62" stop-color="#c9a2ff"/><stop offset="1" stop-color="#ffd3ea"/></linearGradient></defs>
  <style>@font-face{font-family:F;src:url(data:font/ttf;base64,${font})}text{font:700 118px F}</style>
  <rect width="1024" height="500" fill="url(#f)"/>${rays(512, 300, 800, 22, '#fff', 0.13)}
  ${cloud(120, 90, 1)}${cloud(915, 120, 0.9)}${cloud(40, 330, 0.8, 0.6)}${cloud(1000, 330, 0.8, 0.6)}
  ${[60, 210, 360, 520, 680, 830, 980].map((x, i) => cloud(x, 480 - (i % 2) * 10, 1.5)).join('')}
  ${cub(238, 290, 136, PINK)}${cub(652, 290, 136, TEAL, { face: 'sleep' })}${cub(402, 226, 220, HERO)}
  <g transform="translate(212 168)" stroke-linejoin="round">${`<g transform="translate(0 9)">${word('fill="#2b1a5c" stroke="#2b1a5c" stroke-width="20"')}</g>`}${word('fill="#2b1a5c" stroke="#2b1a5c" stroke-width="20"')}${word()}</g>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  async function draw(file, art, w, { h = w, vw = 512, vh = 512, round = 0, clear = false } = {}) {
    await page.setViewportSize({ width: w, height: h });
    await page.setContent(`<body style="margin:0;background:${clear ? 'transparent' : '#4a1fb0'}"><svg style="display:block;border-radius:${round * 100}%" width="${w}" height="${h}" viewBox="0 0 ${vw} ${vh}">${art}</svg></body>`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: file, omitBackground: clear });
  }
  for (const [name, k] of Object.entries({ mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 })) {
    const dir = path.join(RES, `mipmap-${name}`);
    await draw(`${dir}/ic_launcher.png`, icon, 48 * k, { round: 0.22, clear: true });
    await draw(`${dir}/ic_launcher_background.png`, layerBack, 108 * k);
    await draw(`${dir}/ic_launcher_foreground.png`, layerFront, 108 * k, { clear: true });
    await draw(`${dir}/ic_launcher_monochrome.png`, layerMono, 108 * k, { clear: true });
  }
  // Apple wants opaque icons.
  for (const i of JSON.parse(fs.readFileSync(`${IOS}/Contents.json`)).images) {
    if (i.filename) await draw(`${IOS}/${i.filename}`, icon, Math.round(parseFloat(i.size) * parseInt(i.scale)));
  }
  for (const px of [192, 512]) {
    await draw(path.join(root, `web/icons/Icon-${px}.png`), icon, px);
    await draw(path.join(root, `web/icons/Icon-maskable-${px}.png`), icon, px);
  }
  await draw(path.join(root, 'web/favicon.png'), icon, 32, { round: 0.22, clear: true });
  await draw(path.join(root, 'store/icon-512.png'), icon, 512);
  await draw(path.join(root, 'store/feature-graphic.png'), feature, 1024, { h: 500, vw: 1024, vh: 500 });
  await browser.close();
  console.log('Icons and store graphics written.');
})();
