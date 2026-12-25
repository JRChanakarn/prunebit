import {create} from './scene.js';import {D} from './data.js';
history.scrollRestoration='manual';const $=s=>document.querySelector(s),$$=s=>[...document.querySelectorAll(s)];
const size=m=>m>=1000?(m/1000).toFixed(1)+' GB':m+' MB',sum=a=>a.reduce((n,t)=>n+t.mb,0),q=new URLSearchParams(location.search);
let G;try{G=create($('#c'),D,{sign:['ตัดแค่','กิ่งแห้ง'],signY:[470,960],signFont:'400 400px Chonburi',focus:{dry:3,yel:9,grn:10},onframe:follow})}catch(e){console.error(e);document.body.classList.add('no3d')}
window.G=G;G?.ready.then(()=>{document.body.classList.add('ready');window.__ready=performance.now()});let hov=null;const tag=$('#tag'),WORD={dry:'คลิกเพื่อตัด',yel:'ดูให้แน่ใจก่อน',grn:'เก็บไว้ ยังมีงานอยู่'};
function follow(){if(!hov||!G)return;const[x,y]=G.screen(hov,1.05);tag.style.transform=`translate(${Math.max(150,Math.min(innerWidth-150,x))}px,${Math.max(tag.offsetHeight+16,y)}px) translate(-50%,-100%)`}
function hover(t){if(t==hov)return;hov=t;document.body.classList.toggle('snip',t?.d.kind=='dry');document.body.classList.toggle('look',!!t&&t.d.kind!='dry');tag.hidden=!t;if(!t)return;tag.dataset.k=t.d.kind;tag.querySelector('b').textContent=t.d.title;tag.querySelector('span').textContent=`${t.d.repo}, ${size(t.d.mb)}`;tag.querySelector('p').textContent=t.d.why;tag.querySelector('i').textContent=WORD[t.d.kind];G.nudge(t);follow()}
const free=e=>!e.target.closest?.('a,button,.solid,.card');
if(G){addEventListener('pointermove',e=>{if(e.pointerType=='touch')return;G.pointer(e.clientX/innerWidth*2-1,e.clientY/innerHeight*2-1);hover(free(e)?G.pick(e.clientX,e.clientY):null)});
 addEventListener('click',e=>{if(!free(e))return;const t=G.pick(e.clientX,e.clientY);if(!t)return hover(null);if(t.d.kind=='dry')cut(t);else{hover(t);G.nudge(t)}})}
function cut(t){hover(null);G.cut(t);score()}
const dry=()=>G.twigs.filter(t=>t.d.kind=='dry');
function all(){dry().filter(t=>!t.cut).forEach((t,i)=>setTimeout(()=>cut(t),i*110))}
let shown=0,want=0,r=0;function score(){const d=dry().filter(t=>t.cut);want=sum(d.map(t=>t.d));$$('.count').forEach(e=>e.textContent=d.length?`ตัดแล้ว ${d.length} จาก ${dry().length} กิ่ง`:`มีกิ่งแห้ง ${dry().length} กิ่ง`);const done=d.length==dry().length;$$('.cutall').forEach(b=>{b.textContent=done?'เริ่มใหม่':'ตัดกิ่งแห้งทั้งหมด'});cancelAnimationFrame(r);(function n(){shown+=(want-shown)*.16;if(Math.abs(want-shown)<4)shown=want;$$('.gb').forEach(e=>e.textContent=(shown/1000).toFixed(1)+' GB');if(shown!=want)r=requestAnimationFrame(n)})()}
$$('.cutall').forEach(b=>b.onclick=()=>{if(dry().every(t=>t.cut)){G.reset();score()}else all()});
const steps=$$('.step');let auto=false;function scroll(){if(!G)return;const m=scrollY+innerHeight/2,c=steps.map(s=>s.offsetTop+s.offsetHeight/2);let p=0;for(let i=0;i<c.length-1;i++)if(m>c[i])p=i+Math.min(1,(m-c[i])/(c[i+1]-c[i]));G.set(p);if(p>3.75&&!auto){auto=true;setTimeout(all,250)}if(p<.2)auto=dry().every(t=>t.cut);hover(null)}
addEventListener('scroll',scroll,{passive:true});addEventListener('resize',scroll);scroll();if(G)score();
