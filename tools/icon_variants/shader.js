// SDF renderer: brass/copper/wood materials, view-space studio lighting.
window.HEAD=`#version 300 es
precision highp float; out vec4 O; uniform float N; uniform vec2 yp;
vec2 R; bool G=false; const float PI=3.14159265;
void A(float d,float m){ if(m==16.&&G) return; if(d<R.x) R=vec2(d,m); }
mat2 ro(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
float h3(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float no(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(mix(h3(i),h3(i+vec3(1,0,0)),f.x),mix(h3(i+vec3(0,1,0)),h3(i+vec3(1,1,0)),f.x),f.y),mix(mix(h3(i+vec3(0,0,1)),h3(i+vec3(1,0,1)),f.x),mix(h3(i+vec3(0,1,1)),h3(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fb(vec3 p){return no(p)*.55+no(p*2.1+3.)*.28+no(p*4.3+7.)*.17;}
float smin(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float box(vec3 p,vec3 b,float r){vec3 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r;}
float bx2(vec2 p,vec2 b){vec2 q=abs(p)-b;return length(max(q,0.))+min(max(q.x,q.y),0.);}
float cy(vec3 p,float r,float h,float e){vec2 d=abs(vec2(length(p.xz),p.y))-vec2(r,h)+e;return min(max(d.x,d.y),0.)+length(max(d,0.))-e;}
float cx(vec3 p,float r,float h,float e){return cy(p.yxz,r,h,e);}
float cz(vec3 p,float r,float h,float e){return cy(p.xzy,r,h,e);}
float ty(vec3 p,float a,float r){return length(vec2(length(p.xz)-a,p.y))-r;}
float tz(vec3 p,float a,float r){return length(vec2(length(p.xy)-a,p.z))-r;}
float tx(vec3 p,float a,float r){return length(vec2(length(p.yz)-a,p.x))-r;}
float sp(vec3 p,float r){return length(p)-r;}
float cap(vec3 p,vec3 a,vec3 b,float r){vec3 q=p-a,c=b-a;return length(q-c*clamp(dot(q,c)/dot(c,c),0.,1.))-r;}
float tap(vec3 p,vec3 a,vec3 b,float r,float s){vec3 q=p-a,c=b-a;float h=clamp(dot(q,c)/dot(c,c),0.,1.);return (length(q-c*h)-mix(r,s,h))*.9;}
float sg(vec2 p,vec2 a,vec2 b){vec2 q=p-a,c=b-a;return length(q-c*clamp(dot(q,c)/dot(c,c),0.,1.));}
float ell(vec3 p,vec3 r){float k=length(p/r),l=length(p/(r*r));return k*(k-1.)/max(l,1e-4);}
float co(vec3 p,float h,float a,float b,float e){float t=clamp(p.y/h*.5+.5,0.,1.);vec2 d=vec2(length(p.xz)-mix(a,b,t),abs(p.y)-h)+e;return (min(max(d.x,d.y),0.)+length(max(d,0.))-e)*.9;}
float ex(float d,float z,float h){vec2 w=vec2(d,abs(z)-h);return min(max(w.x,w.y),0.)+length(max(w,0.));}
vec2 po(vec2 p,float n){float s=2.*PI/n,a=atan(p.y,p.x);a=mod(a+s*.5,s)-s*.5;return length(p)*vec2(cos(a),sin(a));}
float lk(vec3 p,float l,float a,float r){p.y=max(abs(p.y)-l,0.);p.y*=1.;return length(vec2(length(p.xy)-a,p.z))-r;}
float ch(vec3 p,float n){vec3 a=p,b=p.zyx;a.y-=.2*clamp(round(p.y/.2),-n,n);b.y-=.1+.2*clamp(round((p.y-.1)/.2),-n,n-1.);return min(lk(a,.04,.05,.02),lk(b,.04,.05,.02));}
float rope(vec3 p,vec3 a,vec3 b,float r){vec3 c=normalize(b-a);float t=dot(p-a,c);return (cap(p,a,b,r)+r*.14*sin(t*5./r*.55+atan(p.z+p.x*.3,p.x-p.y*.5)*2.))*.8;}
float gear(vec3 p,float a,float h,float n){vec2 q=po(p.xy,n);float d=length(p.xy)-a*.84;d=min(d,bx2(q-vec2(a*.88,0),vec2(a*.13,a*1.35/n)));d=max(d,a*.27-length(p.xy));return ex(d,p.z,h)-.012;}
float anc(vec2 p){p.x=abs(p.x);float d=abs(length(p-vec2(0,.62))-.13)-.05;d=min(d,sg(p,vec2(0,.5),vec2(0,-.6))-.07);d=min(d,sg(p,vec2(0,.32),vec2(.33,.32))-.06);vec2 q=p-vec2(0,-.08);float a=atan(q.x,-q.y);d=min(d,a<1.25?abs(length(q)-.55)-.07:length(q-.55*vec2(sin(1.25),-cos(1.25)))-.07);
 vec2 f=(p-vec2(.55,-.18));f*=ro(-.35);d=min(d,max(max(-f.y-.12,f.y*.6+abs(f.x)*1.1-.12),-1.));return d;}
float whe(vec2 p){vec2 q=po(p,8.);float d=abs(length(p)-.52)-.075;d=min(d,sg(q,vec2(.1,0),vec2(.88,0))-.045);d=min(d,length(q-vec2(.84,0))-.075);return min(d,length(p)-.17);}
float fis(vec2 p){vec2 q=p;q.y=abs(q.y);float r=.62;float d=length(q+vec2(-.12,.38))-.72;vec2 t=p-vec2(-.62,0);t.y=abs(t.y);d=min(d,max(max(-t.x-.22,t.x-.2),t.y-.1+t.x*1.1));return d;}
float sta(vec2 p,float n,float a,float b){vec2 q=po(p,n);q.y=abs(q.y);float g=PI/n;vec2 v=vec2(cos(g),sin(g))*b,u=vec2(a,0);vec2 e=v-u;return dot(q-u,normalize(vec2(e.y,-e.x)));}
float mag(vec2 p){vec2 q=p-vec2(0,.12);float d=q.y>0.?abs(length(q)-.44)-.17:bx2(vec2(abs(q.x)-.44,q.y+.35),vec2(.17,.36));return d;}
float skl(vec2 p){p.x=abs(p.x);float d=length(p-vec2(0,.14))-.5;d=min(d,bx2(p-vec2(0,-.42),vec2(.26,.18))-.04);d=max(d,.15-length(p-vec2(.21,.08)));d=max(d,-(sg(p,vec2(0,-.16),vec2(0,-.24))-.05));d=max(d,-bx2(p-vec2(.1,-.5),vec2(.022,.13)));return d;}
float crn(vec2 p){float d=bx2(p-vec2(0,-.4),vec2(.52,.09));p.x=abs(p.x);float z=-.28+max(.62-abs(p.x)*3.2,.55-abs(p.x-.48)*3.);d=min(d,max(max(p.x-.52,-.3-p.y),(p.y-z)*.33));d=min(d,length(p-vec2(0,.42))-.09);return min(d,length(p-vec2(.48,.36))-.09);}
float bol(vec2 p){return min(sg(p,vec2(.12,.5),vec2(-.12,.04)),min(sg(p,vec2(-.12,.04),vec2(.12,.06)),sg(p,vec2(.12,.06),vec2(-.1,-.5))));}
// coin facing z: recessed field, reeded edge, raised emblem
void coin(vec3 p,float r,float m,float e,float me){float a=atan(p.y,p.x);float l=length(p.xy)+.006*cos(a*60.)*step(.5,1.);float d=ex(l-r,p.z,.09)-.02;d=max(d,-ex(length(p.xy)-r*.83,p.z-.16,.09));A(d*.9,m);vec2 q=po(p.xy,28.);A(sp(vec3(q-vec2(r*.75,0),p.z-.07),.02),m);A(ex(e,p.z-.07,.055)-.016,me);}
void cn(vec3 p,float r){float d=cy(p,r,.055,.015);d=max(d,-cy(p-vec3(0,.07,0),r*.78,.035,.005));d+=.004*cos(atan(p.z,p.x)*36.)*step(r*.9,length(p.xz));A(d*.9,1.);A(cy(p-vec3(0,.02,0),r*.3,.035,.01),1.);}
void pile(vec3 p,float n,float r){for(float i=0.;i<n;i++){float a=i*2.4,q=sqrt(i/n)*r;vec3 c=p-vec3(cos(a)*q,.12-.35*q*q/r,sin(a)*q);c.xy*=ro(.5*sin(i*3.));c.yz*=ro(.5*cos(i*5.));cn(c,.2);}}
float hull(vec3 p,float L,float W,float H){float t=clamp(p.x/L,-1.3,1.3),y=p.y-.35*H*t*t,v=clamp((y+H)/H,0.,1.);float w=W*(1.-pow(abs(t)/(.76+.24*v),2.8))*sqrt(v+.03);return max(max(abs(p.z)-w,y),-y-H)*.5;}
void boat(vec3 p,float L,float W,float H,float m){float h=hull(p,L,W,H);float in_=hull(p-vec3(0,.12,0),L*.93,W*.86,H);A(max(h,-in_),m);vec3 q=p;q.y-=.35*H*pow(clamp(p.x/L,-1.,1.),2.);A(max(max(h-.025,-in_-.005),abs(q.y)-.05)*.8,1.);}
void rivz(vec3 p,float a,float n,float r){vec2 q=po(p.xy,n);A(sp(vec3(q-vec2(a,0),p.z),r),1.);}
void rivy(vec3 p,float a,float n,float r){vec2 q=po(p.xz,n);A(sp(vec3(q.x-a,p.y,q.y),r),1.);}
void port(vec3 p,float a){A(tz(p,a,a*.2),1.);A(cz(p,a,.02,.01),7.);rivz(p-vec3(0,0,a*.16),a,8.,a*.1);}
void junk(vec3 p){vec3 q=p-vec3(-.28,.12,.1);q.xz*=ro(.4);q.xy*=ro(.3);A(gear(q,.34,.05,9.),3.);q=p-vec3(.26,.12,.16);q.xy*=ro(-.45);A(cy(q,.15,.24,.02),13.);A(ty(q-vec3(0,.23,0),.14,.022),13.);A(ty(q,.15,.014),13.);q=p-vec3(.02,.3,-.12);q.xy*=ro(.25);A(cap(q,vec3(0,-.3,0),vec3(0,.3,0),.055),2.);A(ex(max(length(q.xy-vec2(0,.36))-.16,-bx2(q.xy-vec2(0,.48),vec2(.06,.14))),q.z,.05)-.01,4.);q=p-vec3(.42,.05,-.1);A(sp(q,.2),3.);q=p-vec3(-.45,.0,-.15);A(box(q,vec3(.18),.03),2.);A(sp(p-vec3(0,-.22,0),.42),4.);}
void map0(vec3 p){`;
window.TAIL=`}
mat3 M; float mp(vec3 q){R=vec2(9.,0.);map0(M*q);return R.x;}
vec3 env(vec3 d){vec3 c=mix(vec3(.05,.06,.09),vec3(.42,.38,.34),smoothstep(-.5,.9,d.y));c+=vec3(2.3,1.9,1.4)*smoothstep(.72,.96,dot(d,normalize(vec3(-.55,.7,.5))));c+=vec3(.8,.62,.4)*smoothstep(.22,.0,abs(d.y-.2+d.x*.15))*.55;c+=vec3(.08,.3,.36)*pow(max(dot(d,normalize(vec3(.95,-.2,.1))),0.),4.);return c;}
float bump(vec3 o,float m){float v=0.;
 if(m==5.)v=fb(o*vec3(3,26,26))*.012-.03*smoothstep(.018,.0,abs(mod(o.y,.13)-.065));
 else if(m==8.)v=(sin(o.x*90.)*sin(o.y*90.))*.0014+fb(o*7.)*.02;
 else if(m!=7.&&m!=16.&&m!=10.&&m!=11.)v=fb(o*(m==17.?vec3(9,5,30):vec3(m==9.?22.:m==3.?15.:13.)))*(m==17.?.012:m==3.?.028:.008);
 return v;}
vec4 shade(vec3 p,vec3 rd,float m){vec3 o=M*p,n=vec3(0),n0=n;float ao=1.,s=1.,cv=0.,cav=0.;
 // one loop, one distance call site: old drivers drop shaders with many inlined copies
 for(int i=0;i<11;i++){vec3 e=.5773*(2.*vec3((((i+3)>>1)&1),((i>>1)&1),(i&1))-1.);int k=i-3;float h=.035*float(k*k)*.5+.01;
  vec3 w=i<4?e*.0025:i<9?n0*h:i==9?-n0*.03:n0*.07;float v=mp(p+w);
  if(i<4){n+=e*v;if(i==3)n0=normalize(n);}else if(i<9){ao-=(h-v)*s*1.1;s*=.62;}else if(i==9)cv=clamp((.03+v)*26.,0.,1.);else cav=clamp(1.-v/.066,0.,1.);}
 ao=clamp(ao,.12,1.);n=n0;float b0=bump(o,m);vec3 g=vec3(bump(M*(p+vec3(.004,0,0)),m),bump(M*(p+vec3(0,.004,0)),m),bump(M*(p+vec3(0,0,.004)),m))-b0;g/=.004;n=normalize(n-(g-n*dot(g,n))*.9);
 vec3 L=normalize(vec3(-.5,.75,.6));float sh=1.,t=.03;for(int i=0;i<28;i++){float h=mp(p+L*t);sh=min(sh,9.*h/t);t+=clamp(h,.02,.15);if(h<.001)break;}sh=clamp(sh,0.,1.);
 float f1=fb(o*4.5+2.),f2=fb(o*12.),met=1.,ro_=.2;vec3 a=vec3(1.,.62,.2);
 if(m==1.){a=mix(vec3(1.,.6,.25),vec3(.6,.29,.1),smoothstep(.5,.75,f1));a=mix(a,vec3(.22,.12,.05),(1.-ao)*.7);}
 if(m==2.){a=mix(vec3(.98,.43,.2),vec3(.5,.17,.08),smoothstep(.4,.7,f1));a=mix(a,vec3(.2,.55,.5),smoothstep(.56,.72,f2)*.55);}
 if(m==3.){a=mix(vec3(.55,.2,.08),vec3(.26,.1,.06),smoothstep(.35,.65,f2));a=mix(a,vec3(.75,.36,.12),smoothstep(.55,.75,f1));met=.35;ro_=.6;}
 if(m==4.){a=mix(vec3(.3,.33,.38),vec3(.17,.17,.2),f2);a=mix(a,vec3(.4,.2,.1),smoothstep(.58,.75,f1)*.7);}
 if(m==13.){a=mix(vec3(.78,.8,.82),vec3(.45,.47,.5),f1);a=mix(a,vec3(.45,.22,.1),smoothstep(.6,.72,f2)*.6);}
 if(m==5.||m==17.){a=mix(vec3(.62,.27,.11),vec3(.27,.1,.05),fb(m==5.?o*vec3(3,24,24):o*vec3(12,5,30)));met=0.;}
 if(m==6.){a=mix(vec3(.05,.33,.36),vec3(.02,.17,.22),f1);a=mix(a,vec3(.6,.3,.12),smoothstep(.62,.72,f2)*.8);met=.15;}
 if(m==12.){a=mix(vec3(.72,.09,.05),vec3(.4,.04,.04),f1);a=mix(a,vec3(.35,.2,.14),smoothstep(.62,.72,f2)*.8);met=.12;}
 if(m==8.){a=mix(vec3(.86,.68,.42),vec3(.58,.4,.22),f1);met=0.;ro_=.8;}
 if(m==15.){a=mix(vec3(.96,.86,.66),vec3(.75,.58,.36),smoothstep(.4,.75,f1));met=0.;ro_=.6;}
 if(m==9.){a=mix(vec3(.42,.19,.09),vec3(.2,.08,.045),f1);met=0.;ro_=.45;}
 if(m==14.){a=vec3(.06,.065,.075);met=0.;ro_=.4;}
 if(m==18.){a=mix(vec3(.12,.45,.46),vec3(.05,.22,.3),f1);met=0.;ro_=.3;}
 if(m==19.){a=mix(vec3(.9,.42,.36),vec3(.6,.2,.24),f1);met=0.;ro_=.3;}
 if(m==20.){a=vec3(1.,.9,.88);met=0.;ro_=.12;}
 if(m==10.)return vec4(mix(vec3(.0,.45,.75),vec3(.35,1.,1.),pow(max(n.z,0.),2.)),1.);
 if(m==11.)return vec4(mix(vec3(.9,.2,.0),vec3(1.,.62,.13),pow(max(n.z,0.),1.5)),1.);
 a=pow(a,vec3(1.5))*mix(1.,.3,cav)*mix(.72,1.1,f1);
 float dif=max(dot(n,L),0.)*sh,fr=pow(1.-max(dot(n,-rd),0.),4.);vec3 r=reflect(rd,n);
 vec3 H=normalize(L-rd);float spc=pow(max(dot(n,H),0.),mix(90.,8.,ro_))*sh;vec3 amb=mix(vec3(.1,.13,.17),vec3(.5,.45,.4),n.y*.5+.5);
 if(m==7.){vec3 c=mix(vec3(.01,.07,.09),vec3(.03,.42,.42),smoothstep(.35,.75,f1+.25*n.y));c+=vec3(.3,1.,.9)*smoothstep(.7,.8,no(o*24.))*.5;return vec4(c*(.5+ao*.6)+env(r)*(.12+.5*fr)+spc*.7,1.);}
 if(m==16.){vec3 c=vec3(.1,.35,.36)*.5+env(r)*(.35+fr)+spc;return vec4(c,clamp(.2+fr*1.1+spc+dot(env(r),vec3(.12)),0.,1.));}
 vec3 dc=a*(dif*vec3(1.75,1.5,1.2)+amb*ao)*(1.-met*.62);vec3 mc=a*env(r)*1.55*mix(.35,1.,ao)*mix(.45,1.,sh)*met;
 vec3 c=dc+mc+spc*mix(vec3(.3),a*1.6,met)*(1.-ro_*.6);
 float edge=smoothstep(.12,.6,cv)*(m<6.5||m==12.||m==13.?1.:.35);c+=a*edge*.75*ao;c+=vec3(.1,.5,.55)*pow(1.-max(n.z,0.),3.)*max(n.x*.8-n.y*.3,0.)*.7*ao;
 return vec4(c,1.);}
float go(vec3 o,vec3 d,float t){for(int i=0;i<170;i++){float h=mp(o+d*t);if(h<.0008)return t;t+=h*.8;if(t>8.)break;}return -1.;}
void main(){vec2 u=(gl_FragCoord.xy/N*2.-1.)*1.75;float a=yp.x,b=-yp.y;mat3 Y=mat3(cos(a),0,-sin(a),0,1,0,sin(a),0,cos(a)),X=mat3(1,0,0,0,cos(b),sin(b),0,-sin(b),cos(b));M=Y*X;
 vec3 o=vec3(u,4.),d=vec3(0,0,-1);float t=0.;vec4 c=vec4(0);float m=0.;
 for(int k=0;k<2;k++){t=go(o,d,t);if(t<0.)break;float mm=R.y;vec4 e=shade(o+d*t,d,mm);if(k==0){c=e;m=mm;if(m!=16.)break;G=true;}else c=vec4(mix(e.rgb,c.rgb,c.a*.75),1.);}
 if(c.a<=0.){O=vec4(0);return;}
 vec3 x=c.rgb*(m==10.||m==11.?.62:.8);x=x*(2.51*x+.03)/(x*(2.43*x+.59)+.14);x=pow(clamp(x,0.,1.),vec3(1./1.75));float l=dot(x,vec3(.3,.59,.11));x=clamp(mix(vec3(l),x,.93),0.,1.);O=vec4(x*c.a,c.a);}`;
