"use strict";
const assert = require("node:assert/strict"), fs = require("node:fs"), path = require("node:path"), vm = require("node:vm"), os = require("node:os");
const { chromium } = require(process.env.TAKARA_PLAYWRIGHT_MODULE || "playwright");
const source = fs.readFileSync(path.join(__dirname, "..", "apps-script/takara-pedidos-web/StoreAdminUi.html"), "utf8");
for (const match of source.matchAll(/<script>([\s\S]*?)<\/script>/g)) new vm.Script(match[1]);
const names = ['MultiPrint', 'Arte Luz', 'Taller Centro', 'Foto Norte', 'Regalo Sur', 'Estudio Sol'];
const stores = names.map((name, i) => ({
  contract_version: 'TAKARA_STORE_ADMIN_READ_V1', store_id: 'STO_' + String(i + 1).padStart(6, '0'),
  store_public_code: 'st_' + String.fromCharCode(65 + i).repeat(24),
  store_slug: name.toLowerCase().replace(/ /g, '-'), display_name: name,
  status: i < 4 ? 'ACTIVE' : 'INACTIVE', contact_name: 'Contacto', email: 'test@example.invalid',
  phone: '600000000', address_line: 'Calle de prueba', postal_code: '28001', city: i === 0 ? 'Leganés' : 'Madrid',
  province: 'Madrid', notes: '', created_at: '2026-11-19', updated_at: '2026-11-19', deactivated_at: '', version: 1
}));

async function testLayout(browser, file) {
    const page = await browser.newPage({viewport: {width: 1440, height: 900}});
    const writes = [], errors = [];
    page.on('pageerror', error => errors.push(error.message));
    page.on('request', request => {if(request.method() !== 'GET') writes.push(request.url());});
    await page.addInitScript(stores => {
      window.__calls = {bootstrap: 0, getStore: 0, getBranding: 0};
      window.google = {script: {run: {
        withSuccessHandler(handler) {this.success = handler; return this;},
        withFailureHandler(handler) {this.failure = handler; return this;},
        getStoreAdminUiBootstrap() {window.__calls.bootstrap++; const success = this.success, failure = this.failure; setTimeout(() => {
          if (window.__failNextBootstrap) {window.__failNextBootstrap = false; failure(Error('Temporary read error'));}
          else success({version: 'TAKARA_STORE_ADMIN_UI_V1', mode: 'MANAGE', stores});
        }, 50);},
        getStoreAdminUiStore() {window.__calls.getStore++; throw Error('Redundant detail read');},
        getStoreAdminUiBranding() {window.__calls.getBranding++; this.success({version: 'TAKARA_STORE_BRANDING_ADMIN_V1', mode: 'NAME', has_logo: false, updated_at: '', record_version: 0});}
      }}};
    }, stores);
    await page.route('https://**/*', route => route.abort());
    await page.goto('file:///' + file.replace(/\\/g, '/'));
    await page.locator('.store-row').first().waitFor();
    assert.equal(await page.locator('.store-row').count(), 6);
    assert.equal(await page.locator('#stat-active').innerText(), '4');
    assert.equal(await page.locator('#stat-inactive').innerText(), '2');
    const before = Date.now();
    await page.getByRole('button', {name: /MultiPrint/}).click();
    await page.locator('.detail-title').getByText('MultiPrint').waitFor();
    assert.ok(Date.now() - before < 500, 'detail should open from loaded data');
    assert.equal((await page.evaluate(() => window.__calls)).getStore, 0);
    await page.getByRole('button', {name: 'Inactivas'}).click();
    assert.equal(await page.locator('.store-row').count(), 2);
    assert.equal(await page.locator('#list-count').innerText(), '2 de 6');
    await page.getByRole('button', {name: 'Todas'}).click();
    await page.locator('#search').fill('Leganés');
    assert.equal(await page.locator('.store-row').count(), 1);
    await page.locator('#search').fill('');
    await page.evaluate(() => {window.__failNextBootstrap = true;});
    await page.locator('#refresh').click();
    assert.equal(await page.locator('.store-row').count(), 6);
    await page.getByText('Se muestran los datos cargados antes.').waitFor();
    assert.equal(await page.locator('.detail-title').innerText(), 'MultiPrint');
    await page.locator('#refresh').click();
    await page.waitForFunction(() => document.querySelector('#list-status').hidden);
    await page.getByRole('button', {name: 'Editar', exact: true}).click();
    await page.locator('form input[name="display_name"]').fill('Nombre sin guardar');
    await page.locator('#refresh').click();
    await page.waitForFunction(() => document.querySelector('#list-status').hidden);
    assert.equal(await page.locator('form input[name="display_name"]').inputValue(), 'Nombre sin guardar');
    await page.getByRole('button', {name: 'Cancelar'}).click();
    await page.setViewportSize({width: 390, height: 844});
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
    await page.getByRole('button', {name: '+ Nueva tienda'}).click();
    await page.locator('.detail-title').getByText('Nueva tienda').waitFor();
    await page.waitForFunction(() => {const y = document.querySelector('.detail').getBoundingClientRect().top; return y >= -5 && y < 100;});
    for (const width of [760, 1024, 1440]) {
      await page.setViewportSize({width, height: 900});
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, 'no horizontal overflow at ' + width);
    }
    assert.deepEqual(writes, []);
    assert.deepEqual(errors, []);
    console.log('P32_ADMIN_PASS: instant detail, filters, search, mobile, no redundant getStore, 0 POST, 0 errors');
}
async function testActions(browser, file) {
    const page = await browser.newPage(), writes = [], errors = [];
    page.on('request', request => {if(request.method() !== 'GET') writes.push(request.url());});
    page.on('pageerror', error => errors.push(error.message));
    await page.addInitScript(() => {
      window.confirm = () => true;
      window.TAKARA_STORE_ADMIN_PREVIEW_DATA = {version: 'TAKARA_STORE_ADMIN_UI_V1', stores: []};
    });
    await page.route('https://**/*', route => route.abort());
    await page.goto('file:///' + file.replace(/\\/g, '/'));
    await page.getByText('No hay tiendas registradas.').waitFor();
    await page.getByRole('button', {name: '+ Nueva tienda'}).click();
    await page.locator('form input[name="display_name"]').fill('Tienda Prueba');
    await page.locator('form input[name="city"]').fill('Leganés');
    await page.getByRole('button', {name: 'Crear tienda'}).click();
    await page.locator('.detail-title').getByText('Tienda Prueba').waitFor();
    assert.equal(await page.locator('.store-row').count(), 1);
    assert.equal(await page.locator('#stat-active').innerText(), '1');
    await page.getByRole('button', {name: 'Editar', exact: true}).click();
    await page.locator('form input[name="city"]').fill('Madrid');
    await page.getByRole('button', {name: 'Guardar cambios'}).click();
    await page.getByText('Madrid', {exact: true}).first().waitFor();
    await page.getByRole('button', {name: 'Desactivar', exact: true}).click();
    await page.getByRole('button', {name: 'Activar', exact: true}).waitFor();
    assert.equal(await page.locator('#stat-inactive').innerText(), '1');
    await page.getByRole('button', {name: 'Activas', exact: true}).click();
    assert.equal(await page.locator('.store-row').count(), 0);
    await page.getByRole('button', {name: 'Inactivas', exact: true}).click();
    assert.equal(await page.locator('.store-row').count(), 1);
    assert.deepEqual(writes, []);
    assert.deepEqual(errors, []);
    console.log('P32_ACTIONS_PASS: create, edit, deactivate, status filters, 0 POST, 0 errors');
}
(async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "takara-store-admin-test-"));
  const file = path.join(dir, "admin.html");
  fs.writeFileSync(file, source.replaceAll("<?= adminBaseUrl ?>", "https://example.invalid/admin"));
  let browser;
  try {
    browser = await chromium.launch({headless: true, executablePath: process.env.TAKARA_CHROME_PATH || undefined});
    await testLayout(browser, file);
    await testActions(browser, file);
  } finally {
    if (browser) await browser.close();
    fs.rmSync(dir, {recursive: true, force: true});
  }
})().catch(error => {console.error(error); process.exitCode = 1;});
