param(
    [ValidateSet("bootstrap", "dev", "precommit", "prepush")]
    [string]$Mode = "dev",
    [string]$ReportRoot = ""
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version 2.0

$Project = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
if (!$ReportRoot) {
    if ($env:TAKARA_QUALITY_REPORT_ROOT) {
        $ReportRoot = $env:TAKARA_QUALITY_REPORT_ROOT
    } else {
        $ReportRoot = Join-Path (Split-Path $Project -Parent) "takara3d-backups\quality_reports"
    }
}
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$ReportDir = Join-Path $ReportRoot ("takara_quality_gate_" + $Mode + "_" + $Stamp)
$ReportTxt = Join-Path $ReportDir "quality_gate_report.txt"

$Errors = New-Object System.Collections.Generic.List[string]
$Warnings = New-Object System.Collections.Generic.List[string]
$Checks = New-Object System.Collections.Generic.List[string]

function Log-Line($Text) {
    Write-Host $Text
    Add-Content -Path $ReportTxt -Value $Text -Encoding UTF8
}

function Ok($Text) {
    $script:Checks.Add($Text) | Out-Null
    Log-Line ("[OK] " + $Text)
}

function Warn($Text) {
    $script:Warnings.Add($Text) | Out-Null
    Log-Line ("[WARN] " + $Text)
}

function Err($Text) {
    $script:Errors.Add($Text) | Out-Null
    Log-Line ("[ERROR] " + $Text)
}

function Read-Utf8($Path) {
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Get-BadPatterns {
    $c3 = [char]0x00C3
    $c2 = [char]0x00C2
    $e2 = [char]0x00E2
    return @(
        [string]$c3,
        [string]$c2,
        [string]$e2,
        ("litofan" + $c3),
        ("Navegaci" + $c3),
        ("autom" + $c3),
        ("men" + $c3),
        ("Tel" + $c3),
        ("n" + $c3 + "mero")
    )
}

function Has-Mojibake($Text) {
    foreach ($Bad in (Get-BadPatterns)) {
        if ($Bad.Length -gt 0 -and $Text.Contains($Bad)) { return $true }
    }
    return $false
}

New-Item -ItemType Directory -Force -Path $ReportDir | Out-Null
Set-Location $Project

Log-Line "============================================================"
Log-Line " TAKARA QUALITY GATE"
Log-Line "============================================================"
Log-Line ("Mode: " + $Mode)
Log-Line ("Project: " + $Project)
Log-Line ("Report: " + $ReportDir)
Log-Line ""

if (!(Test-Path ".git")) { Err "No parece un repo Git." } else { Ok "Repo Git detectado" }

$RequiredFiles = @(
    ".editorconfig",
    "CONTRIBUTING.md",
    ".github/workflows/quality-gate.yml",
    "tools/README.md",
    "pedido.html",
    "qr/index.html",
    "assets/css/styles.css",
    "assets/css/qr.css",
    "assets/css/takara-pedido-delivery.css",
    "assets/data/catalogo.json",
    "assets/data/takara-postal-national-v1.json",
    "assets/js/takara-pedido-web.js",
    "assets/js/takara-pedido-delivery.js",
    "assets/js/core/takara-delivery.js",
    "assets/js/core/takara-postal-national.js",
    "assets/js/3d/product-viewer.js",
    "assets/js/3d/marco-product.js",
    "assets/js/3d/order-preview.js",
    "assets/js/3d/surface.js",
    "assets/js/3d/lettering.js",
    "assets/js/3d/text-editor.js",
    "assets/js/3d/text-order.js",
    "assets/js/3d/capture.js",
    "assets/css/takara-product-viewer.css",
    "assets/vendor/model-viewer/LICENSE",
    "assets/vendor/model-viewer/model-viewer.min.js",
    "apps-script/takara-pedidos-web/Code.gs",
    "apps-script/takara-pedidos-web/OrderBrowserTransport.gs",
    "docs/ARCHITECTURE.md",
    "docs/DESIGN_SYSTEM.md",
    "docs/QUALITY_GATE.md",
    "docs/ERROR_REGISTRY.md",
    "docs/CLEANUP_POLICY.md",
    "docs/ORDER_ENGINE_CONTRACT.md",
    "docs/SEO_STRUCTURED_DATA_CONTRACT.md",
    "docs/FRAME_TEXT_CONTRACT.md",
    "docs/PREVIEW_ENGINE_CONTRACT.md",
    "docs/QR_PAGE_CONTRACT.md",
    "docs/STORE_SYSTEM_CONTRACT.md",
    "config/deployment-state.json",
    "tools/takara_validar_deployment_state.py",
    "tools/takara_validar_personalizacion_pedido.py",
    "tools/takara_validar_entrega_pedido.py",
    "tools/takara_validar_contrato_v2.py",
    "tools/validar_catalogo.py",
    "tools/takara_test_personalizacion_pedido.js",
    "tools/takara_test_entrega_pedido.js",
    "tools/takara_test_order_contract_v2.js",
    "tools/takara_test_order_browser_transport.js",
    "apps-script/takara-pedidos-web/OrderIdempotency.gs",
    "docs/ORDER_IDEMPOTENCY_CONTRACT.md",
    "tools/takara_test_order_idempotency.js",
    "tools/takara_test_order_idempotency_flow.js",
    "tools/takara_validar_order_idempotency.py",
    "apps-script/takara-pedidos-web/PublicAbuseProtection.gs",
    "docs/PUBLIC_ABUSE_PROTECTION_CONTRACT.md",
    "tools/takara_test_public_abuse_protection.js",
    "tools/takara_test_public_abuse_flow.js",
    "tools/takara_validar_public_abuse_protection.py",
    "apps-script/takara-pedidos-web/ContactBrowserTransport.gs",
    "apps-script/takara-pedidos-web/ContactIdempotency.gs",
    "docs/CONTACT_BROWSER_ACK_CONTRACT.md",
    "tools/takara_test_contact_browser_transport.js",
    "tools/takara_test_contact_idempotency.js",
    "tools/takara_validar_contact_browser_ack.py",
    "apps-script/takara-pedidos-web/DataRetention.gs",
    "docs/DATA_RETENTION_POLICY.md",
    "tools/takara_test_data_retention.js",
    "tools/takara_validar_data_retention.py",
    ".github/PULL_REQUEST_TEMPLATE.md",
    ".github/CODEOWNERS",
    "docs/GITHUB_GOVERNANCE.md",
    "config/repository-governance.json",
    "tools/takara_validar_github_governance.py",
    "apps-script/takara-pedidos-web/ContactService.gs",
    "tools/takara_validar_contact_service_module.py",
    "apps-script/takara-pedidos-web/OrderMedia.gs",
    "apps-script/takara-pedidos-web/DriveStorage.gs",
    "tools/takara_validar_order_media_module.py",
    "apps-script/takara-pedidos-web/OrderEmail.gs",
    "apps-script/takara-pedidos-web/OrderItems.gs",
    "apps-script/takara-pedidos-web/OrderItemsMedia.gs",
    "apps-script/takara-pedidos-web/OrderItemsEmail.gs",
    "apps-script/takara-pedidos-web/OrderItemsEmailLayout.gs",
    "assets/js/core/takara-cart.js",
    "assets/js/takara-order-items.js",
    "assets/js/takara-order-cart.js",
    "assets/js/takara-order-flow.js",
    "tools/takara_validar_order_email_module.py",
    "apps-script/takara-pedidos-web/OrderDelivery.gs",
    "apps-script/takara-pedidos-web/OrderFulfillment.gs",
    "tools/takara_validar_order_delivery_module.py",
    "apps-script/takara-pedidos-web/OrderNormalization.gs",
    "tools/takara_validar_order_normalization_module.py",
    "apps-script/takara-pedidos-web/OrderValidation.gs",
    "tools/takara_validar_order_validation_module.py",
    "apps-script/takara-pedidos-web/RuntimeHelpers.gs",
    "tools/takara_validar_runtime_helpers_module.py",
    "tools/takara_test_contact_endpoint.js",
    "tools/takara_test_transition_v1_v2.js",
    "tools/takara_test_ficha_visual_pedido.js",
    "tools/takara_test_seguridad_foto_pedido.js",
    "tools/takara_validar_datos_estructurados.py",
    "tools/takara_validar_web_hygiene.py",
    "tools/takara_validar_assets.py",
    "docs/ASSET_POLICY.md",
    "tools/takara_validar_documentation_map.py"
)

foreach ($File in $RequiredFiles) {
    if (Test-Path (Join-Path $Project $File)) { Ok ("Existe " + $File) } else { Err ("Falta archivo requerido: " + $File) }
}

$PedidoPath = Join-Path $Project "pedido.html"
$QrPath = Join-Path $Project "qr/index.html"
$QrCssPath = Join-Path $Project "assets/css/qr.css"
$StoreContractPath = Join-Path $Project "docs/STORE_SYSTEM_CONTRACT.md"

# The approved migration replaces the former bitmap hash guard with GLB
# identity, isolation and executable controller/personalization checks.
$Old3DErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = "Continue"
python (Join-Path $PSScriptRoot "takara_validar_3d.py") 2>&1 | ForEach-Object { Log-Line $_ }
if ($LASTEXITCODE -eq 0) { Ok "Arquitectura 3D y modelos aprobados" } else { Err "Contrato 3D incumplido" }
python (Join-Path $PSScriptRoot "takara_validar_pages_privacy.py") 2>&1 | ForEach-Object { Log-Line $_ }
if ($LASTEXITCODE -eq 0) { Ok "Pages conserva fuentes internas privadas" } else { Err "Publicacion Pages expone fuentes internas" }
foreach ($Test3D in @("test_marco3d_contract.mjs", "test_3d_lifecycle.mjs", "test_text_order_3d.mjs", "test_3d_editor_contract.mjs", "test_3d_surface_cache.mjs", "test_products_3d.mjs")) {
    node (Join-Path $PSScriptRoot $Test3D) 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok ("Contrato 3D: " + $Test3D) } else { Err ("Fallo " + $Test3D) }
}
if ($env:TAKARA_PLAYWRIGHT_MODULE) {
    node (Join-Path $PSScriptRoot "test_3d_browser.cjs") 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Navegador 3D, pedido y correos simulados" } else { Err "Fallo QA 3D en navegador" }
    node (Join-Path $PSScriptRoot "test_caja_browser.cjs") 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Configurador de caja y transiciones entre productos" } else { Err "Fallo QA del configurador de caja" }
    node (Join-Path $PSScriptRoot "test_order_items_browser.cjs") 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Pedido mixto y correos por artículo en navegador" } else { Err "Fallo QA del pedido mixto" }
    node (Join-Path $PSScriptRoot "test_store_admin_browser.cjs") 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Store Admin, acciones y regresion responsive" } else { Err "Fallo QA Store Admin" }
    node (Join-Path $PSScriptRoot "test_counter_admin_browser.cjs") 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Contador privado en navegador" } else { Err "Fallo QA contador privado" }
} elseif ($Mode -eq "prepush") {
    Err "Prepush requiere TAKARA_PLAYWRIGHT_MODULE para ejecutar la aceptacion 3D en navegador"
} else {
    Warn "QA grafica no ejecutada: configura TAKARA_PLAYWRIGHT_MODULE antes de prepush"
}
node (Join-Path $PSScriptRoot "takara_test_order_items.js") 2>&1 | ForEach-Object { Log-Line $_ }
if ($LASTEXITCODE -eq 0) { Ok "Pedido V3, archivos por cara, correos e idempotencia" } else { Err "Fallo contrato de pedidos por artículos" }
node (Join-Path $PSScriptRoot "takara_test_counter_secure.js") 2>&1 | ForEach-Object { Log-Line $_ }
if ($LASTEXITCODE -eq 0) { Ok "Contador seguro y autorizacion privada" } else { Err "Fallo contrato contador seguro" }
$ErrorActionPreference = $Old3DErrorActionPreference

if (Test-Path $PedidoPath) {
    $PedidoText = Read-Utf8 $PedidoPath
    if ($PedidoText.Contains("assets/js/3d/order-preview.js")) { Ok "pedido.html carga visor 3D" } else { Err "pedido.html no carga visor 3D" }
    if ($PedidoText.Contains('id="takara-frame-preload"')) {
        Err "pedido.html contiene una precarga masiva duplicada de marcos"
    } else {
        Ok "pedido.html no precarga masivamente los marcos"
    }
    if ($PedidoText.Contains("assets/js/3d/order-preview.js") -and $PedidoText.Contains("data-takara-frame-text-config")) {
        Ok "pedido.html carga personalizacion de texto V1"
    } else {
        Err "pedido.html no carga correctamente la personalizacion de texto V1"
    }
    if ($PedidoText.Contains('name="color_texto_marco"') -and $PedidoText.Contains("data-takara-frame-text-contrast")) {
        Ok "pedido.html conserva selector unico de color de letras"
    } else {
        Err "pedido.html no contiene el selector contractual de color de letras"
    }
    if ($PedidoText.Contains("takara-pedido-web.js?v=pedido-entrega-v2-3")) {
        Ok "pedido.html carga el motor de pedido sin cache obsoleta"
    } else {
        Err "pedido.html no carga la version contractual del motor de pedido"
    }
    if ($PedidoText.Contains("assets/css/styles.css?v=pedido-consentimiento-color-v1")) {
        Ok "pedido.html invalida la cache CSS del consentimiento"
    } else {
        Err "pedido.html no carga la version CSS contractual del consentimiento"
    }
    if (
        $PedidoText.Contains('name="autoriza_publicacion_resultado" value="si"') -and
        $PedidoText.Contains('data-takara-accept-proxy="autoriza_publicacion_resultado"') -and
        $PedidoText.Contains("web y redes sociales") -and
        $PedidoText.Contains("menores de edad.") -and
        -not $PedidoText.Contains("Resultado final (opcional).") -and
        -not $PedidoText.Contains("<strong>Opcional.</strong>")
    ) {
        Ok "pedido.html conserva consentimiento opcional de publicacion"
    } else {
        Err "pedido.html no conserva consentimiento opcional contractual"
    }
    # Keep this structural check ASCII-only for Windows PowerShell 5.1.
    # Exact visible copy, official postal map and prices are validated in Python/Node.
    if (
        $PedidoText.Contains('type="hidden" name="modalidad_entrega"') -and
        $PedidoText.Contains('name="codigo_postal_entrega"') -and
        $PedidoText.Contains('name="ubicacion_entrega_codigo"') -and
        $PedidoText.Contains('name="ubicacion_entrega_nombre"') -and
        $PedidoText.Contains('name="localidad_entrega_informativa"') -and
        $PedidoText.Contains("data-takara-delivery-panel") -and
        $PedidoText.Contains("data-takara-delivery-postal") -and
        $PedidoText.Contains("data-takara-delivery-locality") -and
        $PedidoText.Contains("data-takara-delivery-municipality") -and
        $PedidoText.Contains("data-takara-delivery-location") -and
        $PedidoText.Contains('name="municipio_entrega_codigo"') -and
        $PedidoText.Contains('name="municipio_entrega_nombre"') -and
        $PedidoText.Contains("data-takara-delivery-status") -and
        $PedidoText.Contains("data-takara-delivery-price") -and
        $PedidoText.Contains("data-takara-delivery-total") -and
        -not $PedidoText.Contains("data-takara-delivery-mode") -and
        -not $PedidoText.Contains("modalidad_entrega_visible")
    ) {
        Ok "pedido.html conserva calculo postal automatico de entrega"
    } else {
        Err "pedido.html no conserva la interfaz postal automatica contractual"
    }
    if (
        $PedidoText.Contains("assets/css/takara-pedido-delivery.css?v=entrega-v2-2") -and
        $PedidoText.Contains("assets/js/core/takara-delivery.js?v=entrega-v2-2") -and
        $PedidoText.Contains("assets/js/core/takara-postal-national.js?v=postal-nacional-v1") -and
        $PedidoText.Contains("assets/js/takara-pedido-delivery.js?v=entrega-v2-2") -and
        $PedidoText.Contains("assets/js/takara-pedido-premium.js?v=entrega-v2-2")
    ) {
        Ok "pedido.html carga modulos de entrega versionados"
    } else {
        Err "pedido.html no carga todos los modulos de entrega"
    }
    if ($PedidoText -notmatch 'name=["''][ ]*(direccion|calle|numero|número|piso|puerta)["'']') {
        Ok "pedido.html no solicita direccion completa inicialmente"
    } else {
        Err "pedido.html contiene campos prematuros de direccion completa"
    }

# TAKARA LEGACY ENGINE GUARDS START
$ProductosPath = Join-Path $Project "productos.html"
if (Test-Path $ProductosPath) {
    $ProductosText = Read-Utf8 $ProductosPath
    if ($ProductosText.Contains('<script src="assets/js/productos.js"></script>')) { Err "productos.html carga motor legado productos.js" } else { Ok "productos.html no carga motor legado productos.js" }
    $ProductosScriptPath = Join-Path $Project "assets/js/takara-productos.js"
    $ProductosScriptText = if (Test-Path $ProductosScriptPath) { Read-Utf8 $ProductosScriptPath } else { "" }
    if ($ProductosText.Contains("assets/js/takara-productos.js") -and $ProductosScriptText.Contains("renderTakaraProducts") -and $ProductosText.Contains("assets/js/core/takara-catalogo.js") -and $ProductosText.Contains("assets/js/core/takara-pricing.js")) { Ok "productos.html conserva motor catalogo modular" } else { Err "productos.html no conserva motor catalogo modular" }
} else {
    Err "No existe productos.html"
}

if ((Test-Path $QrPath) -and (Test-Path $QrCssPath)) {
    $QrText = Read-Utf8 $QrPath
    $QrCssText = Read-Utf8 $QrCssPath
    $QrContractMarkers = @(
        'href="https://takara3d.es/qr"',
        "USB-C",
        "5 V",
        "Uso en interior",
        "Primer uso",
        "Limpieza",
        "Cuidados cotidianos",
        "ligeramente templada durante el uso es normal",
        "calor es excesivo o llega a quemar",
        "Necesito ayuda con mi pieza",
        "Crear otro recuerdo",
        "establecimiento donde conociste Takara 3D"
    )

    foreach ($Marker in $QrContractMarkers) {
        if ($QrText.Contains($Marker)) {
            Ok ("QR conserva contrato: " + $Marker)
        } else {
            Err ("QR no contiene contrato: " + $Marker)
        }
    }

    if ($QrText.Contains("Comprar ahora")) {
        Err "QR contiene una llamada comercial agresiva"
    } else {
        Ok "QR no contiene llamadas de compra agresivas"
    }

    if ($QrText.Contains("../pedido.html") -and $QrText.IndexOf("../pedido.html") -gt $QrText.IndexOf('id="ayuda"')) {
        Ok "QR mantiene el acceso a pedido despues de guia y soporte"
    } else {
        Err "QR no mantiene la recurrencia comercial al final"
    }

    if ($QrCssText.Contains(".qr-page") -and !$QrCssText.Contains("!important")) {
        Ok "CSS QR esta aislado y no usa important"
    } else {
        Err "CSS QR no esta correctamente aislado"
    }
}

if (Test-Path $StoreContractPath) {
    $StoreContractText = Read-Utf8 $StoreContractPath
    $StoreContractMarkers = @(
        "TAKARA_STORE_SYSTEM_CONTRACT_V1",
        "PRODUCT_QR != STORE_QR",
        "TAKARA_STORE_REGISTRY_V1",
        "TAKARA_STORE_CONTEXT_V1",
        "TAKARA_STORE_ATTRIBUTION_V1",
        "autoriza_publicacion_resultado",
        "/tienda/<store_slug>",
        "/tienda/?s=<store_public_code>",
        "store_slug",
        "Compatibilidad de esquema:",
        "16 columnas",
        "17 columnas",
        'V2 expone `store_slug` como identidad de URL legible;',
        'V1 por `store_public_code` permanece como compatibilidad;',
        ("migra 16" + [char]0x2192 + "17 bajo el mismo write lock;"),
        "noindex,nofollow,noarchive",
        'unicidad de `store_slug`;',
        "source_type = STORE",
        "source_type = DIRECT",
        "ACTIVE",
        "INACTIVE",
        "LockService.getScriptLock()",
        "Google Spreadsheet",
        "Analytics comercial OFF"
    )

    foreach ($Marker in $StoreContractMarkers) {
        if ($StoreContractText.Contains($Marker)) {
            Ok ("Store conserva contrato: " + $Marker)
        } else {
            Err ("Store no contiene contrato: " + $Marker)
        }
    }
}

$ArchitecturePath = Join-Path $Project "docs/ARCHITECTURE.md"
if (Test-Path $ArchitecturePath) {
    $ArchitectureText = Read-Utf8 $ArchitecturePath
    $ArchitectureStoreMarkers = @(
        "/tienda/<store_slug>",
        "/tienda/?s=<store_public_code>",
        "noindex,nofollow,noarchive",
        ("store_public_code es p" + [char]0x00FA + "blico, opaco, inmutable y sigue siendo identidad can" + [char]0x00F3 + "nica de backend;"),
        ("store_slug es p" + [char]0x00FA + "blico, legible, " + [char]0x00FA + "nico e inmutable una vez asignado;"),
        ("atribuci" + [char]0x00F3 + "n expl" + [char]0x00ED + "cita mediante store_ref hasta backend.")
    )

    foreach ($Marker in $ArchitectureStoreMarkers) {
        if ($ArchitectureText.Contains($Marker)) {
            Ok ("Arquitectura Store conserva V2/V1: " + $Marker)
        } else {
            Err ("Arquitectura Store no contiene contrato V2/V1: " + $Marker)
        }
    }
}

if (Test-Path $QrPath) {
    $QrStoreForbiddenMarkers = @(
        "store_id",
        "store_public_code",
        "TAKARA_STORE_CONTEXT_V1",
        "TAKARA_STORE_REGISTRY_V1"
    )

    foreach ($Marker in $QrStoreForbiddenMarkers) {
        if ($QrText.Contains($Marker)) {
            Err ("Product QR contiene identidad Store prohibida: " + $Marker)
        } else {
            Ok ("Product QR aislado de Store: " + $Marker)
        }
    }
}
# TAKARA_STORE_SINGLE_APP_ARCHITECTURE_GUARD_V1 START
$StoreSingleAppIndexPath = Join-Path $Project "tienda/index.html"
$StoreSingleAppClientPath = Join-Path $Project "assets/js/takara-store-public.js"
$DirectOrderEnginePath = Join-Path $Project "assets/js/takara-pedido-web.js"

$StoreForbiddenPhysicalPaths = @(
    "tienda/pedido.html",
    "assets/js/takara-store-order-entry.js",
    "tools/takara_test_store_order_handoff.js",
    "tools/takara_test_store_white_label_order.js"
)

foreach ($RelativePath in $StoreForbiddenPhysicalPaths) {
    if (Test-Path (Join-Path $Project $RelativePath)) {
        Err ("Store single-app contiene artefacto transitorio prohibido: " + $RelativePath)
    } else {
        Ok ("Store single-app mantiene ausente: " + $RelativePath)
    }
}

if (Test-Path $StoreSingleAppIndexPath) {
    $StoreSingleAppIndexText = Read-Utf8 $StoreSingleAppIndexPath
    $StoreSingleAppForbiddenMarkers = @(
        "/tienda/pedido.html",
        "../pedido.html",
        'href="/pedido.html"',
        "takara-store-order-entry.js",
        "TAKARA_STORE_ORDER_HANDOFF_V1",
        "TAKARA_STORE_WHITE_LABEL_ORDER_V1"
    )

    foreach ($Marker in $StoreSingleAppForbiddenMarkers) {
        if ($StoreSingleAppIndexText.Contains($Marker)) {
            Err ("Store single-app reintroduce handoff/copia prohibida: " + $Marker)
        } else {
            Ok ("Store single-app sin handoff/copia: " + $Marker)
        }
    }
} else {
    Err "Falta tienda/index.html para validar arquitectura Store single-app"
}

if (Test-Path $StoreSingleAppIndexPath) {
    if (
        $StoreSingleAppIndexText.Contains("data-store-order-frame") -and
        -not $StoreSingleAppIndexText.Contains("data-takara-pedido-form") -and
        -not $StoreSingleAppIndexText.Contains("Takara 3D")
    ) {
        Ok "Store single-app conserva shell white-label y no duplica el formulario"
    } else {
        Err "Store single-app no conserva shell white-label con frame canonico"
    }
}

if (Test-Path $StoreSingleAppClientPath) {
    $StoreSingleAppClientText = Read-Utf8 $StoreSingleAppClientPath
    $StoreSingleAppRequiredClientMarkers = @(
        'const ORDER_FRAME_URL = "/pedido.html?channel=store";',
        "TAKARA_ORDER_STORE_CONTEXT_BRIDGE_V1",
        'form.setAttribute("data-takara-order-channel", "STORE")',
        "STORE_WHITE_LABEL_TEXT_LEAK",
        "data-takara-wa-link"
    )

    foreach ($Marker in $StoreSingleAppRequiredClientMarkers) {
        if ($StoreSingleAppClientText.Contains($Marker)) {
            Ok ("Store single-app conserva contrato compartido: " + $Marker)
        } else {
            Err ("Store single-app pierde contrato compartido: " + $Marker)
        }
    }

    $StoreSocialConsentAuditMarkers = @(
        'const WHITE_LABEL_IDENTITY_DISCLOSURE_SELECTOR =',
        '[name="autoriza_publicacion_resultado"], [data-takara-accept-proxy="autoriza_publicacion_resultado"]',
        'control.closest("label")',
        'STORE_WHITE_LABEL_DISCLOSURE_MISMATCH'
    )

    foreach ($Marker in $StoreSocialConsentAuditMarkers) {
        if ($StoreSingleAppClientText.Contains($Marker)) {
            Ok ("Store single-app identifica consentimiento legal sin eliminarlo: " + $Marker)
        } else {
            Err ("Store single-app pierde limite semantico del consentimiento legal: " + $Marker)
        }
    }

    $StoreSocialConsentRemovalMarkers = @(
        'control.remove()',
        'container.remove()'
    )

    foreach ($Marker in $StoreSocialConsentRemovalMarkers) {
        if ($StoreSingleAppClientText.Contains($Marker)) {
            Err ("Store single-app elimina consentimiento opcional compartido: " + $Marker)
        } else {
            Ok ("Store single-app no elimina consentimiento opcional compartido: " + $Marker)
        }
    }
    $StoreSingleAppForbiddenClientMarkers = @(
        "data-store-order-mount",
        "TAKARA_STORE_ORDER_HANDOFF_V1",
        "TAKARA_STORE_WHITE_LABEL_ORDER_V1",
        "takara-store-order-entry.js"
    )

    foreach ($Marker in $StoreSingleAppForbiddenClientMarkers) {
        if ($StoreSingleAppClientText.Contains($Marker)) {
            Err ("Store single-app reintroduce arquitectura transitoria: " + $Marker)
        } else {
            Ok ("Store single-app sin arquitectura transitoria: " + $Marker)
        }
    }
} else {
    Err "Falta assets/js/takara-store-public.js para validar arquitectura Store single-app"
}

if (Test-Path $DirectOrderEnginePath) {
    $DirectOrderEngineText = Read-Utf8 $DirectOrderEnginePath
    $DirectOrderForbiddenStoreMarkers = @(
        "setOrderStoreContextTransport",
        "setTransport: setOrderStoreContextTransport",
        "TAKARA_STORE_ORDER_ENTRY_V1"
    )

    foreach ($Marker in $DirectOrderForbiddenStoreMarkers) {
        if ($DirectOrderEngineText.Contains($Marker)) {
            Err ("Motor DIRECT reintroduce puente Store transitorio: " + $Marker)
        } else {
            Ok ("Motor DIRECT separado de puente Store transitorio: " + $Marker)
        }
    }
} else {
    Err "Falta assets/js/takara-pedido-web.js para validar separacion DIRECT/Store"
}
# TAKARA_STORE_SINGLE_APP_ARCHITECTURE_GUARD_V1 END
if ($PedidoText.Contains('<script src="assets/js/pedido.js"></script>')) { Err "pedido.html carga motor legado pedido.js" } else { Ok "pedido.html no carga motor legado pedido.js" }
if ($PedidoText.Contains("assets/js/takara-pedido-web.js") -and $PedidoText.Contains("data-takara-pedido-form") -and $PedidoText.Contains("data-takara-pedido-web-v1")) { Ok "pedido.html conserva motor Gmail actual" } else { Err "pedido.html no conserva motor Gmail actual" }
# TAKARA LEGACY ENGINE GUARDS END
    if ($PedidoText.Contains("takara-pedido-configurator.js")) { Err "pedido.html carga configurador experimental prohibido" } else { Ok "pedido.html no carga configurador experimental" }
}

$ForbiddenMarkers = @(
    "TAKARA_PEDIDO_ALREDEDOR_PREVIEW_INAMOVIBLE_2A_START",
    "TAKARA_PEDIDO_CABECERA_ALINEADA_2A1_START",
    "TAKARA_PEDIDO_CABECERA_FULLWIDTH_2A2_START",
    "TAKARA_PEDIDO_CABECERA_GRID_REAL_2A3_START",
    "TAKARA_PEDIDO_HERO_VERTICAL_PREMIUM_2A4_START",
    "TAKARA_PEDIDO_CONTACTO_BAJO_CONFIG_2A5_START",
    "TAKARA_PEDIDO_CONFIGURATOR_V1",
    "takara-pedido-configurator.js"
)

$ScannedTextFiles = @(Get-ChildItem $Project -Recurse -File -Include *.html,*.css,*.js,*.ts,*.vue,*.md,*.json,*.ps1 | Where-Object {
    $_.FullName -notmatch "\\.git\\" -and $_.FullName -notmatch "\\node_modules\\" -and $_.FullName -notmatch "\\dist\\"
})

$ProductionTextFiles = @($ScannedTextFiles | Where-Object {
    $_.FullName -notmatch "\\docs\\" -and $_.FullName -notmatch "\\tools\\" -and (
        $_.Extension -eq ".html" -or $_.Extension -eq ".css" -or $_.Extension -eq ".js" -or $_.Extension -eq ".ts" -or $_.Extension -eq ".vue" -or $_.Extension -eq ".json"
    )
})

foreach ($File in $ScannedTextFiles) {
    $Rel = Resolve-Path -Relative $File.FullName
    $Text = Read-Utf8 $File.FullName
    if ($Text.Length -gt 0 -and ([int][char]$Text[0]) -eq 65279) { Err ("BOM UTF-8 detectado en " + $Rel) }
    if (Has-Mojibake $Text) { Err ("Mojibake detectado en " + $Rel) }
}

foreach ($File in $ProductionTextFiles) {
    $Rel = Resolve-Path -Relative $File.FullName
    $Text = Read-Utf8 $File.FullName
    foreach ($Marker in $ForbiddenMarkers) {
        if ($Text.Contains($Marker)) { Err ("Marcador experimental prohibido en " + $Rel + ": " + $Marker) }
    }
}
Ok "Escaneo de encoding y marcadores completado"

$ForbiddenFiles = @(Get-ChildItem $Project -Recurse -File | Where-Object {
    $_.FullName -notmatch "\\.git\\" -and $_.FullName -notmatch "\\node_modules\\" -and (
        $_.Name -like "_takara_*.ps1" -or $_.Name -like "*.tmp" -or $_.Name -like "*.bak" -or $_.Name -like "*.old" -or $_.Name -like "*.orig" -or $_.Name -like "*.rej" -or $_.Name -like "*.patch"
    )
})

if ($ForbiddenFiles.Count -eq 0) {
    Ok "No hay archivos temporales prohibidos"
} else {
    foreach ($File in $ForbiddenFiles) { Err ("Archivo temporal/prohibido dentro del repo: " + $File.FullName) }
}

# COLLECT-ALL NATIVE VALIDATION
# Windows PowerShell 5.1 promotes native stderr records to PowerShell errors.
# With ErrorActionPreference=Stop that aborts the gate before LASTEXITCODE can
# be recorded. From this point, native validators are independent diagnostic
# checks: capture their output/exit code, accumulate Err entries and fail once
# at the end. This does not make any validation failure non-blocking.
$NativeErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = "Continue"

if (Test-Path "tools/validar_catalogo.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/validar_catalogo.py"
    py tools/validar_catalogo.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Catalogo valido" } else { Err "Fallo validar_catalogo.py" }
} else {
    Warn "No existe tools/validar_catalogo.py"
}

if (Test-Path "tools/takara_validar_datos_estructurados.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_datos_estructurados.py"
    py tools/takara_validar_datos_estructurados.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Datos estructurados de productos validos"
    } else {
        Err "Fallo takara_validar_datos_estructurados.py"
    }
} else {
    Err "No existe tools/takara_validar_datos_estructurados.py"
}

if (Test-Path "tools/takara_validar_web_hygiene.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_web_hygiene.py"
    py tools/takara_validar_web_hygiene.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Higiene web, 404 y sitemap validos"
    } else {
        Err "Fallo takara_validar_web_hygiene.py"
    }
} else {
    Err "No existe tools/takara_validar_web_hygiene.py"
}

if (Test-Path "tools/takara_validar_documentation_map.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_documentation_map.py"
    py tools/takara_validar_documentation_map.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Mapa de autoridad documental validado" }
    else { Err "Fallo takara_validar_documentation_map.py" }
} else {
    Err "No existe tools/takara_validar_documentation_map.py"
}

if (Test-Path "tools/takara_validar_assets.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_assets.py"
    py tools/takara_validar_assets.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Assets publicos sin peso muerto grande"
    } else {
        Err "Fallo takara_validar_assets.py"
    }
} else {
    Err "No existe tools/takara_validar_assets.py"
}

if (Test-Path "tools/takara_validar_order_idempotency.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_idempotency.py"
    py tools/takara_validar_order_idempotency.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Idempotencia de pedidos static validada"
    } else {
        Err "Fallo takara_validar_order_idempotency.py"
    }
} else {
    Err "No existe tools/takara_validar_order_idempotency.py"
}

if (Test-Path "tools/takara_validar_public_abuse_protection.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_public_abuse_protection.py"
    py tools/takara_validar_public_abuse_protection.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Proteccion anti-abuso publica static validada"
    } else {
        Err "Fallo takara_validar_public_abuse_protection.py"
    }
} else {
    Err "No existe tools/takara_validar_public_abuse_protection.py"
}

if (Test-Path "tools/takara_validar_contact_browser_ack.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_contact_browser_ack.py"
    py tools/takara_validar_contact_browser_ack.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "ACK causal e idempotencia de contacto validados"
    } else {
        Err "Fallo takara_validar_contact_browser_ack.py"
    }
} else {
    Err "No existe tools/takara_validar_contact_browser_ack.py"
}

if (Test-Path "tools/takara_validar_data_retention.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_data_retention.py"
    py tools/takara_validar_data_retention.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Politica de retencion de datos validada" }
    else { Err "Fallo takara_validar_data_retention.py" }
} else {
    Err "No existe tools/takara_validar_data_retention.py"
}

if (Test-Path "tools/takara_validar_github_governance.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_github_governance.py"
    py tools/takara_validar_github_governance.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Gobierno GitHub local validado" }
    else { Err "Fallo takara_validar_github_governance.py" }
} else {
    Err "No existe tools/takara_validar_github_governance.py"
}

if (Test-Path "tools/takara_validar_contact_service_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_contact_service_module.py"
    py tools/takara_validar_contact_service_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulo ContactService validado" }
    else { Err "Fallo takara_validar_contact_service_module.py" }
} else {
    Err "No existe tools/takara_validar_contact_service_module.py"
}

if (Test-Path "tools/takara_validar_order_media_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_media_module.py"
    py tools/takara_validar_order_media_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulos OrderMedia/DriveStorage validados" }
    else { Err "Fallo takara_validar_order_media_module.py" }
} else {
    Err "No existe tools/takara_validar_order_media_module.py"
}

if (Test-Path "tools/takara_validar_order_email_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_email_module.py"
    py tools/takara_validar_order_email_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulo OrderEmail validado" }
    else { Err "Fallo takara_validar_order_email_module.py" }
} else {
    Err "No existe tools/takara_validar_order_email_module.py"
}

if (Test-Path "tools/takara_validar_order_delivery_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_delivery_module.py"
    py tools/takara_validar_order_delivery_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulo OrderDelivery validado" }
    else { Err "Fallo takara_validar_order_delivery_module.py" }
} else {
    Err "No existe tools/takara_validar_order_delivery_module.py"
}

if (Test-Path "tools/takara_validar_order_normalization_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_normalization_module.py"
    py tools/takara_validar_order_normalization_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulo OrderNormalization validado" }
    else { Err "Fallo takara_validar_order_normalization_module.py" }
} else {
    Err "No existe tools/takara_validar_order_normalization_module.py"
}

if (Test-Path "tools/takara_validar_order_validation_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_validation_module.py"
    py tools/takara_validar_order_validation_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulo OrderValidation validado" }
    else { Err "Fallo takara_validar_order_validation_module.py" }
} else {
    Err "No existe tools/takara_validar_order_validation_module.py"
}

if (Test-Path "tools/takara_validar_code_composition_root.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_code_composition_root.py"
    py tools/takara_validar_code_composition_root.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Composition root Code.gs validado" }
    else { Err "Fallo takara_validar_code_composition_root.py" }
} else {
    Err "No existe tools/takara_validar_code_composition_root.py"
}

if (Test-Path "tools/takara_validar_runtime_helpers_module.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_runtime_helpers_module.py"
    py tools/takara_validar_runtime_helpers_module.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Modulo RuntimeHelpers validado" }
    else { Err "Fallo takara_validar_runtime_helpers_module.py" }
} else {
    Err "No existe tools/takara_validar_runtime_helpers_module.py"
}

if (Test-Path "tools/takara_validar_entrega_pedido.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_entrega_pedido.py"
    py tools/takara_validar_entrega_pedido.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Contrato de entrega, codigo postal, tarifas y servidor validos"
    } else {
        Err "Fallo takara_validar_entrega_pedido.py"
    }
} else {
    Err "No existe tools/takara_validar_entrega_pedido.py"
}

if (Test-Path "tools/takara_validar_contrato_v2.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_contrato_v2.py"
    py tools/takara_validar_contrato_v2.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Contrato V2 y ausencia de referencias activas obsoletas validados"
    } else {
        Err "Fallo takara_validar_contrato_v2.py"
    }
} else {
    Err "No existe tools/takara_validar_contrato_v2.py"
}

if (Test-Path "tools/takara_validar_deployment_state.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_deployment_state.py"
    py tools/takara_validar_deployment_state.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Estado mecanico de deployment validado"
    } else {
        Err "Fallo takara_validar_deployment_state.py"
    }
} else {
    Err "No existe tools/takara_validar_deployment_state.py"
}

if (Test-Path "tools/takara_validar_personalizacion_pedido.py") {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_personalizacion_pedido.py"
    py tools/takara_validar_personalizacion_pedido.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Contrato de personalizacion, payload, precio y correo valido"
    } else {
        Err "Fallo takara_validar_personalizacion_pedido.py"
    }
} else {
    Err "No existe tools/takara_validar_personalizacion_pedido.py"
}

$StoreRegistryValidatorPath = Join-Path $Project "tools/takara_validar_store_registry.py"

if (Test-Path $StoreRegistryValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_registry.py"
    py tools/takara_validar_store_registry.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Registry: dominio, application y adapter Sheets validados"
    } else {
        Err "Fallo takara_validar_store_registry.py"
    }
} else {
    Err "No existe tools/takara_validar_store_registry.py"
}

$StoreRuntimeValidatorPath = Join-Path $Project "tools/takara_validar_store_runtime.py"

if (Test-Path $StoreRuntimeValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_runtime.py"
    py tools/takara_validar_store_runtime.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Runtime: composition root y frontera Sheets validadas"
    } else {
        Err "Fallo takara_validar_store_runtime.py"
    }
} else {
    Err "No existe tools/takara_validar_store_runtime.py"
}

$StoreSetupValidatorPath = Join-Path $Project "tools/takara_validar_store_registry_setup.py"

if (Test-Path $StoreSetupValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_registry_setup.py"
    py tools/takara_validar_store_registry_setup.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Store Registry setup y health validados"
    } else {
        Err "Fallo takara_validar_store_registry_setup.py"
    }
} else {
    Err "No existe tools/takara_validar_store_registry_setup.py"
}

$StorePublicApiValidatorPath = Join-Path $Project "tools/takara_validar_store_public_api.py"

if (Test-Path $StorePublicApiValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_public_api.py"
    py tools/takara_validar_store_public_api.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Store Public API read-only validada" }
    else { Err "Fallo takara_validar_store_public_api.py" }
} else { Err "No existe tools/takara_validar_store_public_api.py" }

$StoreHttpValidatorPath = Join-Path $Project "tools/takara_validar_store_http_bridge.py"

if (Test-Path $StoreHttpValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_http_bridge.py"
    py tools/takara_validar_store_http_bridge.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Store HTTP bridge JSON/JSONP validado" }
    else { Err "Fallo takara_validar_store_http_bridge.py" }
} else { Err "No existe tools/takara_validar_store_http_bridge.py" }

$StoreF1ValidatorPath = Join-Path $Project "tools/takara_validar_store_backend_f1.py"

if (Test-Path $StoreF1ValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_backend_f1.py"
    py tools/takara_validar_store_backend_f1.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store F1 backend horizontal static validado"
    } else {
        Err "Fallo takara_validar_store_backend_f1.py"
    }
} else {
    Err "No existe tools/takara_validar_store_backend_f1.py"
}

$StoreF2AValidatorPath = Join-Path $Project "tools/takara_validar_store_public_f2a.py"

if (Test-Path $StoreF2AValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_public_f2a.py"
    py tools/takara_validar_store_public_f2a.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store F2A route, closed UI y client validados"
    } else {
        Err "Fallo takara_validar_store_public_f2a.py"
    }
} else {
    Err "No existe tools/takara_validar_store_public_f2a.py"
}

$SharedEndpointValidatorPath = Join-Path $Project "tools/takara_validar_shared_endpoint.py"

if (Test-Path $SharedEndpointValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_shared_endpoint.py"
    py tools/takara_validar_shared_endpoint.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Apps Script endpoint authority compartida validada"
    } else {
        Err "Fallo takara_validar_shared_endpoint.py"
    }
} else {
    Err "No existe tools/takara_validar_shared_endpoint.py"
}

$StoreQrContractValidatorPath = Join-Path $Project "tools/takara_validar_store_qr_contract.py"

if (Test-Path $StoreQrContractValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_qr_contract.py"
    py tools/takara_validar_store_qr_contract.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store QR URL V1 y separación Product/Store validados"
    } else {
        Err "Fallo takara_validar_store_qr_contract.py"
    }
} else {
    Err "No existe tools/takara_validar_store_qr_contract.py"
}

$StorePublicSystemValidatorPath = Join-Path $Project "tools/takara_validar_store_public_system.py"

if (Test-Path $StorePublicSystemValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_public_system.py"
    py tools/takara_validar_store_public_system.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Public SystemScenario F2D static validado"
    } else {
        Err "Fallo takara_validar_store_public_system.py"
    }
} else {
    Err "No existe tools/takara_validar_store_public_system.py"
}

$StorePublicReadinessValidatorPath = Join-Path $Project "tools/takara_validar_store_public_readiness.py"

if (Test-Path $StorePublicReadinessValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_public_readiness.py"
    py tools/takara_validar_store_public_readiness.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Public F2E readiness static validado"
    } else {
        Err "Fallo takara_validar_store_public_readiness.py"
    }
} else {
    Err "No existe tools/takara_validar_store_public_readiness.py"
}

$StorePublicF2ClosureValidatorPath = Join-Path $Project "tools/takara_validar_store_public_f2.py"

if (Test-Path $StorePublicF2ClosureValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_public_f2.py"
    py tools/takara_validar_store_public_f2.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Public F2 cumulative closure validado"
    } else {
        Err "Fallo takara_validar_store_public_f2.py"
    }
} else {
    Err "No existe tools/takara_validar_store_public_f2.py"
}

$OrderStoreContextValidatorPath = Join-Path $Project "tools/takara_validar_order_store_context.py"

if (Test-Path $OrderStoreContextValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_store_context.py"
    py tools/takara_validar_order_store_context.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3A StoreContext order transport static validado"
    } else {
        Err "Fallo takara_validar_order_store_context.py"
    }
} else {
    Err "No existe tools/takara_validar_order_store_context.py"
}

$StoreOrderResolutionValidatorPath = Join-Path $Project "tools/takara_validar_store_order_resolution.py"

if (Test-Path $StoreOrderResolutionValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_order_resolution.py"
    py tools/takara_validar_store_order_resolution.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3B authoritative Store order resolution static validado"
    } else {
        Err "Fallo takara_validar_store_order_resolution.py"
    }
} else {
    Err "No existe tools/takara_validar_store_order_resolution.py"
}

$OrderAttributionValidatorPath = Join-Path $Project "tools/takara_validar_order_attribution.py"

if (Test-Path $OrderAttributionValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_attribution.py"
    py tools/takara_validar_order_attribution.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3C authoritative DIRECT/STORE attribution static validado"
    } else {
        Err "Fallo takara_validar_order_attribution.py"
    }
} else {
    Err "No existe tools/takara_validar_order_attribution.py"
}

$OrderAttributionFlowValidatorPath = Join-Path $Project "tools/takara_validar_order_attribution_flow.py"

if (Test-Path $OrderAttributionFlowValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_attribution_flow.py"
    py tools/takara_validar_order_attribution_flow.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3D real doPost attribution wiring static validado"
    } else {
        Err "Fallo takara_validar_order_attribution_flow.py"
    }
} else {
    Err "No existe tools/takara_validar_order_attribution_flow.py"
}

$StoreF5CDeploymentPreflightPath = Join-Path $Project "tools/takara_validar_store_f5c_deployment_preflight.py"

if (Test-Path $StoreF5CDeploymentPreflightPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_f5c_deployment_preflight.py"
    py tools/takara_validar_store_f5c_deployment_preflight.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F5C Store deployment candidate/preflight validado" } else { Err "Fallo takara_validar_store_f5c_deployment_preflight.py" }
} else {
    Err "No existe tools/takara_validar_store_f5c_deployment_preflight.py"
}

$StoreF5BAdminRouteValidatorPath = Join-Path $Project "tools/takara_validar_store_f5b_admin_route.py"

if (Test-Path $StoreF5BAdminRouteValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_f5b_admin_route.py"
    py tools/takara_validar_store_f5b_admin_route.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F5B Store Admin GET route static validado" } else { Err "Fallo takara_validar_store_f5b_admin_route.py" }
} else {
    Err "No existe tools/takara_validar_store_f5b_admin_route.py"
}

$StoreF5ARouteAuthorityValidatorPath = Join-Path $Project "tools/takara_validar_store_f5a_route_authority.py"

if (Test-Path $StoreF5ARouteAuthorityValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_f5a_route_authority.py"
    py tools/takara_validar_store_f5a_route_authority.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F5A Store route/deployment authority reconciliado" } else { Err "Fallo takara_validar_store_f5a_route_authority.py" }
} else {
    Err "No existe tools/takara_validar_store_f5a_route_authority.py"
}

$StoreAdminPhaseF4ValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_phase_f4.py"

if (Test-Path $StoreAdminPhaseF4ValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_phase_f4.py"
    py tools/takara_validar_store_admin_phase_f4.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4G Store Admin phase closure static validado" } else { Err "Fallo takara_validar_store_admin_phase_f4.py" }
} else {
    Err "No existe tools/takara_validar_store_admin_phase_f4.py"
}

$StoreAdminSystemF4FValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_system_f4f.py"

if (Test-Path $StoreAdminSystemF4FValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_system_f4f.py"
    py tools/takara_validar_store_admin_system_f4f.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4F Store Admin deployment/SystemScenario static validado" } else { Err "Fallo takara_validar_store_admin_system_f4f.py" }
} else {
    Err "No existe tools/takara_validar_store_admin_system_f4f.py"
}

$StoreAdminLifecycleValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_lifecycle.py"

if (Test-Path $StoreAdminLifecycleValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_lifecycle.py"
    py tools/takara_validar_store_admin_lifecycle.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4E Store Admin lifecycle static validado" } else { Err "Fallo takara_validar_store_admin_lifecycle.py" }
} else {
    Err "No existe tools/takara_validar_store_admin_lifecycle.py"
}

$StoreAdminWriteValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_write.py"

if (Test-Path $StoreAdminWriteValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_write.py"
    py tools/takara_validar_store_admin_write.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4D Store Admin write static validado" } else { Err "Fallo takara_validar_store_admin_write.py" }
} else {
    Err "No existe tools/takara_validar_store_admin_write.py"
}

$StoreAdminUiValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_ui.py"

if (Test-Path $StoreAdminUiValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_ui.py"
    py tools/takara_validar_store_admin_ui.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F4C tangible Store Admin UI static validado"
    } else {
        Err "Fallo takara_validar_store_admin_ui.py"
    }
} else {
    Err "No existe tools/takara_validar_store_admin_ui.py"
}

$StoreAdminPreviewPath = Join-Path $Project "tools/takara_store_admin_preview.ps1"

if (Test-Path $StoreAdminPreviewPath) {
    Log-Line ""
    Log-Line "[RUN] powershell takara_store_admin_preview.ps1 -ValidateOnly"

    powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $StoreAdminPreviewPath `
        -Repo $Project `
        -ValidateOnly 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F4C Store Admin preview local executable validado"
    } else {
        Err "Fallo takara_store_admin_preview.ps1 -ValidateOnly"
    }
} else {
    Err "No existe tools/takara_store_admin_preview.ps1"
}

$StoreAdminReadValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_read.py"

if (Test-Path $StoreAdminReadValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_read.py"
    py tools/takara_validar_store_admin_read.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4B Store Admin read static validado" } else { Err "Fallo takara_validar_store_admin_read.py" }
} else {
    Err "No existe tools/takara_validar_store_admin_read.py"
}

$StoreAdminAccessValidatorPath = Join-Path $Project "tools/takara_validar_store_admin_access.py"

if (Test-Path $StoreAdminAccessValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_store_admin_access.py"
    py tools/takara_validar_store_admin_access.py 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4A Store Admin access static validado" } else { Err "Fallo takara_validar_store_admin_access.py" }
} else {
    Err "No existe tools/takara_validar_store_admin_access.py"
}

$OrderPhaseF3ValidatorPath = Join-Path $Project "tools/takara_validar_order_phase_f3.py"

if (Test-Path $OrderPhaseF3ValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_phase_f3.py"
    py tools/takara_validar_order_phase_f3.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3G cumulative Order Attribution phase closure validado"
    } else {
        Err "Fallo takara_validar_order_phase_f3.py"
    }
} else {
    Err "No existe tools/takara_validar_order_phase_f3.py"
}

$OrderSystemF3FValidatorPath = Join-Path $Project "tools/takara_validar_order_system_f3f.py"

if (Test-Path $OrderSystemF3FValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_system_f3f.py"
    py tools/takara_validar_order_system_f3f.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3F order SystemScenario static validado"
    } else {
        Err "Fallo takara_validar_order_system_f3f.py"
    }
} else {
    Err "No existe tools/takara_validar_order_system_f3f.py"
}

$OrderDownstreamHandoffValidatorPath = Join-Path $Project "tools/takara_validar_order_downstream_handoff.py"

if (Test-Path $OrderDownstreamHandoffValidatorPath) {
    Log-Line ""
    Log-Line "[RUN] py tools/takara_validar_order_downstream_handoff.py"
    py tools/takara_validar_order_downstream_handoff.py 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3E downstream attribution handoff static validado"
    } else {
        Err "Fallo takara_validar_order_downstream_handoff.py"
    }
} else {
    Err "No existe tools/takara_validar_order_downstream_handoff.py"
}

$NodeCommand = Get-Command node -ErrorAction SilentlyContinue
if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_f5b_admin_route.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_f5b_admin_route.js"
    node tools/takara_test_store_f5b_admin_route.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F5B Store Admin GET route functional validado" } else { Err "Fallo takara_test_store_f5b_admin_route.js" }
} else {
    Err "No se pudo ejecutar F5B Store Admin GET route"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_phase_f4.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_phase_f4.js"
    node tools/takara_test_store_admin_phase_f4.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4G Store Admin cumulative phase closure validado" } else { Err "Fallo takara_test_store_admin_phase_f4.js" }
} else {
    Err "No se pudo ejecutar F4G Store Admin phase closure"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_system_f4f.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_system_f4f.js"
    node tools/takara_test_store_admin_system_f4f.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4F Store Admin deployment/SystemScenario functional validado" } else { Err "Fallo takara_test_store_admin_system_f4f.js" }
} else {
    Err "No se pudo ejecutar F4F Store Admin SystemScenario"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_lifecycle.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_lifecycle.js"
    node tools/takara_test_store_admin_lifecycle.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4E Store Admin lifecycle functional validado" } else { Err "Fallo takara_test_store_admin_lifecycle.js" }
} else {
    Err "No se pudo ejecutar F4E Store Admin lifecycle test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_write.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_write.js"
    node tools/takara_test_store_admin_write.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4D Store Admin write functional validado" } else { Err "Fallo takara_test_store_admin_write.js" }
} else {
    Err "No se pudo ejecutar F4D Store Admin write test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_ui.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_ui.js"
    node tools/takara_test_store_admin_ui.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F4C tangible Store Admin UI functional validado"
    } else {
        Err "Fallo takara_test_store_admin_ui.js"
    }
} else {
    Err "No se pudo ejecutar F4C Store Admin UI test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_read.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_read.js"
    node tools/takara_test_store_admin_read.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4B Store Admin read functional validado" } else { Err "Fallo takara_test_store_admin_read.js" }
} else {
    Err "No se pudo ejecutar F4B Store Admin read test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_admin_access.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_admin_access.js"
    node tools/takara_test_store_admin_access.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "F4A Store Admin access functional validado" } else { Err "Fallo takara_test_store_admin_access.js" }
} else {
    Err "No se pudo ejecutar F4A Store Admin access test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_system_f3f.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_system_f3f.js"
    node tools/takara_test_order_system_f3f.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3F order SystemScenario horizontal validado"
    } else {
        Err "Fallo takara_test_order_system_f3f.js"
    }
} else {
    Err "No se pudo ejecutar F3F order SystemScenario"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_downstream_handoff.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_downstream_handoff.js"
    node tools/takara_test_order_downstream_handoff.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3E downstream attribution handoff functional validado"
    } else {
        Err "Fallo takara_test_order_downstream_handoff.js"
    }
} else {
    Err "No se pudo ejecutar F3E downstream handoff test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_attribution_flow.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_attribution_flow.js"
    node tools/takara_test_order_attribution_flow.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3D real doPost attribution wiring functional validado"
    } else {
        Err "Fallo takara_test_order_attribution_flow.js"
    }
} else {
    Err "No se pudo ejecutar F3D doPost attribution flow test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_attribution.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_attribution.js"
    node tools/takara_test_order_attribution.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3C authoritative DIRECT/STORE attribution functional validado"
    } else {
        Err "Fallo takara_test_order_attribution.js"
    }
} else {
    Err "No se pudo ejecutar F3C order attribution test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_order_resolution.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_order_resolution.js"
    node tools/takara_test_store_order_resolution.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3B authoritative Store order resolution functional validado"
    } else {
        Err "Fallo takara_test_store_order_resolution.js"
    }
} else {
    Err "No se pudo ejecutar F3B Store order resolution test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_browser_transport.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_browser_transport.js"
    node tools/takara_test_order_browser_transport.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "ACK navegador correlacionado y fail-closed validado"
    } else {
        Err "Fallo takara_test_order_browser_transport.js"
    }
} else {
    Err "No se pudo ejecutar el test causal de ACK navegador"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_store_context.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_store_context.js"
    node tools/takara_test_order_store_context.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "F3A StoreContext order transport functional validado"
    } else {
        Err "Fallo takara_test_order_store_context.js"
    }
} else {
    Err "No se pudo ejecutar F3A StoreContext order test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_public_readiness.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_public_readiness.js"
    node tools/takara_test_store_public_readiness.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Public F2E accessibility/closed-flow validado"
    } else {
        Err "Fallo takara_test_store_public_readiness.js"
    }
} else {
    Err "No se pudo ejecutar Store Public F2E readiness test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_public_system.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_public_system.js"
    node tools/takara_test_store_public_system.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Public SystemScenario F2D horizontal validado"
    } else {
        Err "Fallo takara_test_store_public_system.js"
    }
} else {
    Err "No se pudo ejecutar Store Public SystemScenario F2D"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_qr_contract.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_qr_contract.js"
    node tools/takara_test_store_qr_contract.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store QR physical URL contract validado"
    } else {
        Err "Fallo takara_test_store_qr_contract.js"
    }
} else {
    Err "No se pudo ejecutar Store QR contract test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_shared_endpoint.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_shared_endpoint.js"
    node tools/takara_test_shared_endpoint.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Apps Script endpoint compartido en Pedido y Store"
    } else {
        Err "Fallo takara_test_shared_endpoint.js"
    }
} else {
    Err "No se pudo ejecutar shared endpoint test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_idempotency.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_idempotency.js"
    node tools/takara_test_order_idempotency.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Idempotencia de pedidos unit validada" }
    else { Err "Fallo takara_test_order_idempotency.js" }
} else {
    Err "No se pudo ejecutar order idempotency unit test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_idempotency_flow.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_idempotency_flow.js"
    node tools/takara_test_order_idempotency_flow.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Idempotencia horizontal de pedidos validada" }
    else { Err "Fallo takara_test_order_idempotency_flow.js" }
} else {
    Err "No se pudo ejecutar order idempotency flow test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_public_abuse_protection.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_public_abuse_protection.js"
    node tools/takara_test_public_abuse_protection.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Proteccion anti-abuso publica unit validada" }
    else { Err "Fallo takara_test_public_abuse_protection.js" }
} else {
    Err "No se pudo ejecutar public abuse protection unit test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_public_abuse_flow.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_public_abuse_flow.js"
    node tools/takara_test_public_abuse_flow.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Proteccion anti-abuso publica horizontal validada" }
    else { Err "Fallo takara_test_public_abuse_flow.js" }
} else {
    Err "No se pudo ejecutar public abuse flow test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_contact_browser_transport.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_contact_browser_transport.js"
    node tools/takara_test_contact_browser_transport.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Transporte causal de contacto validado" }
    else { Err "Fallo takara_test_contact_browser_transport.js" }
} else {
    Err "No se pudo ejecutar contact browser transport test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_contact_idempotency.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_contact_idempotency.js"
    node tools/takara_test_contact_idempotency.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Idempotencia de contacto validada" }
    else { Err "Fallo takara_test_contact_idempotency.js" }
} else {
    Err "No se pudo ejecutar contact idempotency test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_data_retention.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_data_retention.js"
    node tools/takara_test_data_retention.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Retencion de datos funcional validada" }
    else { Err "Fallo takara_test_data_retention.js" }
} else {
    Err "No se pudo ejecutar data retention test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_contact_endpoint.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_contact_endpoint.js"
    node tools/takara_test_contact_endpoint.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Contacto consume la autoridad canonica del endpoint Apps Script"
    } else {
        Err "Fallo takara_test_contact_endpoint.js"
    }
} else {
    Err "No se pudo ejecutar contact endpoint authority test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_public_client.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_public_client.js"
    node tools/takara_test_store_public_client.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store F2A client JSONP fail-closed validado"
    } else {
        Err "Fallo takara_test_store_public_client.js"
    }
} else {
    Err "No se pudo ejecutar Store F2A client test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_backend_f1.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_backend_f1.js"
    node tools/takara_test_store_backend_f1.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store F1 backend horizontal funcional validado"
    } else {
        Err "Fallo takara_test_store_backend_f1.js"
    }
} else {
    Err "No se pudo ejecutar Store F1 horizontal test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_http_bridge.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_http_bridge.js"
    node tools/takara_test_store_http_bridge.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Store HTTP bridge y callback injection validados" }
    else { Err "Fallo takara_test_store_http_bridge.js" }
} else { Err "No se pudo ejecutar Store HTTP bridge test" }

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_public_api.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_public_api.js"
    node tools/takara_test_store_public_api.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) { Ok "Store Public API fail-closed validada" }
    else { Err "Fallo takara_test_store_public_api.js" }
} else { Err "No se pudo ejecutar Store Public API test" }

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_registry_setup.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_registry_setup.js"
    node tools/takara_test_store_registry_setup.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Store Registry setup idempotente validado"
    } else {
        Err "Fallo takara_test_store_registry_setup.js"
    }
} else {
    Err "No se pudo ejecutar Store Registry setup test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_registry_protection.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_registry_protection.js"
    node tools/takara_test_store_registry_protection.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Store Registry snapshot de recuperacion validado"
    } else {
        Err "Fallo takara_test_store_registry_protection.js"
    }
} else {
    Err "No se pudo ejecutar Store Registry protection test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_branding.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_branding.js"
    node tools/takara_test_store_branding.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Store branding nombre/logo/ambos validado"
    } else {
        Err "Fallo takara_test_store_branding.js"
    }
} else {
    Err "No se pudo ejecutar Store branding test"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_runtime_integration.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_runtime_integration.js"
    node tools/takara_test_store_runtime_integration.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Runtime + Sheets adapter integrados"
    } else {
        Err "Fallo takara_test_store_runtime_integration.js"
    }
} else {
    Err "No se pudo ejecutar integración Store Runtime"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_store_registry.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_store_registry.js"
    node tools/takara_test_store_registry.js 2>&1 | ForEach-Object { Log-Line $_ }

    if ($LASTEXITCODE -eq 0) {
        Ok "Store Registry core funcional validado"
    } else {
        Err "Fallo takara_test_store_registry.js"
    }
} else {
    Err "No se pudo ejecutar la prueba funcional Store Registry"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_order_contract_v2.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_order_contract_v2.js ."
    node tools/takara_test_order_contract_v2.js . 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Payload, snapshot, correo V2 y rechazos de manipulacion validados"
    } else {
        Err "Fallo takara_test_order_contract_v2.js"
    }
} else {
    Err "No se pudo ejecutar la prueba de contrato V2"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_transition_v1_v2.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_transition_v1_v2.js"
    node tools/takara_test_transition_v1_v2.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Puente temporal V1/V2 y despliegue backend-first validados"
    } else {
        Err "Fallo takara_test_transition_v1_v2.js"
    }
} else {
    Err "No se pudo ejecutar la prueba de transición V1/V2"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_entrega_pedido.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_entrega_pedido.js"
    node tools/takara_test_entrega_pedido.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Entrega, totales, correos y proteccion contra manipulacion validados"
    } else {
        Err "Fallo takara_test_entrega_pedido.js"
    }
} else {
    Err "No se pudo ejecutar la prueba contractual de entrega"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_personalizacion_pedido.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_personalizacion_pedido.js"
    node tools/takara_test_personalizacion_pedido.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Prueba funcional de personalizacion y cuatro correos superada"
    } else {
        Err "Fallo takara_test_personalizacion_pedido.js"
    }
} else {
    Warn "Node.js no disponible; se conserva la validacion contractual Python obligatoria"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_ficha_visual_pedido.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_ficha_visual_pedido.js"
    node tools/takara_test_ficha_visual_pedido.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Ficha visual, Drive y ambos correos validados"
    } else {
        Err "Fallo takara_test_ficha_visual_pedido.js"
    }
} else {
    Err "No se pudo ejecutar la prueba contractual de ficha visual"
}

if ($null -ne $NodeCommand -and (Test-Path "tools/takara_test_seguridad_foto_pedido.js")) {
    Log-Line ""
    Log-Line "[RUN] node tools/takara_test_seguridad_foto_pedido.js"
    node tools/takara_test_seguridad_foto_pedido.js 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Foto obligatoria y bypasses del pedido validados"
    } else {
        Err "Fallo takara_test_seguridad_foto_pedido.js"
    }
} else {
    Err "No se pudo ejecutar la prueba de seguridad de la foto"
}

Log-Line ""
Log-Line "[RUN] git diff --check"
$OldErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$GitDiffOutput = @(git diff --check 2>&1)
$GitDiffExitCode = $LASTEXITCODE
$ErrorActionPreference = $OldErrorActionPreference
foreach ($Line in $GitDiffOutput) { Log-Line ([string]$Line) }
if ($GitDiffExitCode -eq 0) { Ok "git diff --check OK" } else { Err "git diff --check detecto problemas" }

$Status = @(git status --short)
Log-Line ""
Log-Line "============================================================"
Log-Line " GIT STATUS"
Log-Line "============================================================"
if ($Status.Count -eq 0) {
    Ok "Working tree limpio"
} else {
    foreach ($Line in $Status) { Log-Line $Line }
    if ($Mode -in @("precommit", "prepush")) { Warn "Hay cambios pendientes. Revisar diff y aniadir archivos concretos, nunca git add punto." } else { Warn "Working tree con cambios. Revisar antes de commit." }
}

# TAKARA_PUBLIC_REPO_AUDIT_INTEGRATION_V1
$TakaraPublicAudit = Join-Path $PSScriptRoot "takara_public_repo_audit.ps1"
Log-Line ""
if (Test-Path $TakaraPublicAudit) {
    Log-Line "[RUN] powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/takara_public_repo_audit.ps1"
    powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $TakaraPublicAudit `
        -Project $Project 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Auditoria publica del repositorio validada"
    } else {
        Err "Fallo takara_public_repo_audit.ps1"
    }
} else {
    Err "Falta tools/takara_public_repo_audit.ps1"
}
# /TAKARA_PUBLIC_REPO_AUDIT_INTEGRATION_V1

# TAKARA_APPS_SCRIPT_VALIDATION_INTEGRATION_V1
Log-Line ""
$TakaraToolsDir = Split-Path -Parent $PSCommandPath
$TakaraAppsValidator = Join-Path $TakaraToolsDir "takara_validar_apps_script.ps1"
if (Test-Path $TakaraAppsValidator) {
    Log-Line "[RUN] powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/takara_validar_apps_script.ps1"
    powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $TakaraAppsValidator `
        -Project $Project 2>&1 | ForEach-Object { Log-Line $_ }
    if ($LASTEXITCODE -eq 0) {
        Ok "Apps Script validation validada"
    } else {
        Err "Fallo takara_validar_apps_script.ps1"
    }
} else {
    Err "Falta tools/takara_validar_apps_script.ps1"
}
# /TAKARA_APPS_SCRIPT_VALIDATION_INTEGRATION_V1

# Restore strict runner behavior after all independent native diagnostics.
$ErrorActionPreference = $NativeErrorActionPreference

Log-Line ""
Log-Line "============================================================"
Log-Line " RESULTADO QUALITY GATE"
Log-Line "============================================================"
Log-Line ("OK: " + $Checks.Count)
Log-Line ("WARN: " + $Warnings.Count)
Log-Line ("ERROR: " + $Errors.Count)
Log-Line ("TXT: " + $ReportTxt)

if ($Errors.Count -gt 0) {
    Log-Line ""
    Log-Line "============================================================"
    Log-Line " ERRORES ACUMULADOS"
    Log-Line "============================================================"
    $ErrorIndex = 1
    foreach ($ErrorText in $Errors) {
        Log-Line (("{0}. {1}" -f $ErrorIndex, $ErrorText))
        $ErrorIndex += 1
    }
    Log-Line "[TAKARA_QUALITY_GATE_FAIL]"
    exit 1
}

Log-Line "[TAKARA_QUALITY_GATE_OK]"
exit 0
