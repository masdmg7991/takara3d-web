"use strict";
const assert=require("node:assert/strict"),fs=require("node:fs"),path=require("node:path"),os=require("node:os"),{pathToFileURL}=require("node:url");
const {chromium}=require(process.env.TAKARA_PLAYWRIGHT_MODULE||"playwright");
const root=path.join(__dirname,".."),hours=()=>Array(24).fill(0);
const dates=Array.from({length:30},(_,i)=>new Date(Date.UTC(2026,10,22+i)).toISOString().slice(0,10));
const snapshot={total:4,web:0,stores:4,started:"2026-11-19",trendStarted:"2026-11-19",today:dates.at(-1),days:dates.map(date=>({date,web:0,stores:0,webHours:hours(),storeHours:hours()})),byStore:[{name:"multiprint",visits:4,days:Array(30).fill(0),hours:dates.map(hours)}],byPage:["home","products","contact","order","qr"].map(page=>({page,visits:0}))};
const stores=[{store_slug:"multiprint",display_name:"MultiPrint"},{store_slug:"new-store",display_name:"New"}];
(async()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),"takara-counter-test-"));
 const file=path.join(dir,"analytics.html");
 fs.writeFileSync(file,fs.readFileSync(path.join(root,"apps-script/takara-pedidos-web/StoreAnalyticsUi.html"),"utf8").replaceAll("<?= adminBaseUrl ?>","https://example.invalid/admin"));
 const browser=await chromium.launch({headless:true,executablePath:process.env.TAKARA_CHROME_PATH||undefined});
 try{
 for(const delay of [0,150]){
  const page=await browser.newPage({acceptDownloads:true,viewport:{width:delay?390:1300,height:850}});
  const requests=[],errors=[];
  page.on("pageerror",e=>errors.push(e.message));
  await page.route("**/*",route=>{if(route.request().url().startsWith("file:"))return route.continue();requests.push(route.request().url());return route.abort()});
  await page.addInitScript(({snapshot,stores,delay})=>{
    window.counterCalls=0;window.counterFail=false;
    const run=()=>({withSuccessHandler(fn){this.success=fn;return this},withFailureHandler(fn){this.failure=fn;return this},
      getStoreAdminUiBootstrap(){setTimeout(()=>this.success({version:"TAKARA_STORE_ADMIN_UI_V1",stores}),delay)},
      getStoreAdminUiCounterSnapshot(){const n=++window.counterCalls,fail=window.counterFail;setTimeout(()=>fail?this.failure(Error("mock")):this.success(n===1?snapshot:{...snapshot,total:5,stores:5,byStore:[{name:"new-store",visits:1,days:Array(30).fill(0),hours:snapshot.days.map(()=>Array(24).fill(0))},...snapshot.byStore]}),20)}
    });
    window.google={script:{get run(){return run()}}};
  },{snapshot,stores,delay});
  await page.goto(pathToFileURL(file).href);
  await page.locator("#store-list .row-name",{hasText:"new-store"}).waitFor();
  assert.match(await page.locator("#store-list").innerText(),/new-store\s+0/);
  assert.equal(await page.locator("#total").innerText(),"4");
  await page.locator("#trend-channel").selectOption("store:new-store");
  assert.match(await page.locator("#day-summary").innerText(),/new-store/);
  const downloading=page.waitForEvent("download");await page.locator("#export").click();const download=await downloading;
  assert.match(fs.readFileSync(await download.path(),"utf8"),/"Tienda";"new-store";"0"/);
  await page.locator("#refresh").click();await page.waitForFunction(()=>document.querySelector("#total").textContent==="5");
  assert.equal(await page.locator("#trend-channel").inputValue(),"store:new-store");
  await page.evaluate(()=>window.counterFail=true);await page.locator("#refresh").click();await page.waitForFunction(()=>document.querySelector("#status").textContent.includes("No se pudo"));
  assert.equal(await page.locator("#total").innerText(),"5");
  assert.equal(await page.evaluate(()=>window.counterCalls),3);
  assert.deepEqual(errors,[]);assert.ok(!requests.some(u=>u.includes("script.google.com")),"no counter request from browser");
  await page.close();
 }
 console.log("TAKARA_COUNTER_ADMIN_BROWSER_OK: desktop/mobile, zero stores, CSV, refresh, preserved data on failure, no direct counter request");
 }finally{await browser.close();fs.rmSync(dir,{recursive:true,force:true})}
})().catch(e=>{console.error(e);process.exitCode=1});
