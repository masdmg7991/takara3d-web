"use strict";
const assert=require("node:assert/strict"),fs=require("node:fs"),vm=require("node:vm"),path=require("node:path");
const root=path.join(__dirname,"..","apps-script"),counter=fs.readFileSync(path.join(root,"takara-audience-counter","Code.gs"),"utf8"),bridge=fs.readFileSync(path.join(root,"takara-pedidos-web","StoreAdminCounterRead.gs"),"utf8");
const key="a".repeat(64),wrong="b".repeat(64),values={TAKARA_VISITS_READ_KEY:key,TAKARA_VISITS_V1_TOTAL:"2",TAKARA_VISITS_V1_WEB:"1",TAKARA_VISITS_V1_TIENDAS:"1"};
let writes=0,locks=0,reads=0,fetches=0,owner=true,mode="ok";
const props={getProperty:k=>values[k]||null,getProperties:()=>{reads++;return {...values}},setProperties:o=>{writes++;Object.assign(values,o)},setProperty:(k,v)=>{writes++;values[k]=v},deleteProperty:k=>{writes++;delete values[k]}};
class FixedDate extends Date{constructor(...a){super(...(a.length?a:["2026-12-21T18:15:00Z"]))}static now(){return Date.parse("2026-12-21T18:15:00Z")}}
const formatDate=(d,tz,pattern)=>{const p=Object.fromEntries(new Intl.DateTimeFormat("en-GB",{timeZone:tz,year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",hourCycle:"h23"}).formatToParts(d).map(p=>[p.type,p.value]));return pattern==="HH"?p.hour:p.year+"-"+p.month+"-"+p.day};
const output=text=>({text,setMimeType(m){this.mime=m;return this}});
const c=vm.createContext({Date:FixedDate,Utilities:{formatDate},PropertiesService:{getScriptProperties:()=>props},LockService:{getScriptLock:()=>({tryLock:()=>{locks++;return true},releaseLock(){}})},ContentService:{createTextOutput:output,MimeType:{JSON:"json"}}});vm.runInContext(counter,c);
const post=data=>c.doPost({postData:{contents:JSON.stringify(data)}}).text;
assert.equal(c.doGet({parameter:{key,callback:"TAKARA_VISITS_CALLBACK_V1"}}).text,"Takara visitas: activo");
assert.equal(post({action:"readSnapshot",key:wrong}),"denied");assert.equal(reads,0);assert.equal(writes,0);
assert.equal(post({action:"readSnapshot",key,extra:true}),"denied");
delete values.TAKARA_VISITS_READ_KEY;assert.equal(post({action:"readSnapshot",key}),"denied");values.TAKARA_VISITS_READ_KEY=key;
assert.equal(post({kind:"web",page:"home"}),"ok");
assert.equal(post({kind:"store",store_ref:"st_abcdefghijklmnopqrstuvwx",store_slug:"multiprint"}),"ok");
assert.equal(values.TAKARA_VISITS_V1_TOTAL,"4");assert.equal(values.TAKARA_VISITS_V1_WEB,"2");assert.equal(values.TAKARA_VISITS_V1_TIENDAS,"2");assert.equal(locks,2);
const before=JSON.stringify(values),wc=writes;
const snapshot=JSON.parse(post({action:"readSnapshot",key}));assert.equal(snapshot.days.length,30);assert.equal(snapshot.days.at(-1).webHours[19],1);assert.equal(snapshot.byStore[0].hours.at(-1)[19],1);assert.equal(snapshot.total,4);assert.deepEqual(values,JSON.parse(before));assert.equal(writes,wc);
const main=vm.createContext({requireStoreAdminAccess_:()=>{if(!owner)throw Error("STORE_ADMIN_FORBIDDEN")},PropertiesService:{getScriptProperties:()=>({getProperty:()=>{if(!owner)throw Error("read before auth");return values.TAKARA_VISITS_READ_KEY}})},UrlFetchApp:{fetch:(url,opt)=>{fetches++;assert.equal(opt.method,"post");assert.ok(!url.includes(key));assert.equal(JSON.parse(opt.payload).key,key);if(mode==="network")throw Error("network "+key);if(mode==="bad")return {getResponseCode:()=>200,getContentText:()=>JSON.stringify({...snapshot,total:99})};if(mode==="http")return {getResponseCode:()=>403};return {getResponseCode:()=>200,getContentText:()=>post(JSON.parse(opt.payload))}}}});vm.runInContext(bridge,main);
owner=false;assert.throws(()=>main.getStoreAdminUiCounterSnapshot(),/STORE_ADMIN_FORBIDDEN/);assert.equal(fetches,0);owner=true;
delete values.TAKARA_VISITS_READ_KEY;assert.throws(()=>main.getStoreAdminUiCounterSnapshot(),/STORE_COUNTER_NOT_CONFIGURED/);assert.equal(fetches,0);values.TAKARA_VISITS_READ_KEY=key;
assert.deepEqual(JSON.parse(JSON.stringify(main.getStoreAdminUiCounterSnapshot())),snapshot);
for(const [m,err] of [["network","STORE_COUNTER_UNAVAILABLE"],["http","STORE_COUNTER_UNAVAILABLE"],["bad","STORE_COUNTER_RESPONSE_INVALID"]]){mode=m;assert.throws(()=>main.getStoreAdminUiCounterSnapshot(),e=>e.message===err&&!e.message.includes(key))}
assert.equal(writes,wc);assert.deepEqual(values,JSON.parse(before));
for (const mutate of [
  d=>{d.days[0].date=d.days[1].date},
  d=>{d.days[0].webHours[0]=-1},
  d=>{d.byStore[0].days[0]=1},
  d=>{d.byStore[0].name="<script>"},
  d=>{d.byPage[0].page=d.byPage[1].page},
  d=>{d.byPage.pop()}
]) {
  const malformed=JSON.parse(JSON.stringify(snapshot)); mutate(malformed);
  assert.throws(()=>main.validateStoreCounterSnapshot_(malformed),/INVALID_SNAPSHOT/);
}
const html=fs.readFileSync(path.join(root,"takara-pedidos-web","StoreAnalyticsUi.html"),"utf8");
assert.ok(!/const key=|TAKARA_VISITS_CALLBACK_V1|script\.src=|https:\/\/script\.google\.com\/macros/.test(html));assert.ok(html.includes(".getStoreAdminUiCounterSnapshot()"));
for(const match of html.matchAll(/<script>([\s\S]*?)<\/script>/g))new vm.Script(match[1]);
console.log("TAKARA_COUNTER_SECURE_OK: owner gate, missing/wrong key denial, POST read, no writes, totals, Madrid, failures and HTML");
