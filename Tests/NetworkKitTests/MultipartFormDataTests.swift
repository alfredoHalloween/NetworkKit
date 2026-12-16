//
//  MultipartFormDataTests.swift
//  NetworkKitTests
//

import Foundation
import Testing
import NetworkKit

struct MultipartFormDataTests {

    private func string(_ form: MultipartFormData) -> String? {
        String(data: form.encoded(), encoding: .utf8)
    }

    @Test func emptyFormOnlyContainsTheClosingBoundary() {
        let form = MultipartFormData(boundary: "B")
        #expect(string(form) == "--B--\r\n")
    }

    @Test func encodesATextField() {
        var form = MultipartFormData(boundary: "B")
        form.append("x", name: "a")

        #expect(string(form) == "--B\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\nx\r\n--B--\r\n")
    }

    @Test func encodesAFileWithFileNameAndContentType() {
        let bytes = Data([0xFF, 0xD8, 0xFF, 0x00, 0x0D, 0x0A, 0x42])
        var form = MultipartFormData(boundary: "B")
        form.append(bytes, name: "image", fileName: "foto.jpg", mimeType: "image/jpeg")

        var expected = Data((
            "--B\r\n"
            + "Content-Disposition: form-data; name=\"image\"; filename=\"foto.jpg\"\r\n"
            + "Content-Type: image/jpeg\r\n"
            + "\r\n"
        ).utf8)
        expected.append(bytes)
        expected.append(Data("\r\n--B--\r\n".utf8))

        #expect(form.encoded() == expected)
    }

    @Test func encodesPartsInTheOrderTheyWereAppended() {
        var form = MultipartFormData(boundary: "B")
        form.append("1", name: "first")
        form.append(Data("file".utf8), name: "second", fileName: "f.txt", mimeType: "text/plain")
        form.append("3", name: "third")

        let expected =
            "--B\r\nContent-Disposition: form-data; name=\"first\"\r\n\r\n1\r\n"
            + "--B\r\nContent-Disposition: form-data; name=\"second\"; filename=\"f.txt\"\r\nContent-Type: text/plain\r\n\r\nfile\r\n"
            + "--B\r\nContent-Disposition: form-data; name=\"third\"\r\n\r\n3\r\n"
            + "--B--\r\n"

        #expect(string(form) == expected)
    }

    @Test func escapesQuotesAndStripsLineBreaksInNames() {
        var form = MultipartFormData(boundary: "B")
        form.append("v", name: "a\"b\r\nX-Injected: 1")
        form.append(Data("d".utf8), name: "f", fileName: "evil\".jpg\r\n", mimeType: "image/jpeg")

        let expected =
            "--B\r\nContent-Disposition: form-data; name=\"a%22bX-Injected: 1\"\r\n\r\nv\r\n"
            + "--B\r\nContent-Disposition: form-data; name=\"f\"; filename=\"evil%22.jpg\"\r\nContent-Type: image/jpeg\r\n\r\nd\r\n"
            + "--B--\r\n"

        #expect(string(form) == expected)
    }

    @Test func contentTypeIncludesTheBoundary() {
        let form = MultipartFormData(boundary: "XYZ")
        #expect(form.contentType == "multipart/form-data; boundary=XYZ")
    }

    @Test func defaultBoundariesAreUnique() {
        #expect(MultipartFormData().boundary != MultipartFormData().boundary)
    }
}
