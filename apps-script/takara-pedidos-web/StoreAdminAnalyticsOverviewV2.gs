/**
 * TAKARA_STORE_ADMIN_ANALYTICS_OVERVIEW_V2
 * Only OWNER can call; read-only. One HogQL aggregate for site+store+CTAs.
 * No personal identifiers, purchases, email, IP or visitor-level data.
 * Intended for LAB integration: DO NOT DEPLOY without independent acceptance.
 */
const TAKARA_ADMIN_OVERVIEW_VERSION = "TAKARA_ADMIN_OVERVIEW_V2";
const TAKARA_ADMIN_OVERVIEW_PAGE_TYPES = Object.freeze(["home", "products", "contact", "order", "qr"]);
const TAKARA_ADMIN_OVERVIEW_CTA_IDS = Object.freeze(["start_order", "view_products", "open_contact"]);
const TAKARA_ADMIN_OVERVIEW_CACHE_SECONDS = 60;

function takaraOverviewQuery_(refs, days, today) {
  if (!Array.isArray(refs) || refs.length > 200 ||
      refs.some(function(ref) { return !/^st_[A-Za-z0-9_-]{24,64}$/.test(ref); }) ||
      new Set(refs).size !== refs.length || [7, 30, 90].indexOf(days) < 0) {
    throw new Error("TAKARA_OVERVIEW_FILTER_INVALID");
  }
  const start = takaraAnalyticsShiftCivilDay_(today, 1 - days);
  const end = takaraAnalyticsShiftCivilDay_(today, 1);
  const storeWhere = refs.length ?
    "(event = 'takara_store_pageview_v1' AND properties.entry_channel = 'store_public' " +
    "AND properties.store_ref IN (" + refs.map(function(ref) { return "'" + ref + "'"; }).join(",") + "))" :
    "0 = 1";
  return [
    "SELECT event, properties.page_type AS page_type,",
    "properties.cta_id AS cta_id, properties.store_ref AS store_ref, count() AS total",
    "FROM events",
    "WHERE timestamp >= toDateTime('" + start + " 00:00:00', 'Europe/Madrid')",
    "AND timestamp < toDateTime('" + end + " 00:00:00', 'Europe/Madrid')",
    "AND ((",
    "event IN ('takara_site_pageview_v1', 'takara_site_cta_v1')",
    "AND properties.entry_channel = 'site_public'",
    ") OR " + storeWhere + ")",
    "GROUP BY event, page_type, cta_id, store_ref",
    "ORDER BY event, page_type, cta_id, store_ref",
    "LIMIT 251"
  ].join("\n");
}

function takaraOverviewParse_(rows, stores, days, now) {
  if (!Array.isArray(rows) || rows.length > 250 || !Array.isArray(stores) ||
      stores.length > 200 || [7, 30, 90].indexOf(days) < 0) {
    throw new Error("TAKARA_OVERVIEW_ROWS_INVALID");
  }
  const pages = Object.create(null), ctas = Object.create(null), byRef = Object.create(null);
  TAKARA_ADMIN_OVERVIEW_PAGE_TYPES.forEach(function(p) { pages[p] = 0; });
  TAKARA_ADMIN_OVERVIEW_CTA_IDS.forEach(function(p) { ctas[p] = 0; });
  stores.forEach(function(s) {
    if (Object.prototype.hasOwnProperty.call(byRef, s.store_public_code)) {
      throw new Error("TAKARA_OVERVIEW_STORE_REF_DUPLICATE");
    }
    byRef[s.store_public_code] = 0;
  });
  const seen = Object.create(null);
  let siteSum = 0, storeSum = 0, ctaSum = 0;
  rows.forEach(function(row) {
    if (!Array.isArray(row) || row.length !== 5 || typeof row[0] !== "string" ||
        !Number.isSafeInteger(Number(row[4])) || Number(row[4]) < 1) {
      throw new Error("TAKARA_OVERVIEW_ROW_INVALID");
    }
    const event = row[0], page = row[1], cta = row[2], ref = row[3], value = Number(row[4]);
    const key = [event, page || "", cta || "", ref || ""].join("|");
    if (Object.prototype.hasOwnProperty.call(seen, key)) {
      throw new Error("TAKARA_OVERVIEW_ROW_DUPLICATED");
    }
    seen[key] = true;
    if (event === "takara_site_pageview_v1") {
      if (TAKARA_ADMIN_OVERVIEW_PAGE_TYPES.indexOf(page) < 0 ||
          (cta !== null && cta !== "" && cta !== undefined) ||
          (ref !== null && ref !== "" && ref !== undefined)) {
        throw new Error("TAKARA_OVERVIEW_PAGE_CATEGORY_INVALID");
      }
      pages[page] += value;
      siteSum += value;
    } else if (event === "takara_site_cta_v1") {
      if (TAKARA_ADMIN_OVERVIEW_PAGE_TYPES.indexOf(page) < 0 ||
          TAKARA_ADMIN_OVERVIEW_CTA_IDS.indexOf(cta) < 0 ||
          (ref !== null && ref !== "" && ref !== undefined)) {
        throw new Error("TAKARA_OVERVIEW_CTA_CATEGORY_INVALID");
      }
      ctas[cta] += value;
      ctaSum += value;
    } else if (event === "takara_store_pageview_v1") {
      if (typeof ref !== "string" || !Object.prototype.hasOwnProperty.call(byRef, ref) ||
          (cta !== null && cta !== "" && cta !== undefined) ||
          (page !== null && page !== "" && page !== undefined)) {
        throw new Error("TAKARA_OVERVIEW_STORE_REF_INVALID");
      }
      byRef[ref] += value;
      storeSum += value;
    } else {
      throw new Error("TAKARA_OVERVIEW_EVENT_UNKNOWN");
    }
    if (!Number.isSafeInteger(siteSum) || !Number.isSafeInteger(storeSum) ||
        !Number.isSafeInteger(ctaSum)) {
      throw new Error("TAKARA_OVERVIEW_COUNT_OVERFLOW");
    }
  });
  const site = TAKARA_ADMIN_OVERVIEW_PAGE_TYPES.map(function(id) {
    return { id: id, pageviews: pages[id] };
  });
  const action = TAKARA_ADMIN_OVERVIEW_CTA_IDS.map(function(id) {
    return { id: id, clicks: ctas[id] };
  });
  const byStore = stores.map(function(s) {
    return {
      store_id: s.store_id,
      name: s.display_name,
      slug: s.store_slug,
      status: s.status,
      pageviews: byRef[s.store_public_code]
    };
  }).sort(function(a, b) {
    return b.pageviews - a.pageviews || String(a.name).localeCompare(String(b.name));
  });
  if (site.reduce(function(s, row) { return s + row.pageviews; }, 0) !== siteSum ||
      byStore.reduce(function(s, row) { return s + row.pageviews; }, 0) !== storeSum ||
      action.reduce(function(s, row) { return s + row.clicks; }, 0) !== ctaSum) {
    throw new Error("TAKARA_OVERVIEW_SUM_INVALID");
  }
  return {
    version: TAKARA_ADMIN_OVERVIEW_VERSION,
    status: "OK", source: "POSTHOG_EU",
    consent_scope: "CONSENTED_NAVIGATION_ONLY", days: days,
    generated_at: now.toISOString(),
    totals: {web: siteSum, stores: storeSum, cta_clicks: ctaSum, orders: null},
    pages: site, actions: action, stores: byStore
  };
}

/** Called by private Store Admin UI. Return only aggregates and store display names. */
function getStoreAdminUiAnalyticsOverview(input) {
  requireStoreAdminAccess_(); // Must be FIRST: never expose cached data to nonowner.
  const days = input && Number(input.days);
  if ([7, 30, 90].indexOf(days) < 0) throw new Error("TAKARA_OVERVIEW_PERIOD_INVALID");
  const props = PropertiesService.getScriptProperties();
  if (props.getProperty("TAKARA_ANALYTICS_SITE_LIVE_VERIFIED") !== "1" ||
      props.getProperty("TAKARA_ANALYTICS_STORE_LIVE_VERIFIED") !== "1") {
    throw new Error("TAKARA_OVERVIEW_CAPTURE_NOT_VERIFIED");
  }
  const cacheKey = "TAKARA_ANALYTICS_OVERVIEW_V2_" + days;
  let cache = null;
  try {
    if (typeof CacheService !== "undefined" && CacheService.getScriptCache) {
      cache = CacheService.getScriptCache();
      const stored = cache.get(cacheKey);
      if (stored) {
        const parsed = JSON.parse(stored);
        if (parsed && parsed.version === TAKARA_ADMIN_OVERVIEW_VERSION &&
            parsed.status === "OK" && parsed.days === days) {
          return parsed;
        }
      }
    }
  } catch (_ignored) { cache = null; }
  const stores = listStoresAdmin_(); // already verifies OWNER and normalizes Store Registry.
  if (!Array.isArray(stores) || stores.length > 200) throw new Error("TAKARA_OVERVIEW_STORES_INVALID");
  const refs = stores.map(function(s) {return assertStorePublicCode_(s.store_public_code);});
  const now = new Date(), today = takaraAnalyticsLocalDay_(now);
  const sql = takaraOverviewQuery_(refs, days, today);
  const rows = takaraAnalyticsRunPostHogQuery_(sql, props);
  const report = takaraOverviewParse_(rows, stores, days, now);
  try {
    if (cache) cache.put(cacheKey, JSON.stringify(report), TAKARA_ADMIN_OVERVIEW_CACHE_SECONDS);
  } catch (_ignored) { /* Cache misses must not break analytics. */ }
  return report;
}
