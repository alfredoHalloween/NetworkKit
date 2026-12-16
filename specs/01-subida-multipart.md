# SPEC 01 — Subida de archivos con multipart/form-data

> **Estado:** Implementado
> **Depende de:** —
> **Fecha:** 2026-12-16
> **Objetivo:** Que un `Endpoint` pueda enviar un body `multipart/form-data` (archivos y campos de texto) mediante un tipo genérico `MultipartFormData`, para poder subir la imagen de producto a `PUT /products/{id}/image` de `msvc-products`.

## Por qué esta spec

`makeURLRequest()` solo sabe codificar `body` como JSON. El servicio de imágenes de `msvc-products` (su SPEC 17) recibe la imagen como `multipart/form-data` en la parte `image`, así que hoy no se puede llamar desde NetworkKit. NetworkKit sigue siendo genérico. El endpoint de producto lo define la app que usa la librería y el README lo muestra como ejemplo.

Contrato del servidor de referencia (`msvc-products`):

| Caso | Respuesta |
| --- | --- |
| `PUT /products/{id}/image`, parte `image`, JPEG/PNG/WebP de 2 MB o menos | 200 con el JSON del producto (incluye `image_url`) |
| Falta la parte `image` o viene vacía | 400 `{"message":"image es obligatorio"}` |
| Tipo distinto de JPEG/PNG/WebP (detectado por magic bytes) | 400 `{"message":"image debe ser JPEG, PNG o WebP"}` |
| Más de 2 MB | 413 `{"message":"image debe pesar máximo 2 MB"}` |
| `Content-Type` que no es multipart | 415 |
| Producto inexistente o eliminado | 404 |

En NetworkKit todos estos errores llegan como `NetworkError.httpStatus(code:data:)`.

## Alcance

**Dentro:**

- Nuevo tipo público `MultipartFormData` (`Sendable`) en el target `NetworkKit`, con partes de archivo (`Data`, `fileName`, `mimeType`) y de texto, en el orden en que se agregan.
- Boundary inyectable en el `init`. Por defecto es `"Boundary-\(UUID().uuidString)"`.
- Nuevo requisito `multipartBody: MultipartFormData?` en `Endpoint`, con valor por defecto `nil` (cambio aditivo).
- En `makeURLRequest()`, si hay `multipartBody`:
  - `httpBody` toma los bytes codificados.
  - `Content-Type` toma el valor `multipart/form-data; boundary=<boundary>`.
  - `Accept: application/json` se sigue agregando.
  - Los headers del endpoint siguen mandando sobre los automáticos.
- Si un endpoint define a la vez `body` y `multipartBody`, `makeURLRequest()` lanza `NetworkError.encoding(MultipartFormData.ConflictingBodyError())`.
- `NetworkManager` y `MockNetworkClient` no cambian: ya construyen la petición con `makeURLRequest()`, así que el mock registra el body multipart en `receivedRequests`.
- Tests con Swift Testing.
- README: sección "Subir archivos (multipart)" con el ejemplo `PUT /products/{id}/image`, y versión `1.1.0` en el snippet de instalación.

**Fuera de alcance (para futuras specs):**

- Reporte de progreso de subida, `URLSession.upload` y subidas en background.
- Validación del lado del cliente (tamaño, tipo, magic bytes): la hace el servidor.
- Conversión `UIImage`/`NSImage` → `Data`, compresión o redimensionado.
- Streaming desde disco (`fileURL`) para archivos grandes: el body se arma en memoria.
- Endpoints concretos de `msvc-products` dentro de la librería (`ProductEndpoint`, `DELETE` y `GET /{id}/image`).
- Bodies `application/x-www-form-urlencoded`.
- Crear el tag git `1.1.0`: lo hace el usuario.

## Modelo de datos

`Sources/NetworkKit/MultipartFormData.swift` (nuevo):

```swift
public struct MultipartFormData: Sendable {
    /// Se lanza (envuelto en `NetworkError.encoding`) si un Endpoint define `body` y `multipartBody` a la vez.
    public struct ConflictingBodyError: Error, Sendable { public init() {} }

    public let boundary: String
    public init(boundary: String = "Boundary-\(UUID().uuidString)")

    /// Campo de texto: Content-Disposition: form-data; name="<name>"
    public mutating func append(_ value: String, name: String)
    /// Archivo: Content-Disposition: form-data; name="<name>"; filename="<fileName>" + Content-Type: <mimeType>
    public mutating func append(_ data: Data, name: String, fileName: String, mimeType: String)

    /// "multipart/form-data; boundary=<boundary>"
    public var contentType: String { get }
    /// Bytes del body con CRLF; termina con "--<boundary>--\r\n".
    public func encoded() -> Data
}
```

Formato de cada parte (RFC 7578), con líneas terminadas en `\r\n`:

```
--<boundary>
Content-Disposition: form-data; name="image"; filename="foto.jpg"
Content-Type: image/jpeg

<bytes>
--<boundary>--
```

En `name` y `filename`, `"` se escapa como `%22` y `\r` y `\n` se eliminan, para que un nombre no pueda inyectar headers.

`Endpoint` (cambio):

```swift
var multipartBody: MultipartFormData? { get }      // requisito nuevo
public var multipartBody: MultipartFormData? { nil } // default en la extensión
```

## Plan de implementación

1. **`MultipartFormData`**: crear `Sources/NetworkKit/MultipartFormData.swift` con el tipo, las partes, el escapado, `contentType` y `encoded()`. Agregar `Tests/NetworkKitTests/MultipartFormDataTests.swift` con boundary fijo, que compare bytes exactos de: un campo de texto, un archivo, varias partes en orden, un body vacío (solo el cierre) y el escapado de `"` y CRLF. Verificación: `swift test` en verde.
2. **Integración en `Endpoint`**: agregar el requisito `multipartBody` y su default `nil` en `Sources/NetworkKit/Endpoint.swift`. En `makeURLRequest()`, aplicar el body multipart y su `Content-Type`, y lanzar `.encoding(ConflictingBodyError())` si también hay `body`. Ampliar `EndpointTests` (agregar `multipartBody` a `TestEndpoint`) con estos casos: `httpBody` igual a `encoded()`, header `Content-Type` con boundary, `Accept` presente, un header del endpoint que sobrescribe `Content-Type`, el error de conflicto y el default `nil` en `MinimalEndpoint`. Verificación: `swift test` en verde y los tests existentes sin cambios en su comportamiento.
3. **Mock**: en `MockNetworkClientTests`, agregar un test que haga `request` con un endpoint multipart (`PUT /products/1/image`, parte `image`) y compruebe en `receivedRequests` el método, la URL, el `Content-Type` y el `httpBody`, y que decodifica la respuesta JSON del producto. Verificación: `swift test` en verde.
4. **Documentación**: en `README.md`, agregar `MultipartFormData` a la lista de tipos y la sección "Subir archivos (multipart)" con un `ProductEndpoint.uploadImage(id:data:fileName:mimeType:)` (PUT, parte `image`) y la llamada `let product: Product = try await client.request(...)`. Indicar que los errores 400, 404, 413 y 415 llegan como `NetworkError.httpStatus`. Subir el snippet de instalación a `from: "1.1.0"`. Verificación: el ejemplo del README compila si se copia en un test o playground (revisión manual).

## Criterios de aceptación

- [x] `MultipartFormData(boundary: "B")` con `append("x", name: "a")` produce exactamente `--B\r\nContent-Disposition: form-data; name="a"\r\n\r\nx\r\n--B--\r\n`.
- [x] Una parte de archivo incluye `filename="<fileName>"` y `Content-Type: <mimeType>`, y sus bytes llegan intactos.
- [x] Las partes se codifican en el orden en que se agregan.
- [x] `"` en `name` o `filename` sale como `%22`, y `\r` y `\n` se eliminan.
- [x] `contentType` vale `multipart/form-data; boundary=<boundary>`.
- [x] Dos `MultipartFormData()` sin boundary explícito tienen boundaries distintos.
- [x] Un endpoint con `multipartBody` genera `httpBody == multipartBody.encoded()`, `Content-Type` multipart con boundary y `Accept: application/json`.
- [x] Un header `Content-Type` definido en el endpoint sobrescribe el automático.
- [x] Un endpoint con `body` y `multipartBody` hace que `makeURLRequest()` lance `NetworkError.encoding` con `ConflictingBodyError`.
- [x] Los endpoints existentes, sin `multipartBody`, generan la misma `URLRequest` que antes (los tests existentes pasan sin modificar sus asserts).
- [x] `MockNetworkClient` registra la petición multipart con su body completo en `receivedRequests`.
- [x] `swift test` pasa completo.
- [x] El README documenta la subida con el ejemplo `PUT /products/{id}/image` y muestra la versión `1.1.0`.

## Decisiones tomadas y descartadas

| Decisión | Alternativa descartada | Motivo |
| --- | --- | --- |
| `MultipartFormData` genérico en la librería y el endpoint de producto solo como ejemplo en el README | Incluir `ProductEndpoint` en NetworkKit | La librería no debe acoplarse a un servicio concreto. |
| Propiedad aditiva `multipartBody` con default `nil` | Enum `RequestBody` que reemplaza `body` | El enum rompe la API (2.0.0). La propiedad aditiva permite publicar como 1.1.0. |
| | Método `upload` aparte en `NetworkClient` | Obliga a tocar el protocolo, el manager y el mock sin ganar nada mientras no haya progreso. |
| Conflicto `body` + `multipartBody` → `NetworkError.encoding(ConflictingBodyError())` | Agregar un case nuevo a `NetworkError` | Un case nuevo rompe los `switch` exhaustivos de los clientes. |
| | Dar prioridad silenciosa a uno de los dos | Esconde errores de configuración del endpoint. |
| Partes de archivo y de texto | Solo un archivo | Cuesta poco más y cubre formularios con metadatos. |
| Sin validación del lado del cliente | Límite de tamaño configurable | La validación pertenece al servidor (magic bytes, 2 MB). La librería es genérica. |
| Body en memoria (`httpBody`) con `session.data(for:)` | `URLSession.upload` con progreso | Imágenes de 2 MB o menos. El progreso queda para otra spec. |
| Boundary UUID aleatorio e inyectable | Boundary siempre aleatorio | Permite tests con bytes exactos. |
| Entrada como `Data` | `UIImage`/`NSImage` | Funciona igual en iOS y macOS, y la conversión es responsabilidad de la app. |

## Riesgos identificados

| Riesgo | Mitigación |
| --- | --- |
| Agregar un requisito a `Endpoint` podría romper conformances existentes | Tiene implementación por defecto en la extensión. Un test con `MinimalEndpoint` lo cubre. |
| Archivos grandes en memoria | Fuera de alcance. El servidor limita a 2 MB, y streaming desde disco queda para otra spec. |
| Un `name`/`filename` con comillas o CRLF podría corromper o inyectar headers | Escapado de `"` y eliminación de CR/LF, cubiertos por tests. |
| El target de la app es `MainActor` por defecto | `MultipartFormData` es `Sendable` y un struct de valor. El endpoint de ejemplo es `nonisolated`, igual que en el README actual. |
