# Despliegue Takara 3D Web

Este documento define el **estado y el procedimiento de despliegue vigentes**.
La historia de promociones anteriores vive en Git y no actúa como autoridad actual.

## Autoridad de estado

La autoridad mecánica del repositorio es `config/deployment-state.json`.

La autoridad sobre la versión realmente publicada es la respuesta GET del
endpoint productivo. Antes de cualquier promoción debe verificarse mediante GET
del endpoint canónico y comprobar específicamente el campo JSON `script`.

La documentación describe el estado; nunca sustituye esa comprobación live.

## Estado actual

- Web pública: GitHub Pages.
- Repositorio público y GitHub Pages gratuito. Mantener Pages con un repositorio
  privado requiere un plan compatible, como GitHub Pro.
- Publicación desde `main` y raíz mediante Jekyll. `_config.yml` excluye backend,
  documentación, pruebas y configuración interna; el Quality Gate comprueba ese límite.
- Dominio público: `https://takara3d.es/`.
- Endpoint authority: `assets/js/takara-config.js`.
- Servicio backend: `Takara Pedidos Web`.
- Servicio: `TAKARA_PEDIDO_WEB_V2`.
- Script LIVE: `TAKARA_PEDIDOS_WEB_APPS_SCRIPT_V1_21_0_MULTI_PRODUCT`.
- Script local: `TAKARA_PEDIDOS_WEB_APPS_SCRIPT_V1_21_0_MULTI_PRODUCT` (versión coincidente con LIVE verificado).
- Deployment PUBLIC: misma URL canónica; versión inmutable 54 registrada en `config/deployment-state.json`. ADMIN conserva su deployment independiente.
- Estado observado por GET: `online`.
- Última verificación live registrada: `2026-12-21`.

La promoción del 2026-11-06 publica pedidos por artículos y el correo premium,
conservando los contratos V1/V2. El campo `version` del GET conserva la plantilla
base `TAKARA_PEDIDO_WEB_V2` por compatibilidad; `script` identifica V1.21.0 y
`payload_versions` anuncia V1, V2 y V3. La plantilla efectiva de cada pedido V3
es `TAKARA_PEDIDO_WEB_V3`. No se cambia el endpoint ni el deployment ADMIN.
La versión anterior PUBLIC V1.20.0, inmutable 38, queda disponible para rollback.

La promoción del 2026-12-21 (PUBLIC 54) parte de la versión 53 inmutable:
solo modifica OrderItemsEmailLayout.gs para destacar el consentimiento de publicación en el correo interno V3. Los otros 38 archivos productivos y el deployment ADMIN se conservan. Rollback inmediato: PUBLIC 53.

La coincidencia del identificador script no implica paridad completa de fuentes. La reconciliación de cambios preexistentes de Admin y estadísticas permanece pendiente de retirar secretos de lectura del código. No desplegar el backend completo desde este repositorio hasta certificar dicha paridad.

## Contratos activos

- `TAKARA_WEB_ORDER_PAYLOAD_V3` (marcos, cajas y pedidos mixtos)
- `TAKARA_WEB_ORDER_PAYLOAD_V2` (compatibilidad)
- `TAKARA_ORDER_SNAPSHOT_V2`
- `TAKARA_PEDIDO_WEB_V2`
- `TAKARA_DELIVERY_V2_POSTAL_AUTOMATIC`
- `TAKARA_ORDER_BROWSER_POSTMESSAGE_V1`
- `TAKARA_ORDER_IDEMPOTENCY_V1` (desplegado en PUBLIC)
- `TAKARA_PUBLIC_ABUSE_GUARD_V1` (desplegado en PUBLIC)
- `TAKARA_STORE_CONTEXT_V1`

El backend mantiene la compatibilidad V1 deliberada que todavía tenga consumidor
conocido, pero V2 es la ruta primaria. Un payload que declara V2 y es inválido
falla cerrado; nunca degrada silenciosamente a V1.

## Topología Apps Script

Store, pedido y contacto reutilizan el mismo proyecto Apps Script y las mismas
autoridades de dominio. No existe un segundo backend, Registry ni repositorio
Sheets paralelo.

Puede haber recursos de despliegue distintos dentro del mismo proyecto:

- **PUBLIC deployment**: atiende pedido, contacto y Store Public.
- **ADMIN deployment**: expone Store Admin con política de acceso restringida.

Para Admin:

- `executeAs` debe ser `USER_ACCESSING`;
- `access` debe ser `MYSELF`;
- `USER_DEPLOYING` is forbidden for Admin;
- `ANYONE_ANONYMOUS` is forbidden for Admin;
- the deployer must equal the configured Store Admin owner;
- una denegación Admin nunca puede degradar a Store Public.

## Store

QR canónico nuevo:

https://takara3d.es/tienda/<store_slug>

La entrada V1 https://takara3d.es/tienda/?s=<store_public_code> permanece operativa
para no romper enlaces o QR emitidos.

GitHub Pages no ofrece rewrites dinámicos. 404.html actúa únicamente para paths
/tienda/<store_slug> canónicos y los lleva al bootstrap interno por slug; el cliente
restaura la URL bonita después de resolver. No se crea HTML ni deploy por Store.

Store Public usa el endpoint de assets/js/takara-config.js. Backend resuelve slug o
store_public_code legacy contra el mismo Registry y devuelve el store_ref canónico.
store_id nunca forma parte del QR.

## Regla de promoción

Repositorio y despliegue son operaciones independientes.

Antes de un push:

1. `git status --short`.
2. `git diff --check`.
3. Quality Gate `prepush` sin errores.
4. revisión del diff exacto.
5. aprobación explícita de la operación de push.

Antes de un despliegue Apps Script:

1. certificar el candidato local;
2. verificar por GET la versión LIVE actual;
3. comprobar que el actor y la política del deployment son los esperados;
4. desplegar sólo con autorización explícita;
5. repetir GET y E2E después de la promoción.

Un commit o un push **no constituyen un despliegue del backend**.

### Pedidos por artículos

V3 de `ORDER_ITEMS_CONTRACT.md` usa los mismos servicios, Drive y ledger. El
navegador público permite enviar artículos mixtos una vez desplegado el backend.
En localhost se conserva la simulación sin efectos externos. Los perfiles LAN
con correo real son pruebas temporales y no forman parte de GitHub Pages.
La promoción exige el candidato completo, verificación GET y ACK y QA prepush.

## Verificación posterior

Tras una promoción deben comprobarse como mínimo:

- GET de salud y `script` publicado;
- ACK navegador de pedido;
- Store Public ACTIVE/INACTIVE fail-closed;
- autorización Store Admin;
- atribución autoritativa DIRECT/STORE;
- ausencia de cambio inesperado del endpoint público.

## Informes y evidencia

Los informes del Quality Gate se guardan fuera del repositorio.

Las evidencias históricas de fases F5 anteriores se conservan en el historial Git.
No deben copiarse al documento de estado actual si contradicen una promoción
posterior.

## Regla de seguridad

El repositorio público no almacena credenciales, tokens, datos de clientes ni
identificadores operativos privados que no sean necesarios para ejecutar la web.
Las políticas detalladas viven en `docs/PUBLIC_REPO_POLICY.md`.
