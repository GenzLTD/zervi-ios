// MARK: - DocumentExtractor.swift
//
// 为什么需要它：
//   zervi-rust 的 resume-service 目前只吃 UTF-8 纯文本——它遇到 "%PDF" 或 "PK"（zip，即
//   .docx）会直接返回 422 convert_failed（"尚未接入 MarkItDown"）。
//   但真实用户的简历绝大多数是 PDF / DOCX，所以在 iOS 端先做本机抽取，把纯文本发给后端，
//   后端零改动即可跑通。等服务端接了 MarkItDown，这个抽取层可以整体撤掉。
//
//   · PDF  → PDFKit（系统框架，随 SDK 提供，自动链接）
//   · DOCX → ZIPFoundation（本地 vendored 包，见 Vendor/）+ 简易 word/document.xml 解析
//   · 其余 → 按 UTF-8 纯文本原样透传
//
//   PDFKit 抽不出文字（扫描件/图片型 PDF）时会明确报错，不会静默上传空内容。

import Foundation
import PDFKit
import UniformTypeIdentifiers
import ZIPFoundation

enum DocumentExtractor {
    /// 抽取结果
    struct Extracted {
        /// 供后端解析的纯文本
        let text: String
        /// 给用户看的转换说明（例如「已从 PDF 抽取 1,203 字」）
        let note: String
    }

    enum ExtractError: LocalizedError {
        case emptyFile
        case pdfUnreadable
        case pdfNoText
        case docxUnreadable
        case notUTF8

        var errorDescription: String? {
            switch self {
            case .emptyFile:
                return "文件是空的"
            case .pdfUnreadable:
                return "这个 PDF 打不开，可能已损坏或加密（PDFKit 无法解析）"
            case .pdfNoText:
                return "PDF 里没有可提取的文字层——很可能是扫描件或图片型简历。请用「导出为文本」或用 OCR 后的版本再试"
            case .docxUnreadable:
                return "这个 .docx 解不开，可能不是标准 Office Open XML 文件"
            case .notUTF8:
                return "文件内容不是 UTF-8 文本，请先另存为 UTF-8 的 .txt / .md"
            }
        }
    }

    // MARK: 主入口

    /// 按文件魔数判断类型并抽取纯文本。
    /// - Parameters:
    ///   - data: 原始文件字节
    ///   - filename: 仅用于提示与兜底判断扩展名
    static func extract(data: Data, filename: String = "") throws -> Extracted {
        guard !data.isEmpty else { throw ExtractError.emptyFile }

        let lower = filename.lowercased()

        // 1) PDF：魔数 %PDF
        if data.starts(with: Data("%PDF".utf8)) {
            return try extractPDF(data)
        }

        // 2) ZIP 容器：魔数 PK\x03\x04（docx / pptx / xlsx 都是）
        if data.starts(with: Data([0x50, 0x4B])) {
            // 只有 .docx（和没有扩展名但内容像 docx 的）才走 word 解析
            if lower.hasSuffix(".docx") || lower.hasSuffix(".dotx") || lower.isEmpty {
                return try extractDOCX(data)
            }
            throw ExtractError.docxUnreadable
        }

        // 3) 纯文本：必须能解出 UTF-8
        guard let text = String(data: data, encoding: .utf8) else {
            throw ExtractError.notUTF8
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ExtractError.emptyFile }
        return Extracted(text: text, note: "纯文本 \(trimmed.count) 字，原样上传")
    }

    // MARK: PDF

    private static func extractPDF(_ data: Data) throws -> Extracted {
        guard let doc = PDFDocument(data: data), doc.pageCount > 0 else {
            throw ExtractError.pdfUnreadable
        }
        var parts: [String] = []
        parts.reserveCapacity(doc.pageCount)
        for i in 0..<doc.pageCount {
            if let pageText = doc.page(at: i)?.string, !pageText.isEmpty {
                parts.append(pageText)
            }
        }
        let raw = parts.joined(separator: "\n")
        let cleaned = normalize(raw)
        // 图片型/扫描 PDF：能开、页数正常，但文字层几乎为空
        let letters = cleaned.filter { $0.isLetter || $0.isNumber }
        guard letters.count >= 20 else { throw ExtractError.pdfNoText }

        return Extracted(
            text: cleaned,
            note: "已从 PDF 抽取 \(letters.count) 字（共 \(doc.pageCount) 页，本机 PDFKit）"
        )
    }

    // MARK: DOCX

    private static func extractDOCX(_ data: Data) throws -> Extracted {
        let archive: Archive
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw ExtractError.docxUnreadable
        }
        guard let entry = archive["word/document.xml"] else {
            throw ExtractError.docxUnreadable
        }
        var xmlData = Data()
        do {
            _ = try archive.extract(entry) { chunk in xmlData.append(chunk) }
        } catch {
            throw ExtractError.docxUnreadable
        }
        guard let xml = String(data: xmlData, encoding: .utf8) else {
            throw ExtractError.docxUnreadable
        }
        let cleaned = stripWordXML(xml)
        let letters = cleaned.filter { $0.isLetter || $0.isNumber }
        guard letters.count >= 20 else { throw ExtractError.pdfNoText }

        return Extracted(
            text: cleaned,
            note: "已从 DOCX 抽取 \(letters.count) 字（本机 ZIPFoundation）"
        )
    }

    /// word/document.xml → 纯文本：
    /// 段落/换行标签转成换行，其余标签整体剥掉，再修常见实体。
    private static func stripWordXML(_ xml: String) -> String {
        var s = xml

        // 段落、表格行、手动换行 → 换行符；制表符保留
        let blockBreaks = ["</w:p>", "</w:tr>", "<w:br/>", "<w:br>", "<w:cr>"]
        for b in blockBreaks { s = s.replacingOccurrences(of: b, with: "\n") }
        s = s.replacingOccurrences(of: "<w:tab/>", with: "\t")
        s = s.replacingOccurrences(of: "<w:tab></w:tab>", with: "\t")

        // 剥掉所有 <...>
        var out = String.UnicodeScalarView()
        var inTag = false
        for ch in s.unicodeScalars {
            if ch == "<" { inTag = true; continue }
            if ch == ">" { inTag = false; continue }
            if !inTag { out.append(ch) }
        }
        var text = String(out)

        // 常见 XML 实体
        let entities: [(String, String)] = [
            ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
            ("&apos;", "'"), ("&amp;", "&"),
        ]
        for (from, to) in entities { text = text.replacingOccurrences(of: from, with: to) }

        return normalize(text)
    }

    // MARK: 通用整理

    /// 去掉每行首尾空白、压掉连续空行，让 LLM 看到的输入干净些
    private static func normalize(_ text: String) -> String {
        var result: [String] = []
        var blankRun = 0
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                blankRun += 1
                // 最多保留一个空行作段落分隔
                if blankRun == 1 && !result.isEmpty { result.append("") }
            } else {
                blankRun = 0
                result.append(trimmed)
            }
        }
        // 去掉结尾的空行
        while result.last?.isEmpty == true { result.removeLast() }
        return result.joined(separator: "\n")
    }

    // MARK: 允许选择的文件类型

    /// 传给 `.fileImporter` 的 UTType 列表：文本 + PDF + DOCX
    static var allowedContentTypes: [UTType] {
        var types: [UTType] = [.plainText, .text, .pdf]
        if let utf8 = UTType("public.utf8-plain-text") { types.append(utf8) }
        if let md = UTType("net.daringfireball.markdown") { types.append(md) }
        // .docx 的官方 UTI
        if let docx = UTType("org.openxmlformats.wordprocessingml.document") {
            types.append(docx)
        }
        return types
    }
}
