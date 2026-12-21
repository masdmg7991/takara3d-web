const TAKARA_STORE_ADMIN_UI_VERSION = "TAKARA_STORE_ADMIN_UI_V1";

function getStoreAdminUiBootstrap() {
  const stores = listStoresAdmin_();

  return Object.freeze({
    version: TAKARA_STORE_ADMIN_UI_VERSION,
    mode: "MANAGE",
    stores: stores,
  });
}

function getStoreAdminUiStore(storeId) {
  return getStoreAdmin_(storeId);
}

function createStoreAdminUiStore(input) {
  return createStoreAdmin_(input);
}

function updateStoreAdminUiStore(storeId, patch) {
  return updateStoreAdmin_(storeId, patch);
}

function getStoreAdminUiBranding(storeId) {
  return getStoreBrandingAdmin_(storeId);
}

function updateStoreAdminUiBranding(storeId, input) {
  return updateStoreBrandingAdmin_(storeId, input);
}

function activateStoreAdminUiStore(storeId) {
  return activateStoreAdmin_(storeId);
}

function deactivateStoreAdminUiStore(storeId) {
  return deactivateStoreAdmin_(storeId);
}

function createStoreAdminUiRegistrySnapshot() {
  return createStoreRegistrySnapshot_();
}

const TAKARA_STORE_ADMIN_DEPLOYMENT_BOUNDARY_VERSION =
  "TAKARA_STORE_ADMIN_DEPLOYMENT_V1";

function getStoreAdminUiDeploymentOutput_() {
  requireStoreAdminAccess_();

  return renderStoreAdminPage_("StoreAdminUi", "Takara · Store Admin");
}

// Central navigation authority; templates never hardcode endpoint URLs.
const TAKARA_STORE_ADMIN_NAV_URL = "https://script.google.com/macros/s/AKfycbzdrgKXZ0NbRWgx4huEi80K5MIEu3ytX217yEf6H5mQXK03-KN5W1NlMPD7W614tZ03-Q/exec";

// Private helper: called only after the owner authorization boundary.
function renderStoreAdminPage_(file, title) {
  const template = HtmlService.createTemplateFromFile(file);
  template.adminBaseUrl = TAKARA_STORE_ADMIN_NAV_URL;
  return template.evaluate().setTitle(title);
}
