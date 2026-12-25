// One page per language (English at the root, Thai in th/), sharing one script. Words live in text.json.
import {build} from 'esbuild';import fs from 'fs';import {createHash} from 'crypto';
const out='../docs/',text=JSON.parse(fs.readFileSync('text.json','utf8')),page=fs.readFileSync('page.html','utf8');
const js=(await build({entryPoints:['main.js'],bundle:true,minify:true,format:'iife',write:false,loader:{'.jpg':'dataurl'},logLevel:'warning'})).outputFiles[0].contents;
fs.mkdirSync(out+'th',{recursive:true});fs.writeFileSync(out+'app.js',js);fs.copyFileSync('icon.png',out+'icon.png');
const hash=createHash('sha256').update(js).digest('hex').slice(0,8);
for(const[lang,words]of Object.entries(text)){
  const html=page.replace(/\{\{(\w+)\}\}/g,(_,k)=>{const w=k=='hash'?hash:words[k];if(w===undefined)throw Error(`${lang}: no "${k}"`);return w});
  fs.writeFileSync(out+words.self+'index.html',html);
  for(const f of['app','og'])if(fs.existsSync(`${f}-${lang}.jpg`))fs.copyFileSync(`${f}-${lang}.jpg`,`${out}${words.self}${f}.jpg`);
}
console.log('app.js',(js.length/1e6).toFixed(1),'MB');
