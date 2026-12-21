# P26 · Contador agregado de visitas

## Alcance

- Servicio Apps Script nuevo y aislado `Takara 3D Visitas`; Cloudflare y PostHog no intervienen en las nuevas visitas.
- Cinco páginas Takara: inicio, productos, contacto, pedido directo y QR.
- Una apertura por tienda ACTIVE y carga, usando la referencia pública de la tienda.
- La URL del nuevo contador muestra total, web, tiendas y cada tienda; el panel antiguo de PostHog conserva solo sus datos históricos.
- Son aperturas, no personas únicas ni pedidos recibidos. Una recarga suma otra apertura.
- No se envían fotos, formularios, importes, datos de contacto, URL completa ni ubicación. El servidor guarda solo sumas y nombres públicos de tienda.

## Seguridad del flujo

- La petición de estadísticas es independiente, asíncrona y sus errores se ignoran. No afecta a la preparación o envío del pedido.
- El pedido embebido no se cuenta como apertura web; la tienda se cuenta solo tras el estado ACTIVE.
- No usa SDK externo, cookies, localStorage ni sessionStorage; no hay identificador de visitante.
- Los scripts de pedidos, su Apps Script y los correos permanecen sin cambios.

## Verificación

1. Probar en navegador las cargas de web, tienda ACTIVE, tienda inválida e iframe con la red del contador interceptada; comprobar la ausencia de datos de pedido en cada petición.
2. Publicar web de forma reversible desde la versión remota verificada. Comprobar la recepción de una apertura real de web y una de tienda sin realizar pedidos de prueba en producción.
3. El contador Google público empieza a contar desde esta publicación. Sus cifras no se suman a los eventos históricos de PostHog.

## Reversión

Desactivar `enabled` o revertir el commit web mediante un nuevo commit. El servicio de visitas puede quedar sin uso; no cambiar Apps Script de pedidos.

## Lectura privada (produccion desde 2026-12-21)

El contador tiene fuente independiente en apps-script/takara-audience-counter.
No se modifica el contrato publico de captura, sus propiedades historicas,
la zona Europe/Madrid ni los 30 dias de detalle. PostHog sigue separado.
La lectura GET/JSONP anterior queda deshabilitada en v8.
El panel privado llama a getStoreAdminUiCounterSnapshot por google.script.run;
el servidor comprueba el propietario antes de cualquier acceso a la clave o red,
y solicita readSnapshot por POST al endpoint fijo del contador. La clave no
viaja al navegador, URL, repositorio, informes ni mensajes de error.
Las aperturas publicas siguen sin autenticar: no equivalen a visitantes
unicos ni protegen por si solas frente a inflado deliberado.

### Promocion y reversibilidad

1. Quality Gate prepush completo, diff contra versiones LIVE, manifiestos y
   endpoints verificados. Conservar punteros y fuentes de ambas versiones.
2. En ambos proyectos Apps Script configurar la misma propiedad privada
   TAKARA_VISITS_READ_KEY: 32 bytes aleatorios codificados en 64 caracteres
   hexadecimales minusculos. Usar los ajustes privados del proyecto, nunca
   una fuente, comando registrado o archivo de respaldo con la clave.
3. Obtener autorizacion explicita para push y despliegue. Antes de promover,
   probar la lectura autenticada y el contrato de captura en LAB aislado.
4. Promover de forma coordinada el contador y el backend principal sin
   alterar sus identificadores ni politicas de acceso. Para evitar una
   bifurcacion temporal del protocolo, se recomienda una ventana breve
   autorizada solo para la lectura del panel; la captura y los pedidos
   deben permanecer operativos. No reintroducir la clave anterior en fuente.
5. Validar GET de salud, rechazo de lectura anonima y clave incorrecta,
   lectura de propietario, datos agregados y CSV, navegacion Admin, capturas
   publicas y contrato de pedidos. Confirmar que no se han reiniciado totales.
6. Si falla la lectura, conservar capturas y corregir el puente. Si hubiera
   regresion de captura o pedidos, revertir el puntero afectado a su version
   previa verificada; la vuelta del contador 7 reabre la lectura antigua
   y debe considerarse una incidencia de seguridad hasta su nueva promocion.
   No borrar propiedades ni datos. Actualizar deployment-state solo tras
   verificacion LIVE, y documentar los punteros resultantes.

El deployment antiguo v1 del contador es independiente de la ruta activa;
no retirarlo sin verificar consumidores. El deployment Admin restringido
conserva su politica y puntero hasta una promocion expresamente autorizada.

### Estado LIVE 2026-12-21

- Contador v8 y PUBLIC v55 activos; ADMIN v36 intacto.
- Fuentes inmutables verificadas: 2/2 y 40/40, sin diferencias normalizando finales de linea.
- Salud HTTP 200 en ambos servicios; lectura sin clave y con clave incorrecta denegadas.
- El propietario confirma que el panel muestra estadisticas historicas.
- No se han generado pedidos ni visitas sinteticas. CSV y flujos completos de pedido probados en LAB, no en produccion. No se dispone de una comparacion numerica LIVE antes/despues de los totales.
