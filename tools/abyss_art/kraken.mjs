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
  const e=1.5,hh=(a,b)=>.9*fbm(a*.03,b*.05)*18+.6*fbm(a*.12,b*.14)*7;let nx=-(hh(x+e,y)-hh(x-e,y))/(2*e),ny=v*1.1-(hh(x,y+e)-hh(x,y-e))/(2*e);
  let skin=[mix(.20,.36,hgt),mix(.15,.20,hgt),mix(.19,.25,hgt)];const belly=step(.25,.7,v);skin=skin.map((q,i)=>mix(q,[.56,.42,.40][i],belly*.75));
  const spot=step(.62,.72,noise(x*.045+9,y*.06));skin=skin.map((q,i)=>mix(q,[.50,.33,.27][i],spot*.45*(1-belly)));
  // Two rows of suckers, smaller towards the tip.
  let s=0,pos=18;const scale=r/54;let px=null;for(let t=0;t<AW;){const rr=half(t)*.25,gap=rr*2.3;if(abs(x-t)<rr*1.1){const cy=c+half(t)*.62,d=hypot((x-t)/rr,(y-cy)/(rr*.72));if(d<1){px=d;break;}}t+=gap;}
  let L=clamp(.30+.95*max(0,(-ny*.75+nx*-.2+nz*.55)/sqrt(nx*nx+ny*ny+nz*nz+.2))),sp=pow(max(0,-ny*.62+nz*.6),14)*.5;
  if(px!==null){const ring=exp(-pow((px-.74)/.2,2));skin=[.72,.58,.52].map((q,i)=>mix([.20,.10,.11][i],q,ring+.25*step(.4,.0,px)));L=mix(L,.9,.45);sp*=.3;}
  const rim=pow(1-nz,3)*.25;return [0,1,2].map(i=>skin[i]*L*1.15+sp*[.7,.8,.85][i]+rim*[.3,.5,.6][i]);});
// --- Lair: a hole in the rock with broken lips, dark inside.
const DW=420,DH=360;
save('lair',DW,DH,(x,y)=>{const dx=(x-210)/150,dy=(y-180)/122,a=atan2(dy,dx),w=.16*fbm(cos(a)*2.2+5,sin(a)*2.2+5)+.10*noise(a*5+20,3),d=hypot(dx,dy)+w-.14;
  if(d>1.34)return null;if(d<.86){const k=.045*step(.5,.86,d);return [k*.8,k,k*1.2,1];}
  const lump=fbm(x*.045,y*.045),e=2,hh=(p,q)=>fbm(p*.045,q*.045)*16+fbm(p*.15,q*.15)*6,nx=-(hh(x+e,y)-hh(x-e,y))/(2*e),ny=-(hh(x,y+e)-hh(x,y-e))/(2*e);
  const bev=(d-1.0)*3.2,L=clamp(.36+.5*(-ny-nx*.4)/sqrt(1+nx*nx+ny*ny)+.25*bev*-sin(a));const c=[.40,.43,.46].map((q,i)=>q*mix(.6,1.1,lump)*L*[.95,1,1.05][i]*step(.84,.97,d)*1.25);
  return [...c,step(1.34,1.08,d)];});
// --- The father. Capsules with a rim of light; poses: hang (one arm up), fall, stand.
const seg=(x,y,[ax,ay,r],[bx,by,q])=>{const ex=bx-ax,ey=by-ay,t=clamp(((x-ax)*ex+(y-ay)*ey)/(ex*ex+ey*ey+1e-9));return hypot(x-ax-ex*t,y-ay-ey*t)-mix(r,q,t);};
const poly=(P)=>(x,y)=>{let d=1e9,hit=false;for(let i=0,j=P.length-1;i<P.length;j=i++){const [ax,ay]=P[j],[bx,by]=P[i],ex=bx-ax,ey=by-ay,t=clamp(((x-ax)*ex+(y-ay)*ey)/(ex*ex+ey*ey+1e-9));d=min(d,hypot(x-ax-ex*t,y-ay-ey*t));if((ay>y)!==(by>y)&&x<ex*(y-ay)/ey+ax)hit=!hit;}return hit?-d:d;};
const spline=(P)=>{const o=[],n=P.length;for(let i=0;i<n;i++){const p=[P[(i+n-1)%n],P[i],P[(i+1)%n],P[(i+2)%n]];for(let j=0;j<6;j++){const t=j/6,f=q=>.5*(2*p[1][q]+(p[2][q]-p[0][q])*t+(2*p[0][q]-5*p[1][q]+4*p[2][q]-p[3][q])*t*t+(3*p[1][q]-p[0][q]-3*p[2][q]+p[3][q])*t*t*t);o.push([f(0),f(1)]);}}return poly(o);};
const smin=(a,b,k)=>{const h=clamp(.5+.5*(b-a)/k);return mix(b,a,h)-k*h*(1-h);};
const head=(hx,hy,lean)=>(x,y)=>{const c=cos(lean),s=sin(lean),X=(x-hx)*c+(y-hy)*s,Y=(y-hy)*c-(x-hx)*s; // local, face to +x
  let d=hypot(X/1.0,Y/1.12)-25;d=smin(d,seg(X,Y,[14,2,9],[27,6,3.5]),5);          // nose
  d=smin(d,spline([[-14,8],[22,10],[30,24],[22,44],[6,46],[-10,30]])(X,Y),5);      // beard
  d=min(d,spline([[-29,-6],[-26,-30],[0,-37],[24,-30],[27,-9],[0,-12]])(X,Y));     // knitted cap
  d=min(d,seg(X,Y,[-29,-8,6],[28,-9,5.5]));return smin(d,seg(X,Y,[-6,20,14],[-12,44,17]),7);};
const POSES={
 hang:{w:420,h:760,parts:[head(214,262,-.30),spline([[150,316],[196,296],[262,300],[284,340],[272,430],[286,520],[300,600],[262,590],[246,612],[214,590],[184,606],[160,586],[172,500],[160,420]]),
   (x,y)=>seg(x,y,[258,322,21],[276,212,16]),(x,y)=>seg(x,y,[276,212,16],[262,104,11]),(x,y)=>min(seg(x,y,[262,104,11],[260,84,12]),seg(x,y,[250,80,5],[276,82,5])),
   (x,y)=>seg(x,y,[166,330,20],[140,430,15]),(x,y)=>seg(x,y,[140,430,15],[152,508,9]),(x,y)=>seg(x,y,[152,508,10],[158,524,8]),
   (x,y)=>seg(x,y,[196,580,24],[186,650,17]),(x,y)=>seg(x,y,[186,650,16],[166,716,12]),(x,y)=>seg(x,y,[162,722,13],[188,738,9]),
   (x,y)=>seg(x,y,[246,580,24],[258,648,17]),(x,y)=>seg(x,y,[258,648,16],[250,712,12]),(x,y)=>seg(x,y,[246,720,13],[272,738,9])]},
 fall:{w:620,h:620,parts:[head(300,216,-.75),spline([[238,268],[290,250],[346,270],[372,316],[388,400],[430,470],[384,470],[356,492],[330,452],[286,470],[262,430],[262,350]]),
   (x,y)=>seg(x,y,[346,282,20],[420,200,15]),(x,y)=>seg(x,y,[420,200,15],[470,104,10]),(x,y)=>min(seg(x,y,[470,104,10],[478,84,11]),min(seg(x,y,[474,86,5],[468,58,3.5]),min(seg(x,y,[480,84,5],[484,54,3.5]),seg(x,y,[484,88,5],[500,62,3.5])))),
   (x,y)=>seg(x,y,[248,290,20],[168,262,15]),(x,y)=>seg(x,y,[168,262,15],[96,196,10]),(x,y)=>min(seg(x,y,[96,196,10],[84,182,10]),min(seg(x,y,[84,184,5],[62,168,3.5]),seg(x,y,[88,178,5],[76,154,3.5]))),
   (x,y)=>seg(x,y,[300,446,24],[238,500,18]),(x,y)=>seg(x,y,[238,500,17],[196,568,12]),(x,y)=>seg(x,y,[192,574,13],[214,590,9]),
   (x,y)=>seg(x,y,[360,450,24],[408,512,18]),(x,y)=>seg(x,y,[408,512,17],[470,548,12]),(x,y)=>seg(x,y,[476,548,13],[488,572,9])]},
 stand:{w:360,h:760,parts:[head(186,92,.06),spline([[120,160],[164,134],[224,138],[252,176],[250,280],[262,400],[276,520],[226,514],[186,524],[146,514],[104,518],[118,400],[112,280]]),
   (x,y)=>seg(x,y,[238,168,20],[262,262,15]),(x,y)=>seg(x,y,[262,262,15],[288,338,10]),(x,y)=>seg(x,y,[290,344,11],[294,356,9]),
   (x,y)=>seg(x,y,[130,172,20],[112,270,15]),(x,y)=>seg(x,y,[112,270,15],[122,352,10]),(x,y)=>seg(x,y,[122,356,11],[126,368,9]),
   (x,y)=>seg(x,y,[152,500,24],[148,610,18]),(x,y)=>seg(x,y,[148,610,17],[146,704,13]),(x,y)=>seg(x,y,[144,716,14],[180,724,10]),
   (x,y)=>seg(x,y,[220,500,24],[224,610,18]),(x,y)=>seg(x,y,[224,610,17],[224,704,13]),(x,y)=>seg(x,y,[224,716,14],[260,724,10])]}};
for(const [n,P] of Object.entries(POSES)){const sd=(x,y)=>P.parts.reduce((d,f)=>min(d,f(x,y)),1e9);
  save('father_'+n,P.w,P.h,(x,y)=>{const d=sd(x,y);if(d>0)return null;const e=1.5,gx=(sd(x+e,y)-sd(x-e,y))/(2*e),gy=(sd(x,y+e)-sd(x,y-e))/(2*e);
    // A warm rim from the lamp on the right, a cold one from the sea above.
    const edge=exp(d/5.5),warm=edge*max(0,gx*.9+gy*.15),cold=edge*max(0,-gy*.9-gx*.25),body=.030+.022*fbm(x*.05,y*.03)+.03*exp(d/22)*max(0,gx);
    return [body*1.15+warm*1.05+cold*.20,body+warm*.70+cold*.42,body*1.25+warm*.34+cold*.52];});}
