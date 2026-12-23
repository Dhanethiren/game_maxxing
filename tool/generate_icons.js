#!/usr/bin/env node
/*
 * Writes the app icon and the store graphics in every size.
 *
 *   node tool/generate_icons.js      (needs Playwright with Chromium)
 *
 * The blocks and the banner's land (tool/icon/) and the logo (assets/art/) are
 * rendered by tool/art/make.py. Output: the Android launcher icons (legacy,
 * adaptive background, foreground and monochrome), all iOS sizes, the web
 * icons, store/icon-512.png and store/feature-graphic.png.
 */
'use strict';
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const RES = path.join(root, 'android/app/src/main/res');
const IOS = path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset');
const picture = (file) => 'data:image/webp;base64,' + fs.readFileSync(path.join(root, file)).toString('base64');

// Icon art lives on a 512 x 512 canvas.
const sky = `<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8c77f2"/><stop offset="1" stop-color="#5443cd"/></linearGradient>
  <radialGradient id="halo" cx=".5" cy=".46" r=".6"><stop offset="0" stop-color="#c3b5ff" stop-opacity=".85"/><stop offset="1" stop-color="#c3b5ff" stop-opacity="0"/></radialGradient></defs>
  <rect width="512" height="512" fill="url(#sky)"/><rect width="512" height="512" fill="url(#halo)"/>`;
// The blocks in a square of [size] around [cx], [cy]; light glows out of the
// gap they are about to close.
const blocks = (size, cx = 256, cy = 256) => {
  const x = cx - size / 2, y = cy - size / 2, k = size / 512;
  return `<defs><filter id="drop" x="-.2" y="-.2" width="1.4" height="1.4"><feDropShadow dx="0" dy="${15 * k}" stdDeviation="${10 * k}" flood-color="#2a1a86" flood-opacity=".5"/></filter>
  <radialGradient id="gap"><stop offset="0" stop-color="#fff4cc" stop-opacity=".95"/><stop offset=".35" stop-color="#ffeeb0" stop-opacity=".45"/><stop offset="1" stop-color="#ffe9a0" stop-opacity="0"/></radialGradient></defs>
  <image href="${picture('tool/icon/blocks.webp')}" x="${x + 3 * k}" y="${y - 6 * k}" width="${size}" height="${size}" filter="url(#drop)"/>
  <circle cx="${x + 262 * k}" cy="${y + 326 * k}" r="${84 * k}" fill="url(#gap)"/>`;
};
const icon = sky + blocks(512);
const maskable = sky + blocks(412);
// Adaptive layers: launchers show the middle 72 of 108 units and may cut that
// to a circle.
const layerFront = blocks(282, 257, 253);
// One colour for themed icons: the same three pieces, flat.
const layerMono = (() => {
  const c = 62, x0 = 256 - c * 1.5, y0 = 256 - c * 1.5 + 9;
  const cell = (x, y, up) => `<rect x="${x0 + x * c + 1.5}" y="${y0 + y * c + 1.5 - up}" width="${c - 3}" height="${c - 3}" rx="13"/>`;
  const piece = (cells, up, alpha) => `<g fill="#fff" opacity="${alpha}">${cells.map(([x, y]) => cell(x, y, up)).join('')}</g>`;
  return piece([[0, 0], [1, 0], [2, 0], [1, 1]], 24, 1) + piece([[0, 1], [0, 2], [1, 2]], 0, 0.72) + piece([[2, 1], [2, 2]], 0, 0.72);
})();

const logo = (x, y, w) => ['tray', 'letters'].map((part) =>
  `<image href="${picture(`assets/art/logo_${part}.webp`)}" x="${x}" y="${y}" width="${w}" height="${w * 0.438}"/>`).join('');
const feature = `<image href="${picture('tool/icon/banner.webp')}" width="1024" height="500" preserveAspectRatio="xMidYMid slice"/>
  ${blocks(392, 822, 246)}${logo(40, 104, 610)}`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  async function draw(file, art, w, { h = w, vw = 512, vh = 512, round = 0, clear = false } = {}) {
    await page.setViewportSize({ width: w, height: h });
    await page.setContent(`<body style="margin:0;background:${clear ? 'transparent' : '#6b5bde'}"><svg style="display:block;border-radius:${round * 100}%" width="${w}" height="${h}" viewBox="0 0 ${vw} ${vh}">${art}</svg></body>`);
    await page.evaluate(() => Promise.all([...document.querySelectorAll('image')].map((i) => i.decode ? i.decode() : 0)));
    await page.screenshot({ path: file, omitBackground: clear });
  }
  for (const [name, k] of Object.entries({ mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 })) {
    const dir = path.join(RES, `mipmap-${name}`);
    await draw(`${dir}/ic_launcher.png`, icon, 48 * k, { round: 0.22, clear: true });
    await draw(`${dir}/ic_launcher_background.png`, sky, 108 * k);
    await draw(`${dir}/ic_launcher_foreground.png`, layerFront, 108 * k, { clear: true });
    await draw(`${dir}/ic_launcher_monochrome.png`, layerMono, 108 * k, { clear: true });
  }
  // Apple wants opaque icons.
  for (const i of JSON.parse(fs.readFileSync(`${IOS}/Contents.json`)).images) {
    if (i.filename) await draw(`${IOS}/${i.filename}`, icon, Math.round(parseFloat(i.size) * parseInt(i.scale)));
  }
  for (const px of [192, 512]) {
    await draw(path.join(root, `web/icons/Icon-${px}.png`), icon, px, { round: 0.22, clear: true });
    await draw(path.join(root, `web/icons/Icon-maskable-${px}.png`), maskable, px);
  }
  await draw(path.join(root, 'web/favicon.png'), icon, 32, { round: 0.22, clear: true });
  await draw(path.join(root, 'store/icon-512.png'), icon, 512);
  await draw(path.join(root, 'store/feature-graphic.png'), feature, 1024, { h: 500, vw: 1024, vh: 500 });
  await browser.close();
  console.log('Icons and store graphics written.');
})();
