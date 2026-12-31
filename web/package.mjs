// Run after Godot's Web export. Build both a self-contained file:// copy and
// a static host directory. Keep game-specific overrides local to this build.
import {readFileSync,writeFileSync,statSync,mkdirSync,existsSync} from "node:fs";
import {gzipSync,brotliCompressSync,brotliDecompressSync,constants} from "node:zlib";
import {createHash} from "node:crypto";
import {fileURLToPath} from "node:url";
import {join} from "node:path";
const project=fileURLToPath(new URL("../",import.meta.url));
const out=join(project,"dist");
const dir=join(out,"web");
const load=name=>readFileSync(join(dir,name));
let html=load("index.html").toString();
let runtime=load("index.js").toString();
const assets=["index.wasm","index.pck","index.audio.worklet.js","index.audio.position.worklet.js"];
const licenses=readFileSync(join(project,"docs","licenses","Godot-LICENSE.txt"),"utf8")+"\n\nIsland SC, a subset of Noto Sans SC Bold\n"+readFileSync(join(project,"assets","fonts","License.txt"),"utf8");
writeFileSync(join(dir,"licenses.txt"),licenses);
const embedded={};
for(const name of [...assets,"index.html","index.js","licenses.txt"]){
    const compressed=gzipSync(load(name),{level:9});
    writeFileSync(join(dir,name+".gz"),compressed);
    if(assets.includes(name)) embedded[name]=compressed.toString("base64");
}
// The template locates its two AudioWorklet modules by file name. file://
// pages have opaque origins, so use inline module URLs. Skip the runtime
// service worker lookup on file:// where the browser rejects registration.
runtime=runtime.replace('if("serviceWorker"in navigator){try{const cb=', 'if(location.protocol!=="file:"&&"serviceWorker"in navigator){try{const cb=');
for(const suffix of ["audio.worklet.js","audio.position.worklet.js"]){
    const from="return `\${loadPath}."+suffix+"`;";
    if (!runtime.includes(from)) throw Error("Unexpected audio worklet path in template");
    runtime=runtime.replace(from,'return worklets["index.'+suffix+'"];');
}
const tag='<script src="index.js"></script>';
if(!html.includes(tag) || runtime.includes("</script>"))throw Error("Unexpected Web export template");
const code=`<script type="text/plain" id="licenses">${licenses.replaceAll('<','&lt;')}</script>
<script>
const packed=${JSON.stringify(embedded)};
const worklets={};
function unpack(name) {
 const bytes=Uint8Array.fromBase64?Uint8Array.fromBase64(packed[name]):Uint8Array.from(atob(packed[name]),c=>c.charCodeAt(0));
 const stream=new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"));
 return new Response(stream,{headers:{"Content-Type":name.endsWith(".wasm")?"application/wasm":"application/octet-stream"}});
}
async function prepareAudio(){
 for(const name of Object.keys(packed).filter(x=>x.endsWith(".js"))){
  worklets[name]="data:text/javascript;base64,"+btoa(String.fromCharCode(...new Uint8Array(await unpack(name).arrayBuffer())));
 }
}
((fetch)=>{
${runtime}
})(async (name,init)=>Object.hasOwn(packed,name)?unpack(name):window.fetch(name,init));
</script>`;
html=html.replace(tag,()=>code).replace("const engine=new Engine(config);",
 'if(!window.DecompressionStream)throw "请更新浏览器或使用在线版";await prepareAudio();const engine=new Engine(config);');
const file=join(out,"疯狂 emoji 乱斗.html");
writeFileSync(file,html);
console.log(file,statSync(file).size,"bytes");

// Give each hosted build content-addressed assets. Updating the combat
// scripts should never invalidate a player's engine download.
const hash=bytes=>createHash('sha256').update(bytes).digest('hex').slice(0,16);
mkdirSync(join(dir,'assets'),{recursive:true});
const assetsByName={};
for(const name of ['index.wasm','index.pck','index.js']){
    let raw=load(name);
    if(name==='index.js'){
        const old='return fetch(file).then(function (response)';
        if(!raw.includes(old))throw Error('Web preloader changed');
        raw=Buffer.from(raw.toString().replace(old,'return window.islandAsset(file).then(function (response)'));
    }
    const url='assets/'+name.replace('index.','island-'+hash(raw)+'.');
    assetsByName[name]=url;
    const full=join(dir,url);
    writeFileSync(full,raw);
    writeFileSync(full+'.gz',name==='index.js'?gzipSync(raw,{level:9}):load(name+'.gz'));
    if(name==='index.wasm'){
        const cache=process.env.ISLAND_BROTLI_CACHE || full+'.br';
        let br=existsSync(cache)?readFileSync(cache):null;
        if(!br || !brotliDecompressSync(br).equals(raw)){
            br=brotliCompressSync(raw,{params:{[constants.BROTLI_PARAM_QUALITY]:11,[constants.BROTLI_PARAM_LGWIN]:24}});
        }
        writeFileSync(full+'.br',br);
        console.log('WASM Brotli',br.length,'bytes');
    }
}
// Start downloading while HTML and glue code are still being parsed. Use
// the same Response for streaming compilation; retries fetch a fresh body.
const early=`<script>
(()=>{
 const paths=${JSON.stringify(assetsByName)}, requests=new Map();
 window.islandAsset=file=>{
  if(!requests.has(file))return fetch(paths[file]||file);
  const response=requests.get(file);requests.delete(file);return response;
 };
 for(const file of ["index.wasm","index.pck"]){
  const first=fetch(paths[file],{priority:"high"});
  first.catch(()=>{});
  requests.set(file,first);
 }
})();
</script>`;
const online=load('index.html').toString().replace('<!-- asset-start -->',()=>early).replace(tag,'<script src="'+assetsByName['index.js']+'"></script>');
writeFileSync(join(dir,'index.html'),online);
writeFileSync(join(dir,'index.html.gz'),gzipSync(online));
console.log('Web resources',assetsByName);
