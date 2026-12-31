import Foundation

/// What typed text means as an address: the command bar's rule for telling a URL from a search,
/// and the scheme it gets when it has none.
public enum TypedURL {
    /// Chrome's url_fixer treats absolute and home paths as file addresses (#900).
    private static func isFilePath(_ t: String) -> Bool {
        t.hasPrefix("/") || t == "~" || t.hasPrefix("~/")
    }

    /// A dotted host as typed: labels joined by dots, and one trailing dot, which Chromium's url_fixer keeps.
    private static let dottedHost = #"[\w\-]+(\.[\w\-]+)+\.?"#

    private static func isLocalhost(_ t: String) -> Bool {
        t.range(of: #"^localhost\.?(:\d*)?([/?#].*)?$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// A dotted-quad IPv4 address (each octet 0...255), with optional port and path, query or fragment.
    private static func isIPv4(_ t: String) -> Bool {
        guard t.range(of: #"^(\d{1,3}\.){3}\d{1,3}(:\d+)?([/?#]\S*)?$"#, options: .regularExpression) != nil else {
            return false
        }
        let host = t.prefix { !"/:?#".contains($0) }
        return host.split(separator: ".").allSatisfy { UInt8($0) != nil }
    }

    /// Brackets distinguish a literal IPv6 host from its optional port (#3086).
    private static func isIPv6(_ t: String) -> Bool {
        guard t.first == "[", let end = t.firstIndex(of: "]") else { return false }
        let host = t[t.index(after: t.startIndex)..<end]
        var address = in6_addr()
        guard !host.contains("\0"), inet_pton(AF_INET6, String(host), &address) == 1 else { return false }
        let suffix = t[t.index(after: end)...].prefix { !"/?#".contains($0) }
        if suffix.isEmpty { return true }
        let port = suffix.dropFirst()
        return suffix.first == ":" && port.allSatisfy { $0.isASCII && $0.isNumber } && UInt16(port) != nil
    }

    /// The host of "go/docs" or "go/": one word with no dot, then a slash, as a company's link service or intranet has
    /// (#2344). nil for anything else; "24/7" has no letter in its host, so it names none.
    private static func oneWordHost(_ t: String) -> String? {
        guard t.range(of: #"^[\w\-]+/\S*$"#, options: .regularExpression) != nil else { return nil }
        let host = t.prefix { $0 != "/" }
        return host.contains { $0.isLetter } ? host.lowercased() : nil
    }

    /// Kinds of link whose text can be all digits, so what follows the colon is no port: "tel:123" is a number to call.
    private static let schemesWithDigits: Set<String> = ["tel", "sms", "callto", "facetime", "facetime-audio", "mailto", "about", "data",
                                                         "file", "javascript", "blob", "view-source"]

    /// "openwrt:8080" or "nas:5000/admin": a one-word host and a port, a device or a container on the local network, as
    /// Chromium's omnibox reads it (url_fixer.cc HasPort, #3039). "12:30" has no letter, and "a:99999" no port there is.
    /// Not localhost, which has its own rule.
    static func isOneWordHostWithPort(_ t: String) -> Bool {
        guard !isLocalhost(t), t.range(of: #"^[\w\-]+:\d{1,5}([/?#]\S*)?$"#, options: .regularExpression) != nil else { return false }
        let host = t.prefix { $0 != ":" }
        let port = t.dropFirst(host.count + 1).prefix { $0.isNumber }
        return host.contains { $0.isLetter } && !schemesWithDigits.contains(host.lowercased()) && (1...65535).contains(Int(port) ?? 0)
    }

    /// A dotted name only the local network answers for ("nas.local", "router.lan:8080/admin"): no public certificate
    /// exists for one, and Chromium's omnibox never adds HTTPS to it (autocomplete_input.cc ShouldUpgradeToHttps).
    /// "app.localhost" isn't one: it opens over HTTPS (#1248).
    private static func isLocalName(_ t: String) -> Bool {
        guard t.range(of: "^" + dottedHost + #"(:\d+)?([/?#].*)?$"#, options: .regularExpression) != nil else { return false }
        var host = t.prefix { !"/:?#".contains($0) }.lowercased()
        if host.hasSuffix(".") { host.removeLast() }
        return LinkSummaryPolicy.hasLocalNetworkSuffix(host)
    }

    /// "https://example.com/find?q=hello world": a full address with a space in it. As in Chromium's omnibox
    /// (autocomplete_input.cc), a space after the host is part of the address, and one in the host makes the text a
    /// search ("https://example.com is down") (#3091). Only a file's address has no host.
    private static func isFullAddressWithSpaces(_ t: String, filePaths: Bool) -> Bool {
        guard t.contains(" "), let scheme = t.range(of: fullAddress, options: .regularExpression) else { return false }
        let rest = t[scheme.upperBound...]
        switch t[scheme].lowercased() {
        case "file:/": return filePaths
        case "file://": return filePaths && (rest.hasPrefix("/") || rest.range(of: "localhost/", options: [.anchored, .caseInsensitive]) != nil)
        default: break
        }
        let host = rest.prefix { !"/?#".contains($0) }
        return !host.isEmpty && !host.contains(" ")
    }

    /// Match the authority form first, so only a local path can use the shorter file:/ form (#3160).
    private static let fullAddress = #"^(?:[a-zA-Z][a-zA-Z0-9+.\-]*://|(?i:file:/|view-source:https?://))"#

    /// The one-word hosts whose address was entered in the command bar in `profile`, from history's typed counts:
    /// `looksLikeURL`'s `typedHosts`. Clearing history forgets them.
    public static func typedHosts(in history: some Sequence<HistoryEntry>, on profile: UUID?) -> Set<String> {
        var hosts: Set<String> = []
        for e in history where (e.typedCount ?? 0) > 0 && CommandBarProfileScope.suggests(e, on: profile) {
            guard let host = URLComponents(string: e.url)?.host?.lowercased(), !host.contains("."), oneWordHost(host + "/") != nil else { continue }
            hosts.insert(host)
        }
        return hosts
    }

    /// `typedHosts`: the one-word hosts entered as an address before (`typedHosts(in:on:)`), read only for text that
    /// needs them. As in Chromium's omnibox (autocomplete_input.cc, history_url_provider.cc), "go/docs" is a search,
    /// as "and/or" is, until "go" was entered as an address once; a slash at the end always makes it one ("go/").
    public static func looksLikeURL(_ s: String, filePaths: Bool = true, typedHosts: @autoclosure () -> Set<String> = []) -> Bool {
        let t = s.trimmingCharacters(in: .whitespaces)
        if filePaths && isFilePath(t) { return true }
        if isFullAddressWithSpaces(t, filePaths: filePaths) { return true }
        if t.isEmpty || t.contains(" ") { return false }
        if t.range(of: fullAddress, options: .regularExpression) != nil { return true }
        if !isLocalhost(t), let host = oneWordHost(t) { return t.hasSuffix("/") || typedHosts().contains(host) }
        if isLocalhost(t) { return true }
        if plainScheme(t) != nil { return true }
        if isIPv4(t) || isIPv6(t) || isOneWordHostWithPort(t) { return true }
        // host.tld[.][:port][/path|?query|#frag]: Chromium opens a host with a known TLD whatever follows it
        // (autocomplete_input.cc), so "example.com?q=1", "example.com#top" and "example.com." are addresses.
        guard t.range(of: "^" + dottedHost + #"(:\d+)?([/?#]\S*)?$"#, options: .regularExpression) != nil else { return false }
        // A top-level domain is never all digits: "3.14" or "chapter-2.16" is a search, as in Chrome (#545).
        // Nor one letter: "e.g." and "U.S." are searches. IPv4 addresses matched above.
        let host = t.prefix { !"/:?#".contains($0) }
        let tld = host.split(separator: ".").last ?? ""
        return tld.count > 1 && tld.contains { $0.isLetter }
    }

    public static func fromInput(_ s: String, home: String = NSHomeDirectory()) -> String {
        // cra://settings is Chromium's chrome://settings, as Arc's arc:// is (#944).
        let t = ChromePageAddress.typed(s.trimmingCharacters(in: .whitespaces))
        if isFilePath(t) {
            let path = t.hasPrefix("~") ? home + t.dropFirst() : t
            return URL(fileURLWithPath: path, isDirectory: path.hasSuffix("/")).absoluteString
        }
        if t.range(of: fullAddress, options: .regularExpression) != nil { return lowercasedScheme(t).replacingOccurrences(of: " ", with: "%20") }
        // Before the bare-scheme check: "localhost:3000" is a host and port, not a "localhost:" URL.
        // A one-word host answers on the local network or to an extension, over HTTP (#2344), and so
        // does a name on it ("nas.local", #2958).
        if isLocalhost(t) || oneWordHost(t) != nil || isOneWordHostWithPort(t) || isIPv4(t) || isIPv6(t) || isLocalName(t) {
            return "http://" + t
        }
        // Before the bare-scheme check: a dotted host and port opens over HTTPS (#1191).
        if t.range(of: "^" + dottedHost + #":\d+([/?#].*)?$"#, options: .regularExpression) != nil {
            return "https://" + t
        }
        if t.range(of: #"^[a-zA-Z][a-zA-Z0-9+.\-]*:"#, options: .regularExpression) != nil { return lowercasedScheme(t) }
        return "https://" + t
    }

    /// The schemes that make an address without a host, in any case (#3130): the range of the one `t` starts with.
    private static func plainScheme(_ t: String) -> Range<String.Index>? {
        t.range(of: #"^(about|view-source|data|file):"#, options: [.regularExpression, .caseInsensitive])
    }

    /// Cra compares these schemes in lower case ("about:blank" is an empty tab), so "ABOUT:blank" opens as that. What
    /// follows the colon stays as typed (#3130).
    private static func lowercasedScheme(_ t: String) -> String {
        guard let scheme = plainScheme(t) else { return t }
        return t[scheme].lowercased() + t[scheme.upperBound...]
    }

    /// The page a command bar "go to" row opens on Return. While the typed text is still what the
    /// row was made for, the row's own address. Text typed past it before the rows caught up (a comma
    /// after "example.com") opens only if it is an address itself; nil means search it (#512).
    public static func navigation(typed: String, rowURL: String?, rowIsForTyped: Bool, typedHosts: @autoclosure () -> Set<String> = []) -> String? {
        // A history row from Arc keeps its arc:// address: it opens the Chromium page too (#1768).
        if rowIsForTyped { return rowURL.map(ChromePageAddress.typed) ?? fromInput(typed) }
        return looksLikeURL(typed, typedHosts: typedHosts()) ? fromInput(typed) : nil
    }

    /// Arc's Edit Pinned URL dialog: the address a pinned tab or favorite gets from the typed text,
    /// or nil when it isn't one (a search, a script, a web address without a host).
    public static func pinnedDestination(_ s: String) -> String? {
        let input = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeURL(input) else { return nil }
        let url = fromInput(input)
        guard let parsed = URL(string: url) else { return nil }
        if ["http", "https"].contains(parsed.scheme?.lowercased() ?? ""), parsed.host?.isEmpty != false { return nil }
        return url
    }
}
