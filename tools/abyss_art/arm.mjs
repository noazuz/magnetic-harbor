// The arm of the thing below, its lair hole and the father as a silhouette. Raw RGBA out.
import { writeFileSync } from 'fs';
const { sqrt, abs, min, max, sin, cos, hypot, exp, PI, atan2, floor, pow } = Math;
const clamp=(x,a=0,b=1)=>min(b,max(a,x)),mix=(a,b,t)=>a+(b-a)*t,step=(a,b,x)=>{const t=clamp((x-a)/(b-a));return t*t*(3-2*t);};
const hash=(x,y)=>{const s=sin(x*127.1+y*311.7)*43758.5453;return s-floor(s);};
const noise=(x,y)=>{const i=floor(x),j=floor(y);let u=x-i,v=y-j;u=u*u*(3-2*u);v=v*v*(3-2*v);return mix(mix(hash(i,j),hash(i+1,j),u),mix(hash(i,j+1),hash(i+1,j+1),u),v);};
const fbm=(x,y)=>noise(x,y)*.55+noise(x*2.1+7,y*2.1)*.28+noise(x*4.3,y*4.3+3)*.17;
const save=(n,w,h,f)=>{const o=Buffer.alloc(w*h*4);for(let y=0;y<h;y++)for(let x=0;x<w;x++){let c=[0,0,0],a=0;for(const [p,q] of [[.25,.25],[.75,.25],[.25,.75],[.75,.75]]){const s=f(x+p,y+q);if(s){a+=s[3]??1;for(let k=0;k<3;k++)c[k]+=s[k]*(s[3]??1);}}if(a>0){const i=(y*w+x)*4;for(let k=0;k<3;k++)o[i+k]=255*clamp(c[k]/a);o[i+3]=255*a/4;}}writeFileSync(n+'.raw',o);};
// --- Arm: root on the left, tip on the right; suckers along the lower edge.
const AW=1400,AH=120,half=x=>54*pow(1-x/AW,.8)+4;
save('arm',AW,AH,(x,y)=>{const r=half(x),c=60,v=(y-c)/r;if(abs(v)>1)return null;
  const nz=sqrt(1-v*v);let hgt=.55*fbm(x*.03,y*.05)+.25*fbm(x*.12,y*.14);
  const e=1.5,hh=(a,b)=>.9*fbm(a*.03,b*.05)*6+.6*fbm(a*.12,b*.14)*2;let nx=-(hh(x+e,y)-hh(x-e,y))/(2*e),ny=v*1.1-(hh(x,y+e)-hh(x,y-e))/(2*e);
  let skin=[mix(.20,.36,hgt),mix(.15,.20,hgt),mix(.19,.25,hgt)];const belly=step(.25,.7,v);skin=skin.map((q,i)=>mix(q,[.56,.42,.40][i],belly*.75));
  const spot=step(.62,.72,noise(x*.045+9,y*.06));skin=skin.map((q,i)=>mix(q,[.50,.33,.27][i],spot*.45*(1-belly)));
  // Two rows of suckers, smaller towards the tip.
  let s=0,pos=18;const scale=r/54;let px=null;for(let t=0;t<AW;){const rr=half(t)*.25,gap=rr*2.3;if(abs(x-t)<rr*1.1){const cy=c+half(t)*.62,d=hypot((x-t)/rr,(y-cy)/(rr*.72));if(d<1){px=d;break;}}t+=gap;}
  let L=clamp(.30+.95*max(0,(-ny*.75+nx*-.2+nz*.55)/sqrt(nx*nx+ny*ny+nz*nz+.2))),sp=pow(max(0,-ny*.62+nz*.6),14)*.5;
  if(px!==null){const ring=exp(-pow((px-.74)/.2,2));skin=[.72,.58,.52].map((q,i)=>mix([.20,.10,.11][i],q,ring+.25*step(.4,.0,px)));L=mix(L,.9,.45);sp*=.3;}
  const rim=pow(1-nz,3)*.25;return [0,1,2].map(i=>skin[i]*L*1.15+sp*[.7,.8,.85][i]+rim*[.3,.5,.6][i]);});
