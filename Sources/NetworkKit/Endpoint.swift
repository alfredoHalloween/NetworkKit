//
//  Endpoint.swift
//  NetworkKit
//

import Foundation

/// Describe una petición a un servicio. Cada servicio define su propio tipo conforme a `Endpoint`.
public protocol Endpoint {
    var baseURL: String { get }
    var path: String { get }
    var method: HTTPMethod { get }
    var headers: [String: String] { get }
    var queryItems: [URLQueryItem] { get }
    var body: (any Encodable)? { get }
    /// Body `multipart/form-data`. Es excluyente con `body`.
    var multipartBody: MultipartFormData? { get }
}

extension Endpoint {
    public var method: HTTPMethod { .get }
    public var headers: [String: String] { [:] }
    public var queryItems: [URLQueryItem] { [] }
    public var body: (any Encodable)? { nil }
    public var multipartBody: MultipartFormData? { nil }

    /// Construye la `URLRequest` del endpoint.
    ///
    /// - Siempre agrega `Accept: application/json`.
    /// - Si hay body, lo codifica como JSON y agrega `Content-Type: application/json`.
    /// - Si hay `multipartBody`, usa sus bytes y agrega `Content-Type: multipart/form-data; boundary=…`.
    /// - Si hay `body` y `multipartBody` a la vez, lanza `.encoding(MultipartFormData.ConflictingBodyError())`.
    /// - Los headers del endpoint sobrescriben a los automáticos.
    public func makeURLRequest(encoder: JSONEncoder = JSONEncoder()) throws(NetworkError) -> URLRequest {
        var request = URLRequest(url: try makeURL())
        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let (data, contentType) = try encodedBody(encoder: encoder) {
            request.httpBody = data
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }

        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        return request
    }

    /// `baseURL + path` con los `queryItems`, si hay.
    private func makeURL() throws(NetworkError) -> URL {
        guard var components = URLComponents(string: baseURL + path) else {
            throw .invalidURL
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw .invalidURL
        }
        return url
    }

    /// Bytes del body y su `Content-Type`, o `nil` si el endpoint no tiene body.
    private func encodedBody(encoder: JSONEncoder) throws(NetworkError) -> (data: Data, contentType: String)? {
        // Se leen una sola vez: si son computadas, cada acceso podría crear un boundary distinto.
        switch (body, multipartBody) {
        case (nil, nil):
            return nil
        case (.some, .some):
            throw .encoding(MultipartFormData.ConflictingBodyError())
        case (let body?, nil):
            do {
                return (try encoder.encode(body), "application/json")
            } catch {
                throw .encoding(error)
            }
        case (nil, let multipartBody?):
            return (multipartBody.encoded(), multipartBody.contentType)
        }
    }
}
