//
//  MultipartFormData.swift
//  NetworkKit
//

import Foundation

/// Body `multipart/form-data` (RFC 7578) con campos de texto y archivos.
///
/// Las partes se codifican en el orden en que se agregan. El body se arma en memoria.
///
/// ```swift
/// var form = MultipartFormData()
/// form.append(imageData, name: "image", fileName: "foto.jpg", mimeType: "image/jpeg")
/// ```
public struct MultipartFormData: Sendable {

    /// Se lanza, envuelto en `NetworkError.encoding`, si un `Endpoint` define `body` y `multipartBody` a la vez.
    public struct ConflictingBodyError: Error, Sendable {
        public init() {}
    }

    private enum Part: Sendable {
        case text(name: String, value: String)
        case file(name: String, fileName: String, mimeType: String, data: Data)
    }

    private static let crlf = "\r\n"

    /// Separador entre partes. Por defecto es aleatorio; los tests pueden fijarlo.
    public let boundary: String
    private var parts: [Part] = []

    public init(boundary: String = "Boundary-\(UUID().uuidString)") {
        self.boundary = boundary
    }

    /// Agrega un campo de texto: `Content-Disposition: form-data; name="<name>"`.
    public mutating func append(_ value: String, name: String) {
        parts.append(.text(name: name, value: value))
    }

    /// Agrega un archivo: `Content-Disposition: form-data; name="<name>"; filename="<fileName>"`
    /// más `Content-Type: <mimeType>`.
    public mutating func append(_ data: Data, name: String, fileName: String, mimeType: String) {
        parts.append(.file(name: name, fileName: fileName, mimeType: mimeType, data: data))
    }

    /// Valor del header `Content-Type`: `multipart/form-data; boundary=<boundary>`.
    public var contentType: String {
        "multipart/form-data; boundary=\(boundary)"
    }

    /// Bytes del body, con líneas terminadas en CRLF y cierre `--<boundary>--\r\n`.
    public func encoded() -> Data {
        var body = Data()
        let crlf = Self.crlf

        for part in parts {
            body.append(string: "--\(boundary)\(crlf)")
            switch part {
            case .text(let name, let value):
                body.append(string: "Content-Disposition: form-data; name=\"\(Self.escape(name))\"\(crlf)\(crlf)")
                body.append(string: value)
            case .file(let name, let fileName, let mimeType, let data):
                body.append(string: "Content-Disposition: form-data; name=\"\(Self.escape(name))\"; filename=\"\(Self.escape(fileName))\"\(crlf)")
                body.append(string: "Content-Type: \(mimeType)\(crlf)\(crlf)")
                body.append(data)
            }
            body.append(string: crlf)
        }

        body.append(string: "--\(boundary)--\(crlf)")
        return body
    }

    /// Escapa `"` como `%22` y elimina CR/LF, para que un nombre no pueda romper el header ni inyectar otros.
    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\"", with: "%22")
    }
}

private extension Data {
    mutating func append(string: String) {
        append(Data(string.utf8))
    }
}
