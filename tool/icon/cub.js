'use strict';
// The Block Cubs mascot as SVG, the same design as lib/ui/cub_art.dart.
// cub(x, y, size, colour): the body cube fills [size]; the ears stick out
// above it by about a tenth, the base below by a sixteenth.
const mix=(a,b,t)=>{const p=h=>[1,3,5].map(i=>parseInt(h.substr(i,2),16));const x=p(a),y=p(b);return '#'+x.map((v,i)=>Math.round(v+(y[i]-v)*t).toString(16).padStart(2,'0')).join('')};
let uid=0;
function cub(x,y,s,c,{face='happy',ears=true,line=null,outline=2.6}={}){
  const id='g'+(uid++), dark=mix(c,'#3a1030',.38), side=mix(c,'#5a1040',.26), hi=mix(c,'#ffffff',.42), lite=mix(c,'#ffffff',.16), ol=line||mix(c,'#2a0a2e',.66);
  const ear=(ex)=>`<g><circle cx="${ex}" cy="7" r="16.5" fill="${side}" stroke="${ol}" stroke-width="${outline}"/><circle cx="${ex}" cy="5.5" r="14.6" fill="url(#${id}b)"/><circle cx="${ex}" cy="8" r="8.2" fill="${mix('#ff9ec0',c,.25)}"/></g>`;
  const eyes={
   happy:`<g><ellipse cx="29" cy="46" rx="8.6" ry="10.4" fill="#2b1533"/><ellipse cx="71" cy="46" rx="8.6" ry="10.4" fill="#2b1533"/><circle cx="32" cy="41.5" r="3.6" fill="#fff"/><circle cx="74" cy="41.5" r="3.6" fill="#fff"/><circle cx="26.4" cy="50.5" r="1.9" fill="#fff" opacity=".85"/><circle cx="68.4" cy="50.5" r="1.9" fill="#fff" opacity=".85"/></g>`,
   sleep:`<g fill="none" stroke="#2b1533" stroke-width="4" stroke-linecap="round"><path d="M20 47q9 8 18 0"/><path d="M62 47q9 8 18 0"/></g>`,
   joy:`<g fill="none" stroke="#2b1533" stroke-width="4.6" stroke-linecap="round"><path d="M20 49q9 -11 18 0"/><path d="M62 49q9 -11 18 0"/></g>`}[face];
  const mouth={
   happy:`<path d="M41.5 64.5q8.5 3 17 0q-.6 13.5 -8.5 13.5t-8.5 -13.5z" fill="#7a1f3d"/><path d="M44.5 73.2q5.5 -4 11 0q-2 4.8 -5.5 4.8t-5.5 -4.8z" fill="#ff7d93"/>`,
   sleep:`<path d="M45 66q5 4 10 0" fill="none" stroke="#2b1533" stroke-width="2.8" stroke-linecap="round"/>`,
   joy:`<path d="M39.5 63.5q10.500 3 21 0q-.6 16 -10.500 16t-10.500 -16z" fill="#7a1f3d"/><path d="M43.500 74q6.500 -4.600 13 0q-2.500 5.500 -6.500 5.500t-6.500 -5.500z" fill="#ff7d93"/>`}[face];
  return `<g transform="translate(${x} ${y}) scale(${s/100})">
  <defs><linearGradient id="${id}b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${hi}"/><stop offset=".45" stop-color="${lite}"/><stop offset="1" stop-color="${c}"/></linearGradient>
  <linearGradient id="${id}h" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".75"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient></defs>
  ${ears?ear(17)+ear(83):''}
  <rect x="0" y="6" width="100" height="100" rx="25" fill="${dark}" stroke="${ol}" stroke-width="${outline*2}"/>
  <rect x="0" y="6" width="100" height="100" rx="25" fill="${side}"/>
  <rect x="0" y="0" width="100" height="95" rx="25" fill="url(#${id}b)"/>
  <path d="M10 30Q10 9 31 7H69Q90 9 90 30Q82 17 66 17H34Q18 17 10 30Z" fill="url(#${id}h)"/>
  ${face==='none'?'':`<ellipse cx="50" cy="64" rx="18.5" ry="15.5" fill="#fff3de"/>${mouth}
  <path d="M43.500 55.500q6.500 -4 13 0q.8 3.400 -6.500 7.500q-7.300 -4.100 -6.500 -7.500z" fill="#2b1533"/>
  ${eyes}<ellipse cx="17" cy="62" rx="7.500" ry="5" fill="#ff5f86" opacity=".5"/><ellipse cx="83" cy="62" rx="7.500" ry="5" fill="#ff5f86" opacity=".5"/>`}
  </g>`;
}
function rays(cx,cy,R,n,col,op){let d='';for(let i=0;i<n;i++){const a=i/n*2*Math.PI,b=(i+.5)/n*2*Math.PI;d+=`M${cx} ${cy}L${cx+R*Math.cos(a)} ${cy+R*Math.sin(a)}L${cx+R*Math.cos(b)} ${cy+R*Math.sin(b)}Z`}return `<path d="${d}" fill="${col}" opacity="${op}"/>`}
// One-colour version for Android's themed icons: a white cub with the face
// cut out.
function mono(x, y, s) {
  return `<g transform="translate(${x} ${y}) scale(${s / 100})"><mask id="m"><rect x="-20" y="-20" width="140" height="140" fill="#fff"/>
  <g fill="#000"><ellipse cx="29" cy="45" rx="9" ry="11"/><ellipse cx="71" cy="45" rx="9" ry="11"/>
  <path d="M42 57q8 -5 16 0q1 5 -8 10q-9 -5 -8 -10z"/><path d="M36 72q14 12 28 0" fill="none" stroke="#000" stroke-width="6" stroke-linecap="round"/></g></mask>
  <g fill="#fff" mask="url(#m)"><circle cx="17" cy="7" r="17"/><circle cx="83" cy="7" r="17"/><rect width="100" height="106" rx="26"/></g></g>`;
}
module.exports = { cub, rays, mix, mono };
