#!/usr/bin/env node
/*
 * Draws the app icon and store graphics from tool/icon/block.js.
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
const { block, mono } = require('./icon/block.js');

const root = path.join(__dirname, '..');
const RES = path.join(root, 'android/app/src/main/res');
const IOS = path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset');
const HERO = '#ffa51f', PINK = '#ff5f9e', TEAL = '#25c9b4';

// All icon art is drawn on a 512 x 512 canvas: the mascot, with two friends
// that look at it from behind.
const sky = `<defs><linearGradient id="sky" x1=".1" y1="0" x2=".9" y2="1"><stop offset="0" stop-color="#a672ff"/><stop offset=".55" stop-color="#7a3df0"/><stop offset="1" stop-color="#4b1fc4"/></linearGradient>
  <radialGradient id="glow" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#ffd9ff" stop-opacity=".6"/><stop offset="1" stop-color="#ffd9ff" stop-opacity="0"/></radialGradient></defs>
  <rect width="512" height="512" fill="url(#sky)"/><circle cx="256" cy="250" r="290" fill="url(#glow)"/>`;
const shadow = (x, y, w) => `<ellipse cx="${x}" cy="${y}" rx="${w}" ry="${w * 0.12}" fill="#2a0a80" opacity=".35"/>`;
const friends = (x, y, s) =>
  block(x, y, s, PINK, { face: 'smile', gaze: [1, 0.1], tilt: -10 }) + block(512 - x - s, y, s, TEAL, { face: 'grin', gaze: [-1, 0.1], tilt: 10 });
const icon = sky + friends(-46, 70, 206) + shadow(256, 456, 170) + block(98, 128, 316, HERO, { gaze: [0, -0.15] });
// Adaptive layers: launchers show the middle 72 of 108 units and may cut that
// to a circle, so the mascot fits the central 66.
const layerBack = sky + friends(70, 118, 138);
const layerFront = shadow(256, 374, 118) + block(147, 150, 218, HERO, { gaze: [0, -0.15] });
const layerMono = mono(148, 150, 216);

const font = fs.readFileSync(path.join(root, 'assets/fonts/Fredoka-Bold.ttf')).toString('base64');
const cloud = (x, y, s, o = 0.9) => `<g transform="translate(${x} ${y}) scale(${s})" fill="#fff" opacity="${o}"><path d="M-84 30a15 15 0 0 1 0 -30a24 24 0 0 1 28 -18a34 34 0 0 1 52 -10a40 40 0 0 1 60 14a27 27 0 0 1 28 14a15 15 0 0 1 0 30z"/></g>`;
const word = (extra = '') => {
  const line = (dx, y, size, text, fill) => `<text x="${dx}" y="${y}" font-size="${size}" ${extra || `fill="${fill}"`}>${text}</text>`;
  return line(0, 0, 150, 'Bl', '#fff') + line(265, 0, 150, 'ck', '#fff') + line(4, 142, 158, 'Royale', '#ffd23c');
};
const feature = `<defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8f63f0"/><stop offset=".62" stop-color="#c9a2ff"/><stop offset="1" stop-color="#ffd3ea"/></linearGradient></defs>
  <style>@font-face{font-family:F;src:url(data:font/ttf;base64,${font})}text{font-family:F;font-weight:700}</style>
  <rect width="1024" height="500" fill="url(#f)"/>
  ${cloud(120, 90, 1)}${cloud(915, 100, 0.9)}${cloud(470, 60, 0.6, 0.6)}
  ${[60, 210, 360, 520, 680, 830, 980].map((x, i) => cloud(x, 480 - (i % 2) * 10, 1.5)).join('')}
  ${block(574, 296, 140, TEAL, { face: 'grin', gaze: [1, -0.3], tilt: -6 })}${block(872, 296, 140, PINK, { face: 'smile', gaze: [-1, -0.3], tilt: 6 })}${block(676, 206, 218, HERO)}
  <g transform="translate(62 238)" stroke-linejoin="round"><g transform="translate(0 9)">${word('fill="#2b1a5c" stroke="#2b1a5c" stroke-width="20"')}</g>${word('fill="#2b1a5c" stroke="#2b1a5c" stroke-width="20"')}${word()}${block(152, -102, 104, PINK, { face: 'smile' })}</g>`;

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
