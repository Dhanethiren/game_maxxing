'use strict';
// The game's living blocks as SVG, the same design as lib/ui/block_face.dart.
// block(x, y, size, colour, options) fills [size]; its base sits below that by
// a sixteenth.
const mix = (a, b, t) => {
  const p = (h) => [1, 3, 5].map((i) => parseInt(h.substr(i, 2), 16));
  const x = p(a), y = p(b);
  return '#' + x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('');
};
const INK = '#2b1533', MOUTH = '#7a1f3d', TONGUE = '#ff7d93';
let uid = 0;

function open(half, top, depth, id) {
  const d = `M${50 - half} ${top}Q50 ${top + 3} ${50 + half} ${top}Q${50 + half} ${top + depth} 50 ${top + depth}Q${50 - half} ${top + depth} ${50 - half} ${top}Z`;
  return `<clipPath id="${id}m"><path d="${d}"/></clipPath><path d="${d}" fill="${MOUTH}"/><ellipse cx="50" cy="${top + depth}" rx="${half * 0.72}" ry="${depth * 0.42}" fill="${TONGUE}" clip-path="url(#${id}m)"/>`;
}

// face: 'happy' (open mouth), 'smile', 'grin' (a tooth) or 'none'.
// gaze: where the eyes look, each -1..1.
function block(x, y, s, c, { face = 'happy', gaze = [0, 0], tilt = 0 } = {}) {
  const id = 'b' + uid++;
  const curve = (d, w) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w}" stroke-linecap="round"/>`;
  const tooth = '<rect x="51.8" y="69.5" width="6.4" height="6.2" rx="1.8" fill="#fff"/>';
  const mouth = { happy: open(13, 62, 19, id), smile: curve('M39 66Q50 76 61 66', 4), grin: curve('M37 65Q50 76 63 65', 4) + tooth, none: '' }[face];
  const eye = (ex) => {
    const rx = 14, ry = 15.6, r = 10.2;
    const cx = ex + (ex < 50 ? 1.2 : -1.2) + gaze[0] * (rx - r) * 1.15, cy = 44.5 + gaze[1] * (ry - r) * 0.95;
    return `<ellipse cx="${ex}" cy="45.4" rx="${rx + 1.6}" ry="${ry + 1.4}" fill="#320a32" opacity=".25"/><ellipse cx="${ex}" cy="43.8" rx="${rx}" ry="${ry}" fill="#fff"/>
    <circle cx="${cx}" cy="${cy}" r="${r}" fill="${INK}"/><circle cx="${cx + r * 0.34}" cy="${cy - r * 0.38}" r="${r * 0.36}" fill="#fff"/><circle cx="${cx - r * 0.36}" cy="${cy + r * 0.4}" r="${r * 0.17}" fill="#fff"/>`;
  };
  return `<g transform="translate(${x} ${y}) scale(${s / 100}) rotate(${tilt} 50 50)">
  <defs><linearGradient id="${id}b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${mix(c, '#ffffff', 0.4)}"/><stop offset=".5" stop-color="${mix(c, '#ffffff', 0.1)}"/><stop offset="1" stop-color="${c}"/></linearGradient>
  <linearGradient id="${id}h" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".6"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient></defs>
  <rect y="7" width="100" height="100" rx="27" fill="${mix(c, '#5a1040', 0.36)}"/>
  <rect width="100" height="97" rx="27" fill="url(#${id}b)"/>
  <rect x="9" y="6" width="82" height="26" rx="17" fill="url(#${id}h)"/>
  ${face === 'none' ? '' : `<ellipse cx="13.5" cy="63" rx="7.5" ry="5" fill="#ff5f86" opacity=".5"/><ellipse cx="86.5" cy="63" rx="7.5" ry="5" fill="#ff5f86" opacity=".5"/>${mouth}${eye(30)}${eye(70)}`}
  </g>`;
}

// One-colour version for Android's themed icons: the face is cut out.
function mono(x, y, s) {
  return `<g transform="translate(${x} ${y}) scale(${s / 100})"><mask id="m"><rect x="-20" y="-20" width="140" height="140" fill="#fff"/>
  <g fill="#000"><ellipse cx="30" cy="43" rx="11" ry="13"/><ellipse cx="70" cy="43" rx="11" ry="13"/><path d="M36 64Q50 67 64 64Q64 84 50 84Q36 84 36 64Z"/></g>
  <circle cx="34" cy="38" r="4" fill="#fff"/><circle cx="74" cy="38" r="4" fill="#fff"/></mask>
  <rect width="100" height="104" rx="27" fill="#fff" mask="url(#m)"/></g>`;
}
module.exports = { block, mix, mono };
