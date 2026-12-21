// Read-only bridge to the independent aggregate counter.
const TAKARA_AUDIENCE_COUNTER_URL = 'https://script.google.com/macros/s/AKfycbyTSDnOIyoOu2totmDjnsQzWGRMmxvFq_SdRh_6WUD2vAyNkCYIw04kEAqo6rS_VRsXFQ/exec';
const TAKARA_AUDIENCE_READ_PROPERTY = 'TAKARA_VISITS_READ_KEY';

function getStoreAdminUiCounterSnapshot() {
  requireStoreAdminAccess_();
  const key = PropertiesService.getScriptProperties().getProperty(TAKARA_AUDIENCE_READ_PROPERTY);
  if (typeof key !== 'string' || !/^[a-f0-9]{64}$/.test(key))
    throw new Error('STORE_COUNTER_NOT_CONFIGURED');
  let response;
  try {
    response = UrlFetchApp.fetch(TAKARA_AUDIENCE_COUNTER_URL, {
      method: 'post', contentType: 'application/json',
      payload: JSON.stringify({action:'readSnapshot', key:key}),
      followRedirects: true, muteHttpExceptions: true
    });
    if (response.getResponseCode() !== 200) throw new Error('HTTP');
  } catch (_ignored) { throw new Error('STORE_COUNTER_UNAVAILABLE'); }
  try {
    const raw = response.getContentText();
    if (raw.length > 5000000) throw new Error('RESPONSE_TOO_LARGE');
    return validateStoreCounterSnapshot_(JSON.parse(raw));
  } catch (_ignored) { throw new Error('STORE_COUNTER_RESPONSE_INVALID'); }
}

function validateStoreCounterSnapshot_(data) {
  const valid = n => Number.isSafeInteger(n) && n >= 0;
  const date = s => typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s);
  const hours = a => Array.isArray(a) && a.length === 24 && a.every(valid);
  const sum = a => a.reduce((x,y)=>x+y,0);
  const fail = () => { throw new Error('INVALID_SNAPSHOT'); };
  if (!data || !valid(data.total) || !valid(data.web) || !valid(data.stores) ||
      data.total !== data.web + data.stores || !date(data.today) ||
      !(data.started === null || date(data.started)) ||
      !(data.trendStarted === null || date(data.trendStarted)) ||
      !Array.isArray(data.days) || data.days.length !== 30 ||
      !Array.isArray(data.byStore) || !Array.isArray(data.byPage)) fail();
  const end = Date.parse(data.today+'T12:00:00Z');
  if (!Number.isFinite(end)) fail();
  const days = data.days.map((d,i)=>{
    const expected = new Date(end-(29-i)*86400000).toISOString().slice(0,10);
    if (!d || d.date !== expected || !valid(d.web) || !valid(d.stores) ||
        !hours(d.webHours) || !hours(d.storeHours) ||
        d.web !== sum(d.webHours) || d.stores !== sum(d.storeHours)) fail();
    return {date:d.date,web:d.web,stores:d.stores,webHours:d.webHours,storeHours:d.storeHours};
  });
  const byStore = data.byStore.map(r=>{
    if (!r || typeof r.name !== 'string' || !/^[A-Za-z0-9_-]{1,67}$/.test(r.name) ||
        !valid(r.visits) || !Array.isArray(r.days) || r.days.length!==30 || !r.days.every(valid) ||
        !Array.isArray(r.hours) || r.hours.length!==30 || !r.hours.every(hours) ||
        r.days.some((n,i)=>n!==sum(r.hours[i]))) fail();
    return {name:r.name,visits:r.visits,days:r.days,hours:r.hours};
  });
  const allowed=['home','products','contact','order','qr'];
  const seen=new Set();
  const byPage = data.byPage.map(r=>{
    if (!r || !allowed.includes(r.page) || seen.has(r.page) || !valid(r.visits)) fail();
    seen.add(r.page); return {page:r.page,visits:r.visits};
  });
  if (seen.size!==allowed.length) fail();
  return {total:data.total,web:data.web,stores:data.stores,started:data.started,
    trendStarted:data.trendStarted,today:data.today,days:days,byStore:byStore,byPage:byPage};
}
