// Entrada visible de comprobacion, solo lectura y sin parametros.
function Verificar_Takara_PostHog() {
  return takaraAnalyticsOwnerPreflight();
}

/**
 * TAKARA_STORE_ANALYTICS_REPORT_V1 — lectura exclusivamente.
 * CANDIDATO LAB, no desplegado. Nunca enviar este fichero sin reconciliación.
 *
 * Configurar en Script Properties de Apps Script, SOLO al desplegar con permiso:
 *   TAKARA_POSTHOG_PROJECT_ID = 353595
 *   TAKARA_POSTHOG_READ_API_KEY = <token PERSONAL limitado a query:read>
 *
 * Toda petición verifica acceso OWNER antes de llamar PostHog.
 * Nunca expone credenciales ni identificadores de clientes en el JSON de salida.
 */
const TAKARA_STORE_ANALYTICS_REPORT_VERSION="TAKARA_STORE_ANALYTICS_REPORT_V1";
const TAKARA_POSTHOG_PROJECT_PROPERTY="TAKARA_POSTHOG_PROJECT_ID";
const TAKARA_POSTHOG_READ_PROPERTY="TAKARA_POSTHOG_READ_API_KEY";
const TAKARA_STORE_ANALYTICS_EVENT="takara_store_pageview_v1";

function takaraAnalyticsValidateRequest_(input) {
  const storeId = input && String(input.store_id || "");
  const days = input && Number(input.days);
  if (storeId !== "ALL" && !/^STO_[0-9]{6}$/.test(storeId)) {
    throw new Error("STORE_ANALYTICS_STORE_ID_INVALID");
  }
  if ([7,30,90].indexOf(days)<0) {
    throw new Error("STORE_ANALYTICS_PERIOD_INVALID");
  }
  return Object.freeze({store_id:storeId,days:days});
}

// Los días de negocio son días civiles de Madrid, no días UTC.
function takaraAnalyticsLocalDay_(date) {
  if (!(date instanceof Date) || Number.isNaN(date.getTime())) {
    throw new Error("STORE_ANALYTICS_CLOCK_INVALID");
  }
  return Utilities.formatDate(date, "Europe/Madrid", "yyyy-MM-dd");
}
function takaraAnalyticsShiftCivilDay_(day, offset) {
  if (typeof day!=="string" || !/^\d{4}-\d{2}-\d{2}$/.test(day) ||
      Number.isNaN(Date.parse(day+"T00:00:00Z")) ||
      new Date(day+"T00:00:00Z").toISOString().slice(0,10)!==day ||
      !Number.isInteger(offset)) {
    throw new Error("STORE_ANALYTICS_CIVIL_DATE_INVALID");
  }
  const civil = Date.parse(day+"T00:00:00Z") + offset * 86400000;
  return new Date(civil).toISOString().slice(0,10);
}

function takaraAnalyticsBuildSql_(refs, days, at) {
  if (!Array.isArray(refs) || refs.length>200 ||
      refs.some(function (code) {
        return !/^st_[A-Za-z0-9_-]{24,64}$/.test(code);
      }) || [7,30,90].indexOf(days)<0) {
    throw new Error("STORE_ANALYTICS_QUERY_FILTER_INVALID");
  }
  if (!refs.length) return "";
  const today=at===undefined ? takaraAnalyticsLocalDay_(new Date()) : at;
  const start=takaraAnalyticsShiftCivilDay_(today,1-days);
  const end=takaraAnalyticsShiftCivilDay_(today,1);
  const filters = refs.map(function (code) {
    return "'" + code + "'";
  }).join(",");
  return [
    "SELECT toDate(toTimeZone(timestamp, 'Europe/Madrid')) AS day, count() AS pageviews",
    "FROM events",
    "WHERE event = '"+TAKARA_STORE_ANALYTICS_EVENT+"'",
    "AND timestamp >= toDateTime('"+start+" 00:00:00', 'Europe/Madrid')",
    "AND timestamp < toDateTime('"+end+" 00:00:00', 'Europe/Madrid')",
    "AND properties.store_ref IN ("+filters+")",
    "GROUP BY day",
    "ORDER BY day",
  ].join("\n");
}

function takaraAnalyticsParseRows_(rows, days, at) {
  if (!Array.isArray(rows) || rows.length>days) {
    throw new Error("STORE_ANALYTICS_QUERY_RESPONSE_INVALID");
  }
  const today=at===undefined ? takaraAnalyticsLocalDay_(new Date()) : at;
  const start=Date.parse(takaraAnalyticsShiftCivilDay_(today,1-days)+"T00:00:00Z");
  const counts=Object.create(null);
  rows.forEach(function(row) {
    if (!Array.isArray(row)||row.length<2||
        typeof row[0]!=="string"||
        !/^\d{4}-\d{2}-\d{2}$/.test(row[0])||
        !Number.isSafeInteger(Number(row[1]))||
        Number(row[1])<0||Object.prototype.hasOwnProperty.call(counts,row[0])) {
      throw new Error("STORE_ANALYTICS_QUERY_ROW_INVALID");
    }
    counts[row[0]]=Number(row[1]);
  });
  let sum=0;
  const daily=[];
  for(let i=0;i<days;i+=1){
    const date=new Date(start+i*86400000).toISOString().slice(0,10);
    const count=Object.prototype.hasOwnProperty.call(counts,date)?counts[date]:0;
    sum+=count;
    daily.push({date:date,pageviews:count});
  }
  if(Object.keys(counts).some(function(date) {
    return date<daily[0].date || date>daily[daily.length-1].date;
  })) throw new Error("STORE_ANALYTICS_ROW_OUT_OF_RANGE");
  return Object.freeze({daily:daily,pageviews:sum});
}

/**
 * Entrada pública del puente Google Apps Script.
 * Depende de requireStoreAdminAccess_, listStoresAdmin_, PropertiesService,
 * UrlFetchApp. Ninguna escritura en Registry ni PostHog.
 */
function takaraAnalyticsRunPostHogQuery_(sql, settings) {
  if (typeof sql!=="string" || sql.length<20 || sql.length>12000 ||
      !settings || typeof settings.getProperty!=="function") {
    throw new Error("STORE_ANALYTICS_QUERY_INVALID");
  }
  const project=String(settings.getProperty(TAKARA_POSTHOG_PROJECT_PROPERTY)||"").trim();
  const secret=String(settings.getProperty(TAKARA_POSTHOG_READ_PROPERTY)||"").trim();
  if (!/^[0-9]{1,12}$/.test(project) || !secret || secret.length<20) {
    throw new Error("STORE_ANALYTICS_BACKEND_NOT_CONFIGURED");
  }
  const url="https://eu.posthog.com/api/projects/"+project+"/query/";
  let response;
  try {
    response=UrlFetchApp.fetch(url,{
      method:"post",contentType:"application/json",
      headers:{Authorization:"Bearer "+secret},
      payload:JSON.stringify({query:{kind:"HogQLQuery",query:sql}}),
      followRedirects:false,muteHttpExceptions:true
    });
  } catch(_error) {
    throw new Error("STORE_ANALYTICS_READ_UNAVAILABLE");
  }
  if (response.getResponseCode()!==200) {
    throw new Error("STORE_ANALYTICS_READ_UNAVAILABLE");
  }
  try {
    const parsed=JSON.parse(response.getContentText());
    if (!parsed || !Array.isArray(parsed.results)) {
      throw new Error("INVALID_ROWS");
    }
    return parsed.results;
  } catch(_error) {
    throw new Error("STORE_ANALYTICS_QUERY_RESPONSE_INVALID");
  }
}

function getStoreAdminUiAnalyticsReport(input) {
  requireStoreAdminAccess_(); // DENEGAR ANTES de inspeccionar datos o secretos.
  const request=takaraAnalyticsValidateRequest_(input);
  const stores=listStoresAdmin_();
  const selected=request.store_id==="ALL" ?
    stores : stores.filter(function(s){return s.store_id===request.store_id;});
  if(request.store_id!=="ALL" && selected.length!==1) {
    throw new Error("STORE_ANALYTICS_STORE_NOT_FOUND");
  }
  const refs=selected.map(function(s){return assertStorePublicCode_(s.store_public_code);});
  const now=new Date();
  const today=takaraAnalyticsLocalDay_(now);
  let rows=[];
  if(refs.length) {
    const settings=PropertiesService.getScriptProperties();
    if (settings.getProperty("TAKARA_ANALYTICS_STORE_LIVE_VERIFIED")!=="1") {
      throw new Error("STORE_ANALYTICS_CAPTURE_NOT_LIVE");
    }
    rows=takaraAnalyticsRunPostHogQuery_(
      takaraAnalyticsBuildSql_(refs,request.days,today),settings);
  }
  const parsed=takaraAnalyticsParseRows_(rows,request.days,today);
  return {
    version:TAKARA_STORE_ANALYTICS_REPORT_VERSION,
    status:"OK",
    source:"SERVER_AGGREGATE",
    consent_scope:"CONSENTED_PAGEVIEWS",
    store_id:request.store_id,
    days:request.days,
    generated_at:now.toISOString(),
    totals:{pageviews:parsed.pageviews,orders:null},
    daily:parsed.daily
  };
}


/**
 * TAKARA_SITE_ANALYTICS_REPORT_V1 · visita y CTA de web pública.
 * La lectura requiere OWNER, PostHog EU y prueba LIVE previa.
 * No cuenta QR físicos, visitantes únicos ni pedidos realizados.
 */
const TAKARA_SITE_ANALYTICS_REPORT_VERSION="TAKARA_SITE_ANALYTICS_REPORT_V1";
const TAKARA_SITE_PAGE_TYPES=Object.freeze(["home","products","contact","order","qr"]);
const TAKARA_SITE_CTA_IDS=Object.freeze(["start_order","view_products","open_contact"]);

function takaraAnalyticsSiteSql_(days, today) {
  if ([7,30,90].indexOf(days)<0) throw new Error("SITE_ANALYTICS_PERIOD_INVALID");
  const start=takaraAnalyticsShiftCivilDay_(today,1-days);
  const end=takaraAnalyticsShiftCivilDay_(today,1);
  return [
    "SELECT toDate(toTimeZone(timestamp, 'Europe/Madrid')) AS day,",
    "event, properties.page_type AS page_type, properties.cta_id AS cta_id, count() AS total",
    "FROM events",
    "WHERE event IN ('takara_site_pageview_v1', 'takara_site_cta_v1')",
    "AND timestamp >= toDateTime('"+start+" 00:00:00', 'Europe/Madrid')",
    "AND timestamp < toDateTime('"+end+" 00:00:00', 'Europe/Madrid')",
    "AND properties.entry_channel = 'site_public'",
    "GROUP BY day, event, page_type, cta_id",
    "ORDER BY day"
  ].join("\n");
}

function takaraAnalyticsParseSiteRows_(rows, days, today) {
  if (!Array.isArray(rows) || rows.length>days*24 || [7,30,90].indexOf(days)<0) {
    throw new Error("SITE_ANALYTICS_ROWS_INVALID");
  }
  const start=takaraAnalyticsShiftCivilDay_(today,1-days);
  const end=takaraAnalyticsShiftCivilDay_(today,1);
  const pages=Object.create(null), ctas=Object.create(null);
  const dailyCounts=Object.create(null);
  const seen=Object.create(null);
  TAKARA_SITE_PAGE_TYPES.forEach(function(k){pages[k]=0;});
  TAKARA_SITE_CTA_IDS.forEach(function(k){ctas[k]=0;});
  let totalPages=0,totalCtas=0;
  rows.forEach(function(row) {
    if (!Array.isArray(row) || row.length!==5 ||
        typeof row[0]!=="string" || !/^\d{4}-\d{2}-\d{2}$/.test(row[0]) ||
        row[0]<start || row[0]>=end ||
        !TAKARA_SITE_PAGE_TYPES.includes(row[2]) ||
        !Number.isSafeInteger(Number(row[4])) || Number(row[4])<0) {
      throw new Error("SITE_ANALYTICS_ROW_INVALID");
    }
    const day=row[0], event=row[1], page=row[2], action=row[3];
    if (event==="takara_site_pageview_v1") {
      if (action!==null && action!=="" && action!==undefined) {
        throw new Error("SITE_ANALYTICS_PAGEVIEW_ACTION_INVALID");
      }
    } else if (event==="takara_site_cta_v1") {
      if (!TAKARA_SITE_CTA_IDS.includes(action)) {
        throw new Error("SITE_ANALYTICS_ACTION_INVALID");
      }
    } else {
      throw new Error("SITE_ANALYTICS_EVENT_INVALID");
    }
    const key=day+"|"+event+"|"+page+"|"+(action||"");
    if (Object.prototype.hasOwnProperty.call(seen,key)) {
      throw new Error("SITE_ANALYTICS_DUPLICATE_ROW");
    }
    seen[key]=true;
    const count=Number(row[4]);
    if (event==="takara_site_pageview_v1") {
      pages[page]+=count;
      dailyCounts[day]=(dailyCounts[day]||0)+count;
      totalPages+=count;
    } else {
      ctas[action]+=count;
      totalCtas+=count;
    }
    if (!Number.isSafeInteger(totalPages)||!Number.isSafeInteger(totalCtas)) {
      throw new Error("SITE_ANALYTICS_TOTAL_OVERFLOW");
    }
  });
  const daily=[];
  for (let day=start;day<end;day=takaraAnalyticsShiftCivilDay_(day,1)) {
    daily.push({date:day,pageviews:dailyCounts[day]||0});
  }
  if (daily.length!==days ||
      daily.reduce(function(t,r){return t+r.pageviews;},0)!==totalPages) {
    throw new Error("SITE_ANALYTICS_TOTAL_MISMATCH");
  }
  return {
    totals:{pageviews:totalPages,cta_clicks:totalCtas},
    by_page_type:pages,
    by_cta:ctas,
    daily:daily
  };
}

function getStoreAdminUiSiteAnalyticsReport(input) {
  requireStoreAdminAccess_(); // No acceder a secretos ni consultas antes.
  const days=input && Number(input.days);
  if ([7,30,90].indexOf(days)<0) throw new Error("SITE_ANALYTICS_PERIOD_INVALID");
  const properties=PropertiesService.getScriptProperties();
  // Nunca mostrar un cero antes de demostrar el tracking del sitio publicado.
  if (properties.getProperty("TAKARA_ANALYTICS_SITE_LIVE_VERIFIED")!=="1") {
    throw new Error("SITE_ANALYTICS_CAPTURE_NOT_LIVE");
  }
  const now=new Date();
  const today=takaraAnalyticsLocalDay_(now);
  const rows=takaraAnalyticsRunPostHogQuery_(
    takaraAnalyticsSiteSql_(days,today),properties);
  const report=takaraAnalyticsParseSiteRows_(rows,days,today);
  return {
    version:TAKARA_SITE_ANALYTICS_REPORT_VERSION,
    status:"OK",
    source:"POSTHOG_EU",
    consent_scope:"CONSENTED_SITE_EVENTS",
    days:days,
    generated_at:now.toISOString(),
    totals:report.totals,
    by_page_type:report.by_page_type,
    by_cta:report.by_cta,
    daily:report.daily
  };
}

/**
 * Prueba manual de propietario para ejecutar UNA VEZ desde editor Apps Script
 * ANTES de cambiar el deployment público. Solo lectura y sin claves en logs.
 * Si Google necesita el scope script.external_request, solicita al propietario
 * autorización para esta ejecución desde el editor.
 */
function takaraAnalyticsOwnerPreflight() {
  requireStoreAdminAccess_(); // No secrets or network before owner check.
  const settings=PropertiesService.getScriptProperties();
  if (String(settings.getProperty(TAKARA_POSTHOG_PROJECT_PROPERTY)||"").trim()!=="353595") {
    throw new Error("TAKARA_ANALYTICS_PREFLIGHT_PROJECT_MISMATCH");
  }
  const sql=[
    "SELECT event, count() AS total FROM events",
    "WHERE event IN ('takara_site_pageview_v1','takara_store_pageview_v1')",
    "AND timestamp >= now() - INTERVAL 14 DAY",
    "GROUP BY event"
  ].join("\n");
  const rows=takaraAnalyticsRunPostHogQuery_(sql,settings);
  if (!Array.isArray(rows) || rows.length!==2) {
    throw new Error("TAKARA_ANALYTICS_PREFLIGHT_EVENTS_NOT_FOUND");
  }
  const seen=Object.create(null);
  rows.forEach(function(row){
    if(!Array.isArray(row) || row.length!==2 ||
       ["takara_site_pageview_v1","takara_store_pageview_v1"].indexOf(row[0])<0 ||
       Object.prototype.hasOwnProperty.call(seen,row[0]) ||
       !Number.isSafeInteger(Number(row[1])) || Number(row[1])<1) {
      throw new Error("TAKARA_ANALYTICS_PREFLIGHT_RESPONSE_INVALID");
    }
    seen[row[0]]=true;
  });
  if (!seen.takara_site_pageview_v1 || !seen.takara_store_pageview_v1) {
    throw new Error("TAKARA_ANALYTICS_PREFLIGHT_EVENTS_NOT_FOUND");
  }
  console.log("TAKARA_ANALYTICS_PREFLIGHT_OK: OWNER, POSTHOG_EU, QUERY_READ, SITE_AND_STORE");
  return Object.freeze({status:"OK",project:"353595",
    site_events_verified:true,store_events_verified:true,read_only:true});
}
