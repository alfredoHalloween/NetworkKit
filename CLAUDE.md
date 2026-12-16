# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

NetworkKit es un paquete Swift (SPM): un cliente HTTP ligero sobre `URLSession`, basado en `async/await` y sin dependencias de terceros. Requiere Swift 6.2, iOS 17 o macOS 14. El código, los comentarios, los mensajes de commit, el README y las specs están en español.

## Comandos

```sh
swift build                                   # compilar
swift test                                    # todos los tests (Swift Testing, no XCTest)
swift test --filter EndpointTests             # una suite
swift test --filter "EndpointTests/appendsQueryItemsToTheURL"   # un test
```

No hay linter ni formateador configurado.

## Arquitectura

Hay dos productos:

- **`NetworkKit`**: la librería.
- **`NetworkKitMocks`**: el mock. Depende de `NetworkKit` y la app lo enlaza solo donde lo necesita (previews o tests).

El flujo de una petición pasa por varios archivos:

1. **`Endpoint` (protocolo).** Cada servicio de la app define su propio tipo conforme, normalmente un `enum`. La extensión de protocolo da los valores por defecto: GET, sin headers, sin query items, sin body.
2. **`makeURLRequest()`.** Arma la petición en un solo lugar:
   - Siempre agrega `Accept: application/json`.
   - Codifica `body` como JSON y agrega `Content-Type: application/json`.
   - Aplica los headers del endpoint **al final**, así que sobrescriben a los automáticos.
3. **`NetworkClient` (protocolo).** Tiene dos variantes de `request`: una decodifica la respuesta como `T` y la otra la descarta (DELETE/204).
4. **Las dos implementaciones llaman a `makeURLRequest()`.**
   - `NetworkManager` (real): envía la petición con `session.data(for:)` y la valida con el estático `NetworkManager.validate` (HTTP 2xx).
   - `MockNetworkClient`: guarda la `URLRequest` en `receivedRequests` y luego lanza el `error` configurado o decodifica `responseData`.

   Un cambio en cómo se construye la petición se refleja automáticamente en ambas.
5. **`ResponseDecoder.decode`.** Es `@concurrent`: decodifica **fuera del main actor**. Por eso los tipos de respuesta deben ser `Decodable & Sendable`, y `nonisolated` en apps con aislamiento `MainActor` por defecto. El mock también decodifica con `ResponseDecoder` para replicar ese comportamiento.

Los errores siempre son `NetworkError`: `invalidURL`, `invalidResponse`, `httpStatus(code:data:)`, `encoding`, `decoding` o `transport`. Muchas funciones internas usan *typed throws* (`throws(NetworkError)`).

### Concurrencia

`Package.swift` aplica estas upcoming features a todos los targets:

- `NonisolatedNonsendingByDefault`: las funciones `async` no aisladas corren en el actor de quien las llama, salvo que se marquen `@concurrent`.
- `InferIsolatedConformances`.
- `MemberImportVisibility`: cada archivo debe importar explícitamente los módulos cuyos miembros usa.

Tenlas en cuenta al agregar código `async` o tipos públicos.

### Compatibilidad de la API

Es una librería publicada (tag `1.0.0`), así que los cambios deben ser aditivos:

- Un requisito nuevo en `Endpoint` necesita su implementación por defecto en la extensión.
- No se agregan cases a `NetworkError`: un case nuevo rompe los `switch` exhaustivos de los clientes. Los errores nuevos van envueltos en un case existente, como `.encoding(...)`.

## Tests

- Usan Swift Testing (`import Testing`, `@Test`, `#expect`), con tests parametrizados mediante `@Test(arguments:)`.
- Los tests de `NetworkKitTests` prueban `makeURLRequest`, `ResponseDecoder` y `NetworkManager.validate` sin red: no hay tests que llamen a `URLSession`.
- Los JSON fijos van en `Tests/NetworkKitMocksTests/Resources/` y se cargan con `bundle: .module`.

## Specs

Las features nuevas se definen primero como spec en `specs/NN-slug.md` (flujo `/spec` → `/spec-impl`). `specs/.spec-config.yml` configura si `/spec-impl` crea la rama y hace commits automáticamente. Antes de implementar, lee la spec correspondiente.

`specs/01-subida-multipart.md` (Implementado) define la subida de archivos `multipart/form-data`. Su caso de uso es subir la imagen de producto a `PUT /products/{id}/image` del servicio `msvc-products`, que vive en `../msvc-products`.
