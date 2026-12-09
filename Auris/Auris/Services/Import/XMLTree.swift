import Foundation

/// A tiny DOM for the small XML files inside an EPUB (container, OPF, NCX, nav).
nonisolated final class XMLNode {
    /// Local element name, lowercased, without namespace prefix.
    let name: String
    /// Attributes with their original (possibly prefixed) keys, e.g. `epub:type`.
    let attributes: [String: String]
    var children: [XMLNode] = []
    /// Character data directly inside this element.
    var text = ""

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    func attribute(_ key: String) -> String? {
        attributes[key]
    }

    func firstChild(named name: String) -> XMLNode? {
        children.first { $0.name == name }
    }

    func descendants(named name: String) -> [XMLNode] {
        var result: [XMLNode] = []
        for child in children {
            if child.name == name { result.append(child) }
            result.append(contentsOf: child.descendants(named: name))
        }
        return result
    }

    /// All text inside this element and its descendants.
    var fullText: String {
        text + children.map(\.fullText).joined()
    }
}

nonisolated enum XMLTree {
    static func parse(_ data: Data) -> XMLNode? {
        guard let string = decode(data) else { return nil }
        let prepared = HTMLEntities.replaceNamedEntities(in: string)
        guard let preparedData = prepared.data(using: .utf8) else { return nil }

        let builder = Builder()
        let parser = XMLParser(data: preparedData)
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { return nil }
        return builder.root
    }

    static func decode(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        return String(data: data, encoding: .isoLatin1)
    }

    static func localName(_ qualified: String) -> String {
        (qualified.split(separator: ":").last.map(String.init) ?? qualified).lowercased()
    }

    private final class Builder: NSObject, XMLParserDelegate {
        var root: XMLNode?
        private var stack: [XMLNode] = []

        func parser(
            _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
            qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
        ) {
            let node = XMLNode(name: XMLTree.localName(elementName), attributes: attributeDict)
            if let parent = stack.last {
                parent.children.append(node)
            } else if root == nil {
                root = node
            }
            stack.append(node)
        }

        func parser(
            _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            _ = stack.popLast()
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.text += string
        }
    }
}

/// Converts HTML named entities (which are undefined in XML) to characters so XHTML parses cleanly.
nonisolated enum HTMLEntities {
    private static let table: [String: String] = [
        "nbsp": "\u{00A0}", "ensp": "\u{2002}", "emsp": "\u{2003}", "thinsp": "\u{2009}", "shy": "",
        "mdash": "\u{2014}", "ndash": "\u{2013}", "hellip": "\u{2026}", "lsquo": "\u{2018}", "rsquo": "\u{2019}",
        "ldquo": "\u{201C}", "rdquo": "\u{201D}", "sbquo": "\u{201A}", "bdquo": "\u{201E}", "laquo": "\u{00AB}",
        "raquo": "\u{00BB}", "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}", "deg": "\u{00B0}",
        "middot": "\u{00B7}", "bull": "\u{2022}", "para": "\u{00B6}", "sect": "\u{00A7}", "dagger": "\u{2020}",
        "frac12": "\u{00BD}", "frac14": "\u{00BC}", "frac34": "\u{00BE}", "times": "\u{00D7}", "pound": "\u{00A3}",
        "euro": "\u{20AC}", "cent": "\u{00A2}", "yen": "\u{00A5}",
        "agrave": "à", "aacute": "á", "acirc": "â", "atilde": "ã", "auml": "ä", "aring": "å", "aelig": "æ",
        "ccedil": "ç", "egrave": "è", "eacute": "é", "ecirc": "ê", "euml": "ë", "igrave": "ì", "iacute": "í",
        "icirc": "î", "iuml": "ï", "ntilde": "ñ", "ograve": "ò", "oacute": "ó", "ocirc": "ô", "otilde": "õ",
        "ouml": "ö", "oslash": "ø", "ugrave": "ù", "uacute": "ú", "ucirc": "û", "uuml": "ü", "yacute": "ý",
        "szlig": "ß", "oelig": "œ",
        "Agrave": "À", "Aacute": "Á", "Acirc": "Â", "Atilde": "Ã", "Auml": "Ä", "Aring": "Å", "AElig": "Æ",
        "Ccedil": "Ç", "Egrave": "È", "Eacute": "É", "Ecirc": "Ê", "Euml": "Ë", "Igrave": "Ì", "Iacute": "Í",
        "Icirc": "Î", "Iuml": "Ï", "Ntilde": "Ñ", "Ograve": "Ò", "Oacute": "Ó", "Ocirc": "Ô", "Otilde": "Õ",
        "Ouml": "Ö", "Oslash": "Ø", "Ugrave": "Ù", "Uacute": "Ú", "Ucirc": "Û", "Uuml": "Ü", "Yacute": "Ý",
    ]

    private static let xmlBuiltIns: Set<String> = ["amp", "lt", "gt", "quot", "apos"]
    private static let regex = try? NSRegularExpression(pattern: #"&([A-Za-z][A-Za-z0-9]*);"#)

    static func replaceNamedEntities(in string: String) -> String {
        guard string.contains("&"), let regex else { return string }

        let nsString = string as NSString
        let matches = regex.matches(in: string, range: NSRange(location: 0, length: nsString.length))
        guard !matches.isEmpty else { return string }

        var result = string
        for match in matches.reversed() {
            let name = nsString.substring(with: match.range(at: 1))
            if xmlBuiltIns.contains(name) { continue }
            guard let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: table[name] ?? "")
        }
        return result
    }
}
