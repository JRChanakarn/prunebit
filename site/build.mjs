import {build} from 'esbuild';import fs from 'fs';
const r=await build({entryPoints:['main.js'],bundle:true,minify:true,format:'iife',write:false,loader:{'.jpg':'dataurl'},logLevel:'warning'});
const js=r.outputFiles[0].text.replaceAll('</script','<\\/script');fs.mkdirSync('../docs',{recursive:true});fs.writeFileSync('../docs/index.html',fs.readFileSync('page.html','utf8').replace('/*JS*/',()=>js));console.log('MB',(fs.statSync('../docs/index.html').size/1e6).toFixed(1));
for(const f of['app.jpg','icon.png','og.jpg'])if(fs.existsSync(f))fs.copyFileSync(f,'../docs/'+f);
