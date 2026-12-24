// Timeline in 30fps frames. Original character plates stay unmodified.
const {createCanvas,loadImage,GlobalFonts}=require('@napi-rs/canvas');
const fs=require('node:fs'),tmp=process.env.C03_TMP || '/tmp/dp-c03';
const dir='docs/characters/cinema-v1/production/zheng-haonan';
const W=960,H=432,cv=createCanvas(W,H),g=cv.getContext('2d');
for(const [file,name] of [['MaShanZheng-Regular.ttf','Brush'],['NotoSansSC-Bold.otf','Han'],['Anton-Regular.ttf','Cond']])
 GlobalFonts.registerFromPath('client-godot/assets/fonts/'+file,name);
const fill=(col,x=0,y=0,w=W,h=H)=>{g.fillStyle=col;g.fillRect(x,y,w,h)};
const grad=(x,y,u,v,stops)=>{let a=g.createLinearGradient(x,y,u,v);for(let [f,c] of stops)a.addColorStop(f,c);return a};
const label=(t,f,c,x,y)=>{g.font=f;g.fillStyle=c;g.textAlign='center';g.fillText(t,x,y)};
let seed=101;
const rand=()=>((seed=seed*16807%2147483647)/2147483647);
const motes=Array.from({length:110},()=>[rand()*1160,rand()*600,rand()*2.9,rand()]);
const num=i=>String(i).padStart(4,'0');
(async()=>{
const face=await loadImage(dir+'/frames/C03.png'),push=await loadImage(dir+'/frames/T11.png');
for(let i=0;i<54;i++){
 fill('#060f0e');
 if(i<11){
  let z=2.19+.023*i;
  g.drawImage(face,480-320*z,192-211*z,607*z,607*z);
 }else if(i<18){
  let z=1.59+.046*(i-11);
  g.drawImage(push,480-303*z,426-582*z,607*z,607*z);
 }else if(i<34){
  g.drawImage(await loadImage(tmp+'/chip'+num(i-18)+'.png'),0,0);
  fill('#0e07022c');
 }else{
  let t=i-34,z=1.07+t*.003;
  g.drawImage(face,261-323*z,163-212*z,607*z,607*z);
  fill(grad(348,0,583,0,[[0,'#060f0e00'],[.85,'#060f0e'],[1,'#060f0e']]));
  fill(grad(540,0,960,432,[[0,'#00000000'],[1,'#74331145']]));
  g.save();g.translate(701+49*Math.exp(-t*.55),204);g.rotate(-.083);
  let u=(t-2)/18;
  let foil=grad(-183,-100,178,122,[[0,'#ae6321'],[.23,'#ffe196'],[.47,'#fffae0'],[.68,'#edb552'],[1,'#fff1c1']]);
  label('全押','195px Brush',foil,0,53);
  g.restore();
  label('A L L   I N','35px Cond','#efc17a',703,84);
  for(let x of [541,784])fill('#d1a462',x,69,81,1.5);
  label('郑 浩 南','bold 34px Han','#fff3ce',608,355);
  fill('#981f11',699,316,174,49);
  label('侠 肝 义 胆','28px Han','#fff1d2',786,350);
 }
 let v=g.createRadialGradient(453,201,101,453,201,566);
 v.addColorStop(0,'#00000000');v.addColorStop(1,'#0307029f');fill(v);
 for(let [x,y,r,a] of motes){
  g.save();g.translate((x+i*r*1.6)%1160-100,(y+600-i*r*1.6)%600-80);
  g.rotate(-.65);g.globalAlpha=a*(i>=34?.86:.33);fill('#ffbd61',0,0,r*(i>=34?3:1.55),r*.69);g.restore()
 }
 if(i===18||i===34||i===35)fill(i===34?'#ffd18b67':'#ffb45720');
 for(let y of [0,H-3])fill(grad(0,0,W,0,[[0,'#73401d'],[.35,'#ffd989'],[1,'#98622a']]),0,y,W,3);
 fs.writeFileSync(tmp+'/frame'+num(i)+'.png',cv.toBuffer('image/png'));
}
})();
