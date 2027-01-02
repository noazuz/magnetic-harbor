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
const W = 410, H = 122, S = 3, AA = 2;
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
function paint(parts,file){
  const key=[-.25,-.82,.52],w=W*S,h=H*S,img=Buffer.alloc(w*h*4),lit=Buffer.alloc(w*h*3);
  const sample=(x,y)=>{let best=null,z=-1e9;for(const p of parts){const q=p.z(x,y);if(q!==null&&q>z){z=q;best=p;}}if(!best)return null;
    const e=.2,at=(a,b)=>{const q=best.z(a,b);return q===null?z-.5:q;};let nx=(at(x-e,y)-at(x+e,y))/(2*e),ny=(at(x,y-e)-at(x,y+e))/(2*e);const k=best.bump;if(k){nx+=(k(x-e,y)-k(x+e,y))/(2*e);ny+=(k(x,y-e)-k(x,y+e))/(2*e);}
    const l=hypot(nx,ny,1),n=[nx/l,ny/l,1/l],m=best.ink(x,y,z),g=m.glow||0,d=max(0,n[0]*key[0]+n[1]*key[1]+n[2]*key[2]),hz=key[2]+1,hl=hypot(key[0],key[1],hz),sp=pow(max(0,(n[0]*key[0]+n[1]*key[1]+n[2]*hz)/hl),22)*m.gloss,rim=pow(1-n[2],2.2)*(n[1]<0?.20:.07);
    return [m.c.map((v,i)=>v*mix(.30+1.25*d,0,g)+(sp*[.30,.42,.50][i]+rim*[.22,.50,.66][i])*(1-g)),m.c.map(v=>v*g)];};
  for(let q=0;q<h;q++)for(let i=0;i<w;i++){const c=[0,0,0],L=[0,0,0];let n=0;for(let a=0;a<AA;a++)for(let b=0;b<AA;b++){const r=sample((i+(a+.5)/AA)/S-200,(q+(b+.5)/AA)/S);if(r){n++;for(let k=0;k<3;k++){c[k]+=r[0][k];L[k]+=r[1][k];}}}if(!n)continue;const o=q*w+i;for(let k=0;k<3;k++){img[o*4+k]=255*pow(clamp(c[k]/n),1/2.2);lit[o*3+k]=255*pow(clamp(L[k]/n/1.9),1/2.2);}img[o*4+3]=255*n/(AA*AA);}
  writeFileSync(new URL('eel_'+file+'.raw',import.meta.url),img);writeFileSync(new URL('eel_'+file+'_lit.raw',import.meta.url),lit);}
const seg=(x,y,a,b)=>{const ex=b[0]-a[0],ey=b[1]-a[1],t=clamp(((x-a[0])*ex+(y-a[1])*ey)/(ex*ex+ey*ey));return[hypot(x-a[0]-ex*t,y-a[1]-ey*t),t];};
const PI2=PI/2;
const fang=(x,y,ang,len,w,bend,tone,lift)=>{const dx=cos(ang),dy=sin(ang);return{z(px,py){const u=((px-x)*dx+(py-y)*dy)/len;if(u<0||u>1)return null;const v=-(px-x)*dy+(py-y)*dx-bend*u*u,r=w*pow(1-u,.62)*(u<.12?1.25-u*2:1);return abs(v)>r?null:lift+2.2*sqrt(1-pow(v/(r+.001),2));},ink(px,py){const u=((px-x)*dx+(py-y)*dy)/len;let c=blend(rgb('5a3a30'),tone,step(0,.35,u));c=blend(c,[.9,.88,.78],step(.45,1,u)*.6);return{c:c.map(v=>v*(.8+.35*noise(px*1.1,py*.6))),gloss:.9};},bare:true};};
const which=process.argv[2];
const PATH=[[140,56],[110,56],[80,56],[50,56],[20,56],[-10,56],[-40,56],[-70,56],[-100,56],[-130,56],[-160,56],[-190,56]];
// Dense centre line with length along it.
const C=[];{let a=0;for(let i=0;i+1<PATH.length;i++){const p=[PATH[max(0,i-1)],PATH[i],PATH[i+1],PATH[min(PATH.length-1,i+2)]];for(let k=0;k<12;k++){const t=k/12,f=q=>.5*(2*p[1][q]+(p[2][q]-p[0][q])*t+(2*p[0][q]-5*p[1][q]+4*p[2][q]-p[3][q])*t*t+(3*p[1][q]-p[0][q]-3*p[2][q]+p[3][q])*t*t*t);const n=[f(0),f(1)];if(C.length)a+=hypot(n[0]-C.at(-1)[0],n[1]-C.at(-1)[1]);C.push([...n,a]);}}}
const LEN=C.at(-1)[2],O={
 moray:{r:15,fin:6.5,tail:.9,top:[[126,43],[140,38.5],[154,37.5],[164,40.5],[176,46.5],[188,51],[195,56]],bot:[[126,70],[138,71.5],[146,67],[158,62.8],[172,61],[186,60.5],[195,58.5]],jt:[[132,64],[144,69.5],[158,76.5],[172,81],[185,81]],jb:[[132,74],[144,83],[158,89],[174,90],[185,83.5]],eye:[163,47.5,1.9]},
 ghost:{r:11.5,fin:8,tail:.75,top:[[126,46],[140,42.5],[154,41.5],[166,43.5],[178,47.5],[192,51.5],[202,54.5]],bot:[[126,67],[138,68],[146,64],[160,60],[176,58.4],[192,58],[202,57]],jt:[[132,62],[144,67],[160,75],[178,82],[194,86]],jb:[[132,71],[144,77.5],[160,84.5],[178,90],[194,88.5]],eye:[166,49.5,1.5]},
 wreck:{r:16.5,fin:5,tail:1,top:[[126,41],[140,36.5],[156,35.5],[168,39],[180,45],[190,51],[195,57]],bot:[[126,72],[138,73.5],[147,68],[160,64],[174,62.5],[186,62],[195,60]],jt:[[132,66],[144,71],[158,77.5],[172,81.5],[188,80.5]],jb:[[132,77],[144,86.5],[158,93],[176,93],[188,84]],eye:[166,46.5,1.9]},
 gulper:{r:10,fin:3.5,tail:.7,top:[[134,42],[148,38],[162,36.5],[176,37.5],[190,40.5],[200,45]],bot:[[134,58],[146,60],[152,55],[168,50.5],[186,49],[200,47]],jt:[[138,56],[146,66],[158,80],[174,92],[192,99]],jb:[[138,62],[146,80],[158,97],[176,106],[192,102]],eye:[191,43.6,1.5]}}[which];
const rad=a=>{const u=a/LEN;return max(.6,O.r*(1+.10*sin(min(1,u*3)*PI))*pow(max(0,1-pow(u,2.2)),O.tail));};
let K='',V=null;
const find=(x,y)=>{const key=x+','+y;if(key===K)return V;let best=null,zb=-1e9;for(let i=0;i+1<C.length;i++){const a=C[i],b=C[i+1];const q=rad(a[2])+O.fin+2;if(x<min(a[0],b[0])-q||x>max(a[0],b[0])+q||y<min(a[1],b[1])-q||y>max(a[1],b[1])+q)continue;const[d,t]=seg(x,y,a,b),L=mix(a[2],b[2],t),r=rad(L),s=((b[0]-a[0])*(y-a[1])-(b[1]-a[1])*(x-a[0]))>0?-d:d;if(d>r)continue;const z=sqrt(max(0,r*r-d*d))-L*.17;if(z>zb){zb=z;best={L,s:s/r,z};}}K=key;V=best;return best;};
const S_={moray:{back:'4a3a22',side:'8a6b34',belly:'c2a564',spot:'20170f',gloss:.55},ghost:{back:'9a9a90',side:'c4bdae',belly:'ded3c2',spot:'8c7f80',gloss:.7},wreck:{back:'232c30',side:'4c585a',belly:'a09a86',spot:'151b1e',gloss:.5},gulper:{back:'0f0e13',side:'26212a',belly:'3a3038',spot:'08070a',gloss:.8}}[which];
const cols=Object.fromEntries(Object.entries(S_).map(([k,v])=>[k,typeof v==='string'?rgb(v):v]));
const scarL=[[20,-.5,34,.2],[24,-.55,38,.15],[72,-.6,80,.1],[110,-.3,122,.4],[-26,-.4,-16,.15]];
const scar=(L,s)=>{let m=9;for(const[a,b,c,d]of scarL){const[q,u]=seg(L,s*O.r,[a,b*O.r],[c,d*O.r]);m=min(m,q+.8*(noise(L*.8,s*9)-.5)+1.3*pow(abs(u*2-1),4));}return m;};
function skin(L,s){const v=.5+.5*s,x=L,y=s*O.r;let c=blend(cols.back,cols.side,step(.05,.5,v+.15*(fbm(x*.13,y*.2)-.5)));c=blend(c,cols.belly,step(.66,.9,v+.15*(fbm(x*.2,y*.25)-.5)));
 if(which==='moray'){const n=fbm(x*.22+3,y*.26),m=fbm(x*.55+9,y*.6);c=blend(c,cols.spot,step(.50,.60,n)*.88*step(1,.72,v));c=blend(c,rgb('d8b95e'),step(.60,.68,m)*.6*step(.53,.46,n));}
 else if(which==='ghost'){const q=abs(fbm(x*.13,y*.17)-.5);c=blend(c,rgb('8a4a52'),.6*step(.022,.004,q));c=blend(c,cols.spot,.5*step(.55,.7,fbm(x*.18+4,y*.2)));}
 else c=blend(c,cols.spot,.7*step(.52,.68,fbm(x*.16+4,y*.2))*step(.85,.5,v));
 if(which==='wreck')c=blend(c,rgb('5b6a4a'),.45*step(.55,.7,fbm(x*.3+30,y*.3))*step(.5,.2,v));
 c=blend(c,rgb(which==='ghost'?'a35c54':'b79a88'),step(1.0,.25,scar(L,s))*.7);
 return{c:c.map(q=>q*(.74+.5*fbm(x*.8,y*.8))),gloss:cols.gloss};}
const bumpB=(L,s)=>1.0*fbm(L*.14,s*3)+.55*fbm(L*.5,s*7)+(which==='ghost'||which==='gulper'?.28*sin(L*1.1+abs(s)*2):.15*noise(L*1.7,s*16))-1.1*step(1,.2,scar(L,s));
const body={z(x,y){const f=find(x,y);return f?f.z:null;},ink(x,y){const f=find(x,y);return f?skin(f.L,f.s):{c:[0,0,0],gloss:0};},bump(x,y){const f=find(x,y);return f?bumpB(f.L,f.s):0;}};
// The long fringe down the back, torn and rayed.
const fringe={z(x,y){let zb=null;for(let i=4;i+1<C.length;i++){const a=C[i],b=C[i+1],q=rad(a[2])+O.fin+1;if(x<min(a[0],b[0])-q||x>max(a[0],b[0])+q||y<min(a[1],b[1])-q||y>max(a[1],b[1])+q)continue;const[d,t]=seg(x,y,a,b),L=mix(a[2],b[2],t),r=rad(L),up=((b[0]-a[0])*(y-a[1])-(b[1]-a[1])*(x-a[0]))>0;if(up===false&&L<LEN*.55)continue;if(up===false&&0)continue;const h=O.fin*step(8,26,L)*(up?1:.7)*(.55+.45*abs(sin(L*.33+noise(L*.2,1)*3)))*(hash(floor(L*.33),4)>.86?.45:1)*mix(1,.75,L/LEN);if(d>r+h||d<r*.7)continue;const z=-2-L*.17-(d-r)*.25;if(zb===null||z>zb){zb=z;fringe.v=[L,(d-r)/(h+.01),up];}}return zb;},ink(x,y){if(fringe.z(x,y)===null)return{c:[0,0,0],gloss:0};const[L,q]=fringe.v;let c=blend(cols.back,cols.side,.25+.6*q);c=blend(c,rgb('0d0c0c'),.6*step(.65,.95,sin(L*2.1+q*1.2)*.5+.5));if(which==='ghost')c=blend(c,rgb('b0605c'),.45*(1-q));return{c:c.map(v=>v*(.65+.5*fbm(x*.6,y*.6))),gloss:.35};}};
const prof=(k,x)=>curve(k,x),thick=[[O.top[0][0],O.r],[O.top[0][0]+16,O.r+1],[170,O.r*.72],[O.top.at(-1)[0]-7,O.r*.42],[O.top.at(-1)[0],2]];
const t=trunk({top:O.top,bottom:O.bot,thick}),j=trunk({top:O.jt,bottom:O.jb,thick:[[O.jt[0][0],O.r*.8],[150,O.r*.8],[170,O.r*.6],[O.jt.at(-1)[0],2.5]]});
const nx=O.top[0][0],gum=(x,y)=>({c:rgb(which==='gulper'?'3a1f28':'7a3a38').map(q=>q*(.5+.7*noise(x*.9,y*.9))),gloss:.9});
const gillP=[nx+6,O.bot[0][1]-10],head={z:t.z,ink(x,y){const v=t.v(x,y),r=skin(140-x,v*2-1),g=hypot((x-gillP[0])/3.1,(y-gillP[1])/1.9);if(g<1.5)r.c=blend(r.c,[.008,.005,.006],step(1.25,.7,g));return r;},bump:(x,y)=>{const v=t.v(x,y);return bumpB(140-x,v*2-1)-1.6*step(1.5,.6,hypot((x-gillP[0])/3.1,(y-gillP[1])/1.9))+1.2*abs(noise(x*.28,y*.35)-.5);}};
const lip={z(x,y){const b=prof(O.bot,x);return x<O.bot[2][0]-2||x>O.bot.at(-1)[0]-1||y<b-1.3-.7*noise(x*.5,1)||y>b+.5?null:t.z(x,b-2)===null?8:12;},ink:gum,bare:true};
const jaw={z(x,y){const h=j.z(x,y);return h===null?null:h-1;},ink(x,y){const v=j.v(x,y);return v<.15?gum(x,y):skin(140-x,.15+v*.8);},bump:(x,y)=>bumpB(140-x,j.v(x,y))+.45*sin((y-curve(O.jb,x))*1.7)*step(.4,.7,j.v(x,y))};
const hx=O.bot[2][0],m=rounded([[hx-8,prof(O.bot,hx-6)-4],[hx+8,prof(O.bot,hx+8)-2],[hx+26,prof(O.bot,hx+26)-2],[hx+38,prof(O.bot,hx+38)-2],[hx+27,(prof(O.bot,hx+27)+prof(O.jt,hx+27))/2],[hx+30,prof(O.jt,hx+30)+2],[hx+14,prof(O.jt,hx+14)+3],[hx-2,prof(O.jt,hx-2)+3]]);
const mouth={z(x,y){return outside(m,x,y)>0?null:-30;},ink(x,y){const d=step(hx+32,hx-2,x),w=.5+.5*sin((x+abs(y-70)*.4)*1.1);return{c:blend(rgb(which==='gulper'?'4a2430':'74302e'),[.006,.002,.003],clamp(d*1.1)).map(q=>q*(.5+.7*w)),gloss:.6};},bare:true};
const bone=rgb(which==='gulper'?'a9b0a4':'d2c8a6'),dim=rgb('6b6350'),teeth=[],B=O.bot.at(-1)[0]-3,J=O.jt.at(-1)[0]-3,big=which==='ghost'?1.45:which==='gulper'?.55:1,step_=which==='gulper'?2.4:3.3;
for(let i=0;B-i*step_>hx+1;i++){const x=B-i*step_,h=hash(i,41),q=(i%3===1?1.5:.8)*big*(x<hx+10?.6:1);teeth.push(...[fang(x-1.5,prof(O.bot,x-1.5)-.8,PI2+.3,4+2*h,.8,-.5,dim,4),fang(x,prof(O.bot,x)-.9,PI2+.22+.3*(h-.5),(5.5+3*h)*q,.75+.4*min(1.4,q),-1.5,bone,13)].map(f=>({...f,top:true})));}
for(let i=0;J-i*step_>hx+2;i++){const x=J-i*step_,h=hash(i,57),q=(i%3===0?1.5:.8)*big*(x<hx+10?.6:1);teeth.push(fang(x-1.5,prof(O.jt,x-1.5)+.9,-PI2+.05,4+2*h,.8,.5,dim,4),fang(x,prof(O.jt,x)+1.2,-PI2-.12+.3*(h-.5),(5.5+3*h)*q,.75+.4*min(1.4,q),1.4,bone,13));}
const[ex,ey,er]=O.eye,ec=rgb({moray:'d9a63a',ghost:'e4e6dc',wreck:'a7a58a',gulper:'c9c38a'}[which]);
const socket={z(x,y){const d=hypot((x-ex)/1.5,y-ey);return d>er*1.35?null:(t.z(x,y)??0)+.4;},ink:()=>({c:[.006,.005,.005],gloss:.5}),bare:true},eye={z(x,y){const d=hypot(x-ex,y-ey);return d>er||y<ey-er*.5+.35*(x-ex)?null:30+sqrt(er*er-d*d);},ink(x,y){const d=hypot(x-ex,y-ey)/er;return{c:hypot(x-ex+er*.35,y-ey+er*.1)<er*.2?[1,1,1]:which!=='ghost'&&abs(x-ex-.1)<er*.26&&d<.85?[.003,.003,.003]:blend(ec,ec.map(q=>q*.15),step(.4,1,d)),gloss:.9};},bare:true};
const tx=O.top.at(-1)[0],nost=[0,5].map(k=>({z(x,y){const X=tx-5-k,Y=prof(O.top,X)+.8;if(which==='gulper')return null;const u=Y-y;return u<-1||u>2.6||abs(x-X-u*.5)>.8-.12*u?null:16;},ink:()=>({c:cols.side.map(q=>q*.7),gloss:.4}),bare:true}));
const extra=[];
if(which==='wreck'){const rust=(x,y)=>({c:blend(rgb('4a3a33'),rgb('9a5a34'),step(.3,.75,fbm(x*.7,y*.7))).map(q=>q*(.7+.6*noise(x*1.8,y*1.8))),gloss:.75});
 // A porthole frame it once grew through, and a broken harpoon.
 for(const[A,w]of[[66,2.6],[150,2.1]]){const i=C.findIndex(p=>p[2]>=A),a=C[i-1],b=C[i+1],an=atan2(b[1]-a[1],b[0]-a[0]),r=rad(A)+1.6,[cx,cy]=C[i];extra.push({z(x,y){const u=(x-cx)*cos(an)+(y-cy)*sin(an),s=-(x-cx)*sin(an)+(y-cy)*cos(an);if(abs(s)>r)return null;const bow=u-4.5*sqrt(1-s*s/(r*r))*.6;if(abs(bow)>w)return null;const bolt=abs(((s+40)%5)-2.5)<.8&&abs(bow)<.8?1.2:0;return sqrt(max(0,r*r-s*s))-A*.17+2.5-pow(abs(bow)/w,3)+bolt;},ink:rust,bare:true,bump:(x,y)=>.5*fbm(x*.9,y*.9)});}
 const H=[[112,54],[96,24]];extra.push({z(x,y){const[d,u]=seg(x,y,H[0],H[1]);const r=u<.3?1.4:1.05;return d>r?null:22+sqrt(r*r-d*d);},ink(x,y){const u=seg(x,y,H[0],H[1])[1];return u<.3?rust(x,y):{c:rgb('7d5a3a').map(q=>q*(.6+.7*noise(x*2,y*.5))),gloss:.15};},bare:true});
 for(let i=0;i<34;i++){const L=6+hash(i,2)*170,s=-.85+.7*hash(i,5),k=C.findIndex(p=>p[2]>=L),a=C[k-1]||C[0],b=C[k],an=atan2(b[1]-a[1],b[0]-a[0]),r0=rad(L)*s,x=b[0]-sin(an)*-r0*-1,y=b[1]+cos(an)*-r0,r=.5+.8*hash(i,3);extra.push({z(p,q){const d=hypot(p-x,q-y)/r;if(d>1)return null;const f=find(p,q);return f&&abs(f.L-L)<6?f.z+1.4*r*(1-d*d)-(d<.35?1.2*r:0)+.4:null;},ink(p,q){const d=hypot(p-x,q-y)/r;return{c:d<.33?rgb('1a1814'):blend(rgb('b0a892'),rgb('67705f'),noise(p*2,q*2)),gloss:.2};}});}}
if(which==='ghost')for(let i=0;i<5;i++){const x0=nx+2+i*2.6,y0=gillP[1]-5+i*.8;const P=[[x0,y0],[x0-5-i,y0+7],[x0-8-i*2,y0+15+hash(i,1)*6],[x0-14-i,y0+21+hash(i,2)*8]];extra.push({z(x,y){let d=9,u=0;for(let k=0;k<3;k++){const q=seg(x,y,P[k],P[k+1]);if(q[0]<d){d=q[0];u=(k+q[1])/3;}}const w=(1.7+.7*sin(u*16+i))*(1-u*.75);return d>w?null:17-u*3+.5*(w-d);},ink:(x,y)=>({c:rgb('a8434a').map(q=>q*(.6+.7*noise(x*.8,y*.8))),gloss:.6}),bare:true});}
const layer=process.argv[3];
const upT=teeth.filter((_,i)=>teeth[i].top), lowT=teeth.filter((_,i)=>!teeth[i].top);
paint({body:[fringe,body,...extra],head:[head,lip,...upT,socket,eye,...nost],jaw:[jaw,...lowT],mouth:[mouth]}[layer],which+'_'+layer);
