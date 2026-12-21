/** Isolated aggregate visit counter. Stores only totals, never requests or orders. */
const COUNTER_PREFIX = 'TAKARA_VISITS_V1_';
const COUNTER_STARTED = 'TAKARA_VISITS_STARTED_UTC';
const COUNTER_READ_PROPERTY = 'TAKARA_VISITS_READ_KEY';
const COUNTER_TREND_DAYS = 30;

function doGet() {
  return ContentService.createTextOutput('Takara visitas: activo');
}

function counterSnapshot_() {
  const properties = PropertiesService.getScriptProperties().getProperties();
  const total = Number(properties[COUNTER_PREFIX + 'TOTAL'] || 0);
  const web = Number(properties[COUNTER_PREFIX + 'WEB'] || 0);
  const stores = Number(properties[COUNTER_PREFIX + 'TIENDAS'] || 0);
  const rows = Object.keys(properties)
    .filter(key => key.startsWith(COUNTER_PREFIX + 'TIENDA:'))
    .map(key => {
      const ref = key.slice((COUNTER_PREFIX + 'TIENDA:').length);
      const slug = properties[COUNTER_PREFIX + 'NOMBRE:' + ref] || ref;
      return [slug, Number(properties[key] || 0), ref];
    })
    .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
  const pageRows = ['home', 'products', 'contact', 'order', 'qr'].map(page => ({
    page, visits: Number(properties[COUNTER_PREFIX + 'PAGINA:' + page] || 0)
  }));

  const today = Utilities.formatDate(new Date(), 'Europe/Madrid', 'yyyy-MM-dd');
  const dates = counterDates_(today);
  const days = dates.map(date => {
    const day = counterHours_(properties[COUNTER_PREFIX + 'DIA:' + date]);
    return { date, web: counterSum_(day.web), stores: counterSum_(day.stores),
      webHours: day.web, storeHours: day.stores };
  });
  const snapshot = { total, web, stores,
    started: properties[COUNTER_STARTED] || null,
    trendStarted: properties[COUNTER_PREFIX + 'TREND_STARTED'] || null,
    byPage: pageRows,
    today,
    days,
    byStore: rows.map(([name, visits, ref]) => {
      const trend = dates.map(date => counterHours_(properties[COUNTER_PREFIX + 'DIA_TIENDA:' + date + ':' + ref]).web);
      return { name, visits, days: trend.map(counterSum_), hours: trend };
    }) };
  return snapshot;
}

function counterRead_(input) {
  const expected = PropertiesService.getScriptProperties().getProperty(COUNTER_READ_PROPERTY);
  const supplied = input && input.key;
  if (Object.keys(input).length !== 2 ||
      typeof expected !== 'string' || !/^[a-f0-9]{64}$/.test(expected) ||
      typeof supplied !== 'string' || !/^[a-f0-9]{64}$/.test(supplied)) {
    return counterReply_('denied');
  }
  let difference = 0;
  for (let i = 0; i < 64; i++) difference |= expected.charCodeAt(i) ^ supplied.charCodeAt(i);
  if (difference !== 0) return counterReply_('denied');
  return ContentService.createTextOutput(JSON.stringify(counterSnapshot_()))
    .setMimeType(ContentService.MimeType.JSON);
}

function doPost(e) {
  try {
    const raw = e && e.postData && e.postData.contents;
    if (typeof raw !== 'string' || raw.length > 180) return counterReply_('invalid');
    const input = JSON.parse(raw);
    if (input && input.action === 'readSnapshot') return counterRead_(input);
    const entry = counterEntry_(input);
    if (!entry) return counterReply_('invalid');
    const lock = LockService.getScriptLock();
    if (!lock.tryLock(5000)) return counterReply_('busy');
    try { counterIncrement_(entry); }
    finally { lock.releaseLock(); }
    return counterReply_('ok');
  } catch (_ignored) { return counterReply_('error'); }
}

function counterEntry_(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return null;
  if (input.kind === 'web' &&
      ['home', 'products', 'contact', 'order', 'qr'].includes(input.page) &&
      Object.keys(input).length === 2)
    return { group: 'WEB', key: 'PAGINA:' + input.page };
  if (input.kind === 'store' &&
      typeof input.store_ref === 'string' &&
      /^st_[A-Za-z0-9_-]{24,64}$/.test(input.store_ref) &&
      (!('store_slug' in input) ||
        (typeof input.store_slug === 'string' && input.store_slug.length <= 64 &&
         /^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(input.store_slug))) &&
      Object.keys(input).every(k => ['kind', 'store_ref', 'store_slug'].includes(k)))
    return { group: 'TIENDAS', key: 'TIENDA:' + input.store_ref,
      ref: input.store_ref, slug: input.store_slug || input.store_ref };
  return null;
}

function counterIncrement_(entry) {
  const props = PropertiesService.getScriptProperties();
  const current = props.getProperties();
  const update = {};
  const now = new Date();
  const date = Utilities.formatDate(now, 'Europe/Madrid', 'yyyy-MM-dd');
  const hour = Number(Utilities.formatDate(now, 'Europe/Madrid', 'HH'));
  for (const key of ['TOTAL', entry.group, entry.key]) {
    const full = COUNTER_PREFIX + key;
    update[full] = String(Number(current[full] || 0) + 1);
  }
  if (entry.ref) update[COUNTER_PREFIX + 'NOMBRE:' + entry.ref] = entry.slug;
  if (!current[COUNTER_STARTED]) update[COUNTER_STARTED] = new Date().toISOString().slice(0, 10);
  if (!current[COUNTER_PREFIX + 'TREND_STARTED'])
    update[COUNTER_PREFIX + 'TREND_STARTED'] = date;
  const dayKey = COUNTER_PREFIX + 'DIA:' + date;
  const day = counterHours_(current[dayKey]);
  day[entry.group === 'WEB' ? 'web' : 'stores'][hour]++;
  update[dayKey] = JSON.stringify(day);
  if (entry.ref) {
    const storeKey = COUNTER_PREFIX + 'DIA_TIENDA:' + date + ':' + entry.ref;
    const storeDay = counterHours_(current[storeKey]);
    storeDay.web[hour]++;
    update[storeKey] = JSON.stringify(storeDay);
  }
  props.setProperties(update, false);
  if (current[COUNTER_PREFIX + 'PRUNED_ON'] !== date) {
    try {
      const oldest = counterDates_(date)[0];
      Object.keys(current).filter(key => {
        const prefix = key.startsWith(COUNTER_PREFIX + 'DIA:')
          ? COUNTER_PREFIX + 'DIA:'
          : key.startsWith(COUNTER_PREFIX + 'DIA_TIENDA:')
            ? COUNTER_PREFIX + 'DIA_TIENDA:' : null;
        return prefix && key.slice(prefix.length, prefix.length + 10) < oldest;
      }).forEach(key => props.deleteProperty(key));
      props.setProperty(COUNTER_PREFIX + 'PRUNED_ON', date);
    } catch (_ignored) { /* Housekeeping never changes the visit acknowledgement. */ }
  }
}

function counterHours_(raw) {
  let value;
  try { value = JSON.parse(raw); } catch (_ignored) { value = {}; }
  const clean = hours => Array.from({ length: 24 }, (_, hour) =>
    Array.isArray(hours) && Number.isSafeInteger(hours[hour]) && hours[hour] >= 0
      ? hours[hour] : 0);
  return { web: clean(value && value.web), stores: clean(value && value.stores) };
}

function counterSum_(hours) { return hours.reduce((sum, n) => sum + n, 0); }

function counterDates_(today) {
  const end = Date.parse(today + 'T12:00:00Z');
  return Array.from({ length: COUNTER_TREND_DAYS }, (_, index) =>
    new Date(end - (COUNTER_TREND_DAYS - index - 1) * 86400000).toISOString().slice(0, 10));
}

function counterReply_(status) { return ContentService.createTextOutput(status); }
