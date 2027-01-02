// Hunters of the open sea, sculpted as height fields and lit like real bodies.
// Usage: node tools/open_sea_fish.mjs -> art/scene/open-sea-hunters.png
// Rows: barracuda, swordfish, tiger shark, hammerhead, viperfish. Columns of
// 96x48 texels at 4x: body, lower jaw, pectoral fin. Fish face right, spine at
// y=24. Hinge, eye, mouth and tail are repeated in scripts/line_hunter.gd.
import { writeFileSync } from 'fs';
import { deflateSync } from 'zlib';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';
const { sqrt, abs, min, max, sin, cos, hypot, exp, PI, atan2, floor, pow } = Math;
const W = 210, H = 142, S = 3, AA = 2;
const clamp = (x, a = 0, b = 1) => min(b, max(a, x)), mix = (a, b, t) => a + (b - a) * t;
const step = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const hash = (x, y) => { const s = sin(x * 127.1 + y * 311.7) * 43758.5453; return s - floor(s); };
const noise = (x, y) => { const i = floor(x), j = floor(y); let u = x - i, v = y - j; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); return mix(mix(hash(i, j), hash(i + 1, j), u), mix(hash(i, j + 1), hash(i + 1, j + 1), u), v); };
const fbm = (x, y) => noise(x, y) * .55 + noise(x * 2.1 + 7, y * 2.1) * .28 + noise(x * 4.3, y * 4.3 + 3) * .17;
const rgb = c => [0, 2, 4].map(i => pow(parseInt(c.slice(i, i + 2), 16) / 255, 2.2));
const blend = (a, b, t) => a.map((v, i) => mix(v, b[i], clamp(t)));
// Smooth curve through knots.
function curve(k, x) {
  const n = k.length; if (x <= k[0][0]) return k[0][1]; if (x >= k[n - 1][0]) return k[n - 1][1];
  let i = 0; while (k[i + 1][0] < x) i++;
  const s = j => { if (j === 0 || j === n - 1) return j ? (k[j][1] - k[j - 1][1]) / (k[j][0] - k[j - 1][0]) : (k[1][1] - k[0][1]) / (k[1][0] - k[0][0]); const a = (k[j][1] - k[j - 1][1]) / (k[j][0] - k[j - 1][0]), b = (k[j + 1][1] - k[j][1]) / (k[j + 1][0] - k[j][0]); return a * b <= 0 ? 0 : 2 * a * b / (a + b); };
  const h = k[i + 1][0] - k[i][0], t = (x - k[i][0]) / h, t2 = t * t, t3 = t2 * t;
  return (2 * t3 - 3 * t2 + 1) * k[i][1] + (t3 - 2 * t2 + t) * h * s(i) + (3 * t2 - 2 * t3) * k[i + 1][1] + (t3 - t2) * h * s(i + 1);
}
// Signed distance to a closed outline smoothed through its corners.
function rounded(poly) {
  const out = [], n = poly.length;
  for (let i = 0; i < n; i++) { const p = [poly[(i + n - 1) % n], poly[i], poly[(i + 1) % n], poly[(i + 2) % n]]; const sharp = poly[i][2], next = poly[(i + 1) % n][2];
    for (let j = 0; j < 8; j++) { const t = j / 8, a = sharp ? p[1] : p[0], d = next ? p[2] : p[3]; const f = q => .5 * (2 * p[1][q] + (p[2][q] - a[q]) * t + (2 * a[q] - 5 * p[1][q] + 4 * p[2][q] - d[q]) * t * t + (3 * p[1][q] - a[q] - 3 * p[2][q] + d[q]) * t * t * t); out.push([f(0), f(1)]); } }
  return out;
}
function outside(poly, x, y) {
  let d = 1e9, hit = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [ax, ay] = poly[j], [bx, by] = poly[i], ex = bx - ax, ey = by - ay, t = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey + 1e-9));
    d = min(d, hypot(x - ax - ex * t, y - ay - ey * t));
    if ((ay > y) !== (by > y) && x < ex * (y - ay) / (ey) + ax) hit = !hit;
  }
  return hit ? -d : d;
}
// --- Parts: height(x,y) -> z or null; ink(x,y,z) -> {c, gloss, glow} -----------
const trunk = s => ({
  z(x, y) { const a = curve(s.top, x), b = curve(s.bottom, x); if (x < s.top[0][0] || x > s.top.at(-1)[0] || y < a || y > b) return null; const v = (y - (a + b) / 2) / ((b - a) / 2 + 1e-6); return curve(s.thick, x) * pow(max(0, 1 - v * v), .55); },
  v(x, y) { const a = curve(s.top, x), b = curve(s.bottom, x); return (y - a) / max(.5, b - a); },
});
function fin(points, root, ink, o = {}) {
  const line = rounded(points), reach = o.reach || 20, lift = o.lift || 0;
  const bx = [min(...line.map(p => p[0])), max(...line.map(p => p[0])), min(...line.map(p => p[1])), max(...line.map(p => p[1]))];
  return { z(x, y) { if (x < bx[0] || x > bx[1] || y < bx[2] || y > bx[3]) return null; const d = outside(line, x, y); if (d > 0) return null; const r = hypot(x - root[0], y - root[1]), a = atan2(y - root[1], x - root[0]); return lift + min(1.1, -d * .9) + (o.rays === 0 ? 0 : .32 * pow(abs(sin(a * (o.rays || 11))), 3) * step(2, 7, r)) - r * (o.bend || .02); },
    ink(x, y) { const r = hypot(x - root[0], y - root[1]), a = atan2(y - root[1], x - root[0]), d = -outside(line, x, y); let c = blend(ink[0], ink[1], r / reach + .25 * noise(x * .7, y * .7)); if (o.rays !== 0) c = blend(c, ink[2] || ink[0], .5 * pow(abs(sin(a * (o.rays || 11))), 4)); return { c: blend(c, ink[3] || ink[1], step(1.0, .2, d) * .7), gloss: .25 }; } };
}
const tooth = (x, y, len, lean, wide = .9, up = 1) => ({
  z(px, py) { const t = (py - y) * up / len; if (t < 0 || t > 1) return null; const mid = x + lean * t * t, w = wide * pow(1 - t, .75); return abs(px - mid) > w ? null : 2.6 * sqrt(1 - pow((px - mid) / (w + .001), 2)) + 5; },
  ink() { return { c: [.86, .83, .70], gloss: .7 }; }, bare: true });
const eyeball = (x, y, r, iris, pupil = .5, glow = 0) => ({
  z(px, py) { const d = hypot(px - x, py - y); return d > r ? null : 7 + sqrt(r * r - d * d) * .8; },
  ink(px, py) { const d = hypot(px - x, py - y) / r; let c = d < pupil ? [.004, .005, .008] : blend(iris, iris.map(v => v * .25), step(pupil, .95, d)); if (hypot(px - x + r * .28, py - y + r * .34) < r * .24) c = [2, 2, 2]; return { c: d > .88 ? [.01, .015, .02] : c, gloss: .9, glow: d < .88 && d > pupil ? glow : 0 }; }, bare: true });
const lobe = (x, y, rx, ry, z, ink) => ({ z(px, py) { const d = hypot((px - x) / rx, (py - y) / ry); return d > 1 ? null : z + 3.5 * sqrt(1 - d * d); }, ink });
const lamp = (x, y, r, c) => ({ z(px, py) { return hypot(px - x, py - y) > r ? null : 9; }, ink(px, py) { const d = hypot(px - x, py - y) / r; return { c: blend([1.6, 2, 1.8], c, d), gloss: 0, glow: 1 }; }, bare: true });

function render(parts, ox, oy, img, tw) {
  const key = [-.18, -.80, .57], fill = [.35, .55, .75];
  const sample = (x, y) => {
    let best = null, z = -1e9; for (const p of parts) { const h = p.z(x, y); if (h !== null && h > z) { z = h; best = p; } }
    if (!best) return null;
    const e = .22, at = (a, b) => { const h = best.z(a, b); return h === null ? z - .5 : h; };
    let nx = (at(x - e, y) - at(x + e, y)) / (2 * e), ny = (at(x, y - e) - at(x, y + e)) / (2 * e);
    const k = best.bump; if (k) { const b = (a, c) => k(a, c); nx += (b(x - e, y) - b(x + e, y)) / (2 * e); ny += (b(x, y - e) - b(x, y + e)) / (2 * e); }
    const l = hypot(nx, ny, 1), n = [nx / l, ny / l, 1 / l], m = best.ink(x, y, z);
    // Parts that stand higher nearby press a soft shadow into this one.
    let ao = 1; if (!best.bare) for (const [a, b] of [[0, -1.2], [1.1, -.4], [-1.1, -.4], [0, 1.1]]) { let o = -1e9; for (const p of parts) { if (p === best) continue; const h = p.z(x + a, y + b); if (h !== null) o = max(o, h); } if (o > z) ao -= .11 * min(1, (o - z) / 2); }
    const d = max(0, n[0] * key[0] + n[1] * key[1] + n[2] * key[2]), f = max(0, n[0] * fill[0] + n[1] * fill[1] + n[2] * fill[2]);
    const half = [key[0], key[1], key[2] + 1], hl = hypot(...half), sp = pow(max(0, (n[0] * half[0] + n[1] * half[1] + n[2] * half[2]) / hl), 26) * m.gloss, rim = pow(1 - n[2], 3) * .22;
    const g = m.glow || 0;
    return m.c.map((v, i) => v * mix(ao * (.26 + 1.12 * d + .20 * f * [.6, .95, 1.1][i]), 1.25, g) + sp * [.75, .85, .8][i] + rim * [.25, .5, .6][i] * (1 - g));
  };
  for (let j = 0; j < H * S; j++) for (let i = 0; i < W * S; i++) {
    let c = [0, 0, 0], n = 0;
    for (let a = 0; a < AA; a++) for (let b = 0; b < AA; b++) { const q = sample((i + (a + .5) / AA) / S, (j + (b + .5) / AA) / S); if (q) { n++; for (let k = 0; k < 3; k++) c[k] += q[k]; } }
    if (!n) continue;
    const o = ((oy + j) * tw + ox + i) * 4; for (let k = 0; k < 3; k++) img[o + k] = 255 * pow(clamp(c[k] / n), 1 / 2.2); img[o + 3] = 255 * n / (AA * AA);
  }
}
const TOP = [[14,51.5],[30,49.5],[50,45],[72,38.5],[95,32.5],[116,29.5],[134,30],[146,32.8],[154,36.2],[162,38.6],[174,41],[186,45.5],[193,51.5]];
const BOT = [[14,55],[30,57],[50,62.5],[72,71],[92,78],[106,81],[116,79],[127,71],[140,65.5],[156,62.5],[174,60],[187,56.5],[193,53.5]];
const THK = [[14,1.5],[40,8],[70,15],[100,20],[130,21],[152,17],[170,12],[184,7],[193,3]];
const JT = [[104,66],[116,70],[128,75.5],[142,82],[156,86.5],[167,87.5],[175,85.5]], JB = [[104,83],[116,90],[130,96.5],[144,100.5],[157,100.5],[168,96],[175,88.5]], JK = [[104,14],[130,16],[155,12],[175,4]];
const seg = (x,y,a,b) => { const ex=b[0]-a[0], ey=b[1]-a[1], t=clamp(((x-a[0])*ex+(y-a[1])*ey)/(ex*ex+ey*ey)); return [hypot(x-a[0]-ex*t,y-a[1]-ey*t),t]; };
const PI2 = PI/2, CY = [.16,1.05,.92], HOT = [.75,1.9,1.7];
const fang = (x,y,ang,len,w,bend,tone,lift) => { const dx=cos(ang), dy=sin(ang); return {
  z(px,py){ const u=((px-x)*dx+(py-y)*dy)/len; if(u<0||u>1) return null; const v=-(px-x)*dy+(py-y)*dx-bend*u*u, r=w*pow(1-u,.62)*(u<.12?1.25-u*2:1); return abs(v)>r?null:lift+2.4*sqrt(1-pow(v/(r+.001),2)); },
  ink(px,py){ const u=((px-x)*dx+(py-y)*dy)/len; let c=blend(rgb('3a2530'),tone,step(0,.35,u)); c=blend(c,[.72,.86,.84],step(.45,1,u)*.7); return {c:c.map(v=>v*(.8+.35*noise(px*1.1,py*.6))),gloss:.9}; }, bare:true }; };
const t = trunk({top:TOP,bottom:BOT,thick:THK}), j = trunk({top:JT,bottom:JB,thick:JK});
// --- Light under the skin: bands that break out of the gills and run to the tail.
const band = [[92,.62],[84,.70],[75,.58],[66,.72],[57,.60],[48,.66],[40,.55],[33,.5]];
// Cracks over the skull: each runs from the gills or the jaw and thins out.
const CRACKS=[[[121,40],[129,38.5],[137,41],[146,40]],[[129,38.5],[134,35.5],[140,36]],[[120,50],[129,49],[138,52],[147,50.5],[154,52.5]],[[138,52],[143,56],[151,57]],[[119,60],[126,58.5],[132,61],[138,60]],[[161,49],[167,48],[173,50]],[[129,49],[133,45.5],[139,46.5]]];
function crack(x,y,c){ let g=0; const X=x+1.5*(noise(x*.55,y*.55)-.5)+.8*(noise(x*1.5,y*1.5)-.5), Y=y+2.2*(noise(x*.5+9,y*.5)-.5)+1.0*(noise(x*1.4,y*1.4+5)-.5); for(let i=0;i+1<c.length;i++){ const [d,u]=seg(X,Y,c[i],c[i+1]), k=(i+u)/(c.length-1), w=.62*(1-k)+.16; g=max(g,step(w,w*.2,d)*(.9-.55*k)); } return g; }
function veins(x,y,v) {
  let g=0; const wob=2.6*(fbm(x*.13,y*.19)-.5)+1.1*(noise(x*.5,y*.6)-.5);
  band.forEach(([q,len],i)=>{ const lx=q-7*max(0,v-.15)*(i%2?1:.7)+wob, w=(.95-.07*i)*(1-pow(abs((v-.16-len*.42)/(len*.5)),2.4)); if(w<=0) return; g=max(g,step(w,w*.2,abs(x-lx))*(.95-.05*i)); const fork=q-5-9*pow(max(0,v-.34),1)+wob*1.3, fw=.5*step(.34,.42,v)*step(.34+len*.45,.5,v); if(fw>0) g=max(g,.7*step(fw,fw*.2,abs(x-fork))); });
  // Fine cracks over the skull.
  for(const c of CRACKS) g=max(g,crack(x,y,c));
  return g; }
const gill = (x,y,v,k=1.25) => { let g=0; for(let i=0;i<6;i++){ const q=95+i*4.3-pow(abs(y-53),2)*.013-(y-53)*.05, a=.20+.02*i, b=.84-.035*i; const w=k*pow(max(0,sin(PI*clamp((v-a)/(b-a)))),.45); if(w>0) g=max(g,step(w,w*.15,abs(x-q))); } return g; };
const scars = [[[126,35],[139,55]],[[131,34],[143,52]],[[150,40],[163,56]],[[58,47],[71,60]],[[162,42],[150,61]],[[165,42.5],[155,61]],[[100,36],[107,50]],[[36,50],[46,58]],[[170,44],[178,55]]];
const scar = (x,y) => { let m=9; for(const [a,b] of scars){ const [d,u]=seg(x+.9*noise(y*.5,3),y+.9*noise(x*.5,7),a,b); m=min(m,d+1.3*pow(abs(u*2-1),4)); } return m; };
const bump = (x,y) => { const v=t.v(x,y); return 1.0*fbm(x*.10,y*.20)+.50*fbm(x*.45,y*.6)+.12*noise(x*1.7,y*1.7)-1.3*step(1.3,.2,scar(x,y))-2.0*gill(x,y,v,1.5)-1.6*step(3.4,1.5,near(x,y))+.5*sin((y-curve(BOT,x))*1.9)*step(.70,.80,v)*step(56,70,x)*step(120,112,x); };
const bez=(p,q,s)=>Array.from({length:61},(_,i)=>{const u=i/60;return [0,1].map(k=>p[k]*(1-u)*(1-u)+2*q[k]*u*(1-u)+s[k]*u*u);});
// Anchor chains round the body: the near half of every turn.
const WRAPS=[bez([112,29.3],[124,56],[101,81]),bez([118,29.3],[110,55],[84,76]),bez([88,34],[97,55],[85,76]),bez([74,38],[86,60],[98,80]),bez([60,42],[67,54],[60,67]),bez([139,30.5],[151,46],[141,66]),bez([141,31],[130,52],[112,80])];
const near=(x,y)=>{let m=99;for(const w of WRAPS)for(let i=0;i<60;i+=3)m=min(m,seg(x,y,w[i],w[i+3])[0]);return m;};
function skin(x,y,v) {
  const edge=v+.13*(fbm(x*.16,y*.24)-.5)+.02*sin(x*.35);
  let c=blend(rgb('2b363d'),rgb('5d6b72'),step(.03,.50,edge)); c=blend(c,rgb('c9c4b4'),step(.60,.69,edge)*.92);
  c=blend(c,rgb('1f292f'),.65*step(.52,.68,fbm(x*.14+4,y*.2))*step(.62,.3,v)); c=blend(c,rgb('7e8a86'),.35*step(.58,.74,fbm(x*.3+20,y*.34)));
  c=c.map(q=>q*(.74+.5*fbm(x*.8,y*.8)));
  const s=scar(x,y); c=blend(c,rgb('b59a90'),step(1.2,.3,s)*.7);
  c=blend(c,rgb('120b0c'),gill(x,y,v,1.25)*.95);
  const d=near(x,y); c=blend(c,rgb('7a4a30'),.55*step(5.5,2.2,d)*step(.3,.65,fbm(x*.5,y*.16))); c=c.map(q=>q*(1-.72*step(3.7,1.6,d)));
  return {c,gloss:.34,glow:0}; }
const gumInk=(x,y)=>({c:rgb('7a3a38').map(q=>q*(.5+.7*noise(x*.9,y*.9))),gloss:.9});
const body={z:t.z,ink:(x,y)=>skin(x,y,t.v(x,y)),bump};
const gum={z(x,y){const b=curve(BOT,x);return x<124||x>190||y<b-1.5-.8*noise(x*.5,1)||y>b+.7?null:16;},ink:gumInk,bare:true};
const jaw={z(x,y){const h=j.z(x,y);return h===null?null:h-1;},bump:(x,y)=>.9*fbm(x*.12,y*.2)+.5*fbm(x*.5,y*.6)+.55*sin((y-curve(JB,x))*1.6)*step(.45,.7,j.v(x,y)),ink(x,y){const v=j.v(x,y); if(v<.13+.05*noise(x*.5,2)) return gumInk(x,y); const r=skin(x,y,.60+.35*v); r.glow=0; r.c=r.c.map(q=>q*.92); return r;}};
const line=rounded([[112,66],[128,62.5],[150,58],[178,55],[168,63],[158,72],[158,80],[168,88],[150,89],[130,83],[114,78]]);
const mouth={z(x,y){return outside(line,x,y)>0?null:-30;},ink(x,y){const d=step(166,120,x+3*(noise(x*.3,y*.3)-.5)); const ribs=.5+.5*sin((x+abs(y-72)*.5)*.95); return {c:blend(rgb('6b2a2a'),rgb('0c0405'),clamp(d*1.15)).map(q=>q*(.55+.6*ribs)),gloss:.5,glow:0};},bare:true};
const tl=rounded([[118,78],[132,77.5],[148,82],[160,84.5],[163,87],[150,90],[130,87]]);
const tongue={z(x,y){return outside(tl,x,y)>0?null:-8+4*noise(x*.2,y*.5);},ink:(x,y)=>({c:rgb('7e4040').map(q=>q*(.5+.8*noise(x*.6,y*.9))),gloss:.9})};
const bone=rgb('cfc6a6'), dim=rgb('6b6350'), up=[], low=[];
for(let i=0;i<17;i++){ const x=189-i*3.55,h=hash(i,21); up.push(fang(x-1.7,curve(BOT,x-1.7)-1,PI2+.2,5.5+2*h,.9,-.6,dim,6)); const big=(i%3===1?1.5:.85)*(i>11?.6:1); up.push(fang(x,curve(BOT,x)-1.1,PI2+.06+.28*(h-.4),(7.2+4*h)*big,1.0+.45*big,-1.5,bone,15)); }
for(let i=0;i<14;i++){ const x=172-i*3.6,h=hash(i,33); low.push(fang(x-1.7,curve(JT,x-1.7)+1,-PI2+.05,5+2*h,.9,.5,dim,6)); const big=(i%3===0?1.55:.85)*(i>9?.6:1); low.push(fang(x,curve(JT,x)+1.5,-PI2-.02+.3*(h-.5),(7+4*h)*big,1.0+.45*big,1.3,bone,15)); }
const web=['36434a','5c6a70','2a343a','1c2529'].map(rgb);
function glowfin(pts,root,o={}){ const f=fin(pts,root,web,{rays:0,reach:o.reach||40,lift:o.lift||0}), n=o.n||5; return {...f,ink(x,y){ const r=f.ink(x,y), a=atan2(y-root[1],x-root[0]), d=hypot(x-root[0],y-root[1])/(o.reach||40); const s=abs(((a*n/1.1+1.1*(fbm(x*.15,y*.15)-.5))%1+1)%1-.5)*d*(o.reach||40)*.9/n*2.2; const g=0; r.c=r.c.map(q=>q*(.65+.7*fbm(x*.6,y*.6))); if(g>.02){r.c=blend(r.c,CY,g);r.glow=g;} r.gloss=.25; return r; }}; }
const fins=[
  glowfin([[24,51],[19,38],[12,20],[1,2,1],[3.5,15],[7,21,1],[5.5,26],[12,35],[9.5,38,1],[14,45],[12.5,52],[11,60],[13,63,1],[9,70],[11,78,1],[6,90,1],[14,77],[20,64],[24,56]],[26,53.5],{reach:56,n:7}),
  glowfin([[110,32],[103,19],[93,8],[82,.5,1],[85,8],[82.5,13,1],[86,16],[81,21,1],[84,25],[79,29,1],[81,35]],[99,35],{reach:36,n:5}),
  glowfin([[52,46],[46,39],[38,34,1],[41,40],[37,43,1],[39,49]],[49,48],{reach:18,n:3}), glowfin([[60,65],[52,75],[42,84,1],[45,75],[42,72,1],[46,62]],[58,63],{reach:24,n:3})];
const far=glowfin([[112,78],[117,94],[111,111,1],[108,101],[105,99,1],[101,80]],[109,78],{reach:34,lift:-16,glow:.35,n:3});
const pf=glowfin([[106,70],[97,84],[83,99],[63,113,1],[68,103],[66,99,1],[73,96],[71,91,1],[78,86],[82,78],[90,69]],[101,70],{reach:56,n:6}), pec={...pf,z(x,y){const h=pf.z(x,y);return h===null?null:h+24*step(50,5,hypot(x-101,y-70));}};
// A small sunken eye under a heavy brow.
const ex=157,ey=45.2;
const socket={z(x,y){const d=hypot((x-ex)/4.6,(y-ey-.1*(x-ex))/2.5);return d>1?null:(t.z(x,y)??0)+.5-1.5*(1-d);},ink:()=>({c:[.003,.003,.005],gloss:.5}),bare:true};
const eye={z(x,y){const d=hypot(x-ex,y-ey);return d>1.75||y<ey-1.0+.3*(x-ex)?null:30+sqrt(3.1-d*d);},ink(x,y){const d=hypot(x-ex-.1,y-ey-.1);return {c:hypot(x-ex+.55,y-ey+.1)<.36?[1,1.05,1]:d<1.0?[.002,.002,.003]:rgb('2e2a20'),gloss:.9,glow:0};},bare:true};
const brow={z(x,y){const [d,u]=seg(x,y,[151,40.6],[163,45]);const r=1.7*sin(PI*clamp(u*.8+.12));return d>r?null:(t.z(x,y)??10)+2.2*sqrt(1-d*d/(r*r+.001));},ink:(x,y)=>({c:rgb('3a464c').map(q=>q*(.7+.6*noise(x,y))),gloss:.45})};
const nose={z(x,y){return hypot((x-182)/1.6,y-49.3)>.7?null:(t.z(x,y)??0)+.5;},ink:()=>({c:[.003,.003,.004],gloss:.2}),bare:true};
const boxed=(p,a,b,c,d)=>({...p,z:(x,y)=>x<a||x>c||y<b||y>d?null:p.z(x,y)});
const rust=(x,y)=>({c:blend(rgb('4a3a33'),rgb('9a5a34'),step(.3,.75,fbm(x*.7,y*.7))).map(q=>q*(.7+.6*noise(x*1.8,y*1.8))),gloss:.75});
function links(line,k=1.35,lift=25){const out=[];let acc=0,n=0;for(let i=1;i<line.length;i++){const a=line[i-1],b=line[i],L=hypot(b[0]-a[0],b[1]-a[1]),an=atan2(b[1]-a[1],b[0]-a[0]);let p=0;while(acc+L-p>=3.3*k){p+=3.3*k-acc;acc=0;const cx=mix(a[0],b[0],p/L),cy=mix(a[1],b[1],p/L),flat=n++%2,R=3*k;
  out.push(boxed({z(x,y){const u=((x-cx)*cos(an)+(y-cy)*sin(an))/k,v=(-(x-cx)*sin(an)+(y-cy)*cos(an))/k;if(flat)return abs(u)<2.5&&abs(v)<.62?lift+1.6+sqrt(.4-v*v):null;const d=hypot(u/2.65,v/1.7);return d>1||d<.50?null:lift+1.5-pow(abs(d-.75)*4,2)*1.2;},ink:rust,bare:true},cx-R,cy-R,cx+R,cy+R));}acc+=L-p;}return out;}
const bar=(pts,r0,r1,lift=27)=>({z(x,y){let best=null;for(let i=0;i+1<pts.length;i++){const[d,u]=seg(x,y,pts[i],pts[i+1]),r=mix(r0,r1,(i+u)/(pts.length-1));if(d<=r){const h=lift+sqrt(r*r-d*d);if(best===null||h>best)best=h;}}return best;},ink:rust,bare:true,bump:(x,y)=>.5*fbm(x*.9,y*.9)});
// An old ship anchor hung by its ring at (x,y), k units of scale, turned by a.
function anchor(x,y,k,a){const P=(u,v)=>[x+(u*cos(a)-v*sin(a))*k,y+(u*sin(a)+v*cos(a))*k];const arc=s=>Array.from({length:9},(_,i)=>{const q=i/8*1.15;return P(s*11*sin(q),27-11*(1-cos(q)));});
  const fl=s=>{const l=rounded([[...P(s*6.2,19.5),1],[...P(s*12.6,16,),1],[...P(s*13.2,24.5),1],P(s*9.5,23)]);return{z:(q,w)=>outside(l,q,w)>0?null:29,ink:rust,bare:true,bump:(q,w)=>.5*fbm(q*.9,w*.9)};};
  const ring={z(q,w){const c=P(0,1.2),d=hypot(q-c[0],w-c[1])/k;return d>2.6||d<1.5?null:27+sqrt(.31-pow(d-2.05,2))*k;},ink:rust,bare:true};
  return[ring,bar([P(0,3),P(0,27)],1.1*k,1.5*k),bar([P(-7,6.2),P(7,6.2)],1.0*k,1.0*k,28),bar(arc(1),1.6*k,.9*k),bar(arc(-1),1.6*k,.9*k),fl(1),fl(-1)];}
const wraps=WRAPS.flatMap((w,i)=>links(w,[1.45,1.3,1.35,1.3,1.1,1.25,1.3][i],24+i%3));
const barn=[];for(let i=0;i<30;i++){const x=40+hash(i,2)*120,v=.04+.26*hash(i,5)*hash(i,8),y=mix(curve(TOP,x),curve(BOT,x),v),r=.45+.75*hash(i,3),h=t.z(x,y)||0;barn.push(boxed({z(a,b){const d=hypot(a-x,b-y)/r;return d>1?null:h+1.5*r*(1-d*d)-(d<.35?1.3*r:0)+.4;},ink(a,b){const d=hypot(a-x,b-y)/r;return{c:d<.33?rgb('1a1814'):blend(rgb('a9a28c'),rgb('67705f'),noise(a*2,b*2)),gloss:.2};}},x-r,y-r,x+r,y+r));}
const drop=bez([60,67],[57,82],[59,97]), drag=bez([98,80],[101,94],[97,106]), tailc=bez([60,42],[40,40],[22,62]);
const layers={body:[...fins,body,gum,...up,...barn,socket,eye,brow,nose,...wraps],jaw:[jaw,...low],mouth:[mouth,tongue],pec:[pec],far:[far],hang:[...links(drop,1.15),...anchor(59,98,1.35,.12)],drag:[...links(drag,1.25),...anchor(97,107,.95,-.25)]};
function paint(parts,file){
  const key=[-.25,-.82,.52],w=W*S,h=H*S,img=Buffer.alloc(w*h*4),lit=Buffer.alloc(w*h*3);
  const sample=(x,y)=>{let best=null,z=-1e9;for(const p of parts){const q=p.z(x,y);if(q!==null&&q>z){z=q;best=p;}}if(!best)return null;
    const e=.2,at=(a,b)=>{const q=best.z(a,b);return q===null?z-.5:q;};let nx=(at(x-e,y)-at(x+e,y))/(2*e),ny=(at(x,y-e)-at(x,y+e))/(2*e);const k=best.bump;if(k){nx+=(k(x-e,y)-k(x+e,y))/(2*e);ny+=(k(x,y-e)-k(x,y+e))/(2*e);}
    const l=hypot(nx,ny,1),n=[nx/l,ny/l,1/l],m=best.ink(x,y,z),g=m.glow||0,d=max(0,n[0]*key[0]+n[1]*key[1]+n[2]*key[2]),hz=key[2]+1,hl=hypot(key[0],key[1],hz),sp=pow(max(0,(n[0]*key[0]+n[1]*key[1]+n[2]*hz)/hl),22)*m.gloss,rim=pow(1-n[2],2.2)*(n[1]<0?.20:.07);
    return [m.c.map((v,i)=>v*mix(.30+1.25*d,0,g)+(sp*[.30,.42,.50][i]+rim*[.22,.50,.66][i])*(1-g)),m.c.map(v=>v*g)];};
  for(let q=0;q<h;q++)for(let i=0;i<w;i++){const c=[0,0,0],L=[0,0,0];let n=0;for(let a=0;a<AA;a++)for(let b=0;b<AA;b++){const r=sample((i+(a+.5)/AA)/S,(q+(b+.5)/AA)/S);if(r){n++;for(let k=0;k<3;k++){c[k]+=r[0][k];L[k]+=r[1][k];}}}if(!n)continue;const o=q*w+i;for(let k=0;k<3;k++){img[o*4+k]=255*pow(clamp(c[k]/n),1/2.2);lit[o*3+k]=255*pow(clamp(L[k]/n/1.9),1/2.2);}img[o*4+3]=255*n/(AA*AA);}
  writeFileSync(new URL('gshark_'+file+'.raw',import.meta.url),img);writeFileSync(new URL('gshark_'+file+'_lit.raw',import.meta.url),lit);}
paint(layers[process.argv[2]],process.argv[2]);
