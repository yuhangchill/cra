import CraCore
import Foundation
import Testing

struct TypedURLTests {
    @Test(.bug("https://github.com/crabrowser/cra/issues/1191"), arguments: [
        ("example.com:8443", "https://example.com:8443"),
        ("localtest.me:8765/path", "https://localtest.me:8765/path"),
        ("router.local:8080", "http://router.local:8080"),
        ("example.com:8443?q=1", "https://example.com:8443?q=1"),
        ("localhost:3000", "http://localhost:3000"),
        ("192.168.1.1:8080", "http://192.168.1.1:8080"),
        ("mailto:a@b.c", "mailto:a@b.c"),
        ("tel:123", "tel:123"),
        ("javascript:alert(1)", "javascript:alert(1)"),
        ("about:blank", "about:blank"),
        ("data:text/html,hi", "data:text/html,hi"),
        ("cra://settings", "chrome://settings"),
    ])
    func dottedHostsWithPortsOpenOverHTTPS(input: String, url: String) {
        #expect(TypedURL.fromInput(input) == url)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1191"))
    func dottedHostsWithPortsReachTypedDestinations() {
        #expect(TypedURL.pinnedDestination("example.com:8443/admin") == "https://example.com:8443/admin")
        #expect(TypedURL.navigation(typed: "router.local:8080", rowURL: nil, rowIsForTyped: false) == "http://router.local:8080")
        #expect(MobileSuggestions.destination(forTyped: "example.com:8443", engine: .google) == "https://example.com:8443")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1191"))
    func dottedHostsWithPortsAndQueriesReachTypedDestinations() {
        for input in ["example.com:8443?q=1", "example.com:8443#frag", "router.local:8080?a=b#c"] {
            #expect(TypedURL.looksLikeURL(input))
        }
        #expect(TypedURL.navigation(typed: "example.com:8443?q=1", rowURL: nil, rowIsForTyped: false) == "https://example.com:8443?q=1")
        #expect(TypedURL.pinnedDestination("example.com:8443#frag") == "https://example.com:8443#frag")
        #expect(MobileSuggestions.destination(forTyped: "example.com:8443?q=1", engine: .google) == "https://example.com:8443?q=1")
        for input in ["3.14:80?x", "example.com:8443?q=1 x", "example.com:?q", "cra browser", "mailto:a@b.c", "tel:123"] {
            #expect(!TypedURL.looksLikeURL(input))
        }
        #expect(TypedURL.fromInput("mailto:a@b.c") == "mailto:a@b.c")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/2284"))
    func aQueryRightAfterTheHostIsAnAddress() {
        for input in ["jealous.dev?some=query", "example.com?q=1", "www.example.co.uk?a=b&c=d"] {
            #expect(TypedURL.looksLikeURL(input))
            #expect(TypedURL.looksLikeURL(input, filePaths: false))
        }
        #expect(TypedURL.fromInput("jealous.dev?some=query") == "https://jealous.dev?some=query")
        #expect(TypedURL.navigation(typed: "jealous.dev?some=query", rowURL: nil, rowIsForTyped: false) == "https://jealous.dev?some=query")
        #expect(TypedURL.pinnedDestination("jealous.dev?some=query") == "https://jealous.dev?some=query")
        #expect(MobileSuggestions.destination(forTyped: "jealous.dev?some=query", engine: .google) == "https://jealous.dev?some=query")
        // Still searches: a number for a TLD before the query, and words after it.
        for input in ["3.14?x", "chapter-2.16?x", "example.com?q=1 x"] {
            #expect(!TypedURL.looksLikeURL(input))
        }
    }

    /// Chromium's omnibox opens a host with a known TLD whatever follows it, and keeps one trailing dot
    /// (autocomplete_input.cc, url_fixer.cc): "example.com?q=1", "example.com#top" and "example.com." are
    /// addresses, not searches (Discord #help, 21 Dec 2026).
    @Test(arguments: [
        ("example.com?q=1", "https://example.com?q=1"),
        ("example.com?", "https://example.com?"),
        ("example.com#top", "https://example.com#top"),
        ("example.com?a=b#c", "https://example.com?a=b#c"),
        ("www.example.co.uk?ref=x", "https://www.example.co.uk?ref=x"),
        ("example.com?url=http://a.b", "https://example.com?url=http://a.b"),
        ("example.com.", "https://example.com."),
        ("www.example.com./path", "https://www.example.com./path"),
        ("example.com.?q=1", "https://example.com.?q=1"),
        ("example.com.:8443", "https://example.com.:8443"),
    ])
    func hostsWithQueriesFragmentsOrATrailingDotAreAddresses(input: String, url: String) {
        #expect(TypedURL.looksLikeURL(input))
        #expect(TypedURL.fromInput(input) == url)
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == url)
        #expect(MobileSuggestions.destination(forTyped: input, engine: .google) == url)
    }

    /// What still searches: a comma after a host (#512), digits for a TLD before a query (#545), two trailing
    /// dots, and abbreviations whose last part is one letter, which no TLD is ("e.g.", "U.S.").
    @Test func queriesAndDotsKeepTheSearchRule() {
        for input in ["example.com,", "3.14?x", "chapter-2.16#3", "3.14.", "e.g.", "i.e.", "U.S.", "a.m.", "e.g", "example.com..", ".example.com", "example.com?q 1"] {
            #expect(!TypedURL.looksLikeURL(input), "\(input)")
        }
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/900"))
    func homePathsExpandAndOtherTextKeepsItsRule() {
        #expect(TypedURL.fromInput("~/Desktop/a b.html", home: "/Users/me") == "file:///Users/me/Desktop/a%20b.html")
        #expect(TypedURL.fromInput("~", home: "/Users/me") == "file:///Users/me")
        for input in ["~foo", "~ 50", "cra browser"] {
            #expect(!TypedURL.looksLikeURL(input))
        }
        for input in ["/Users/me/a.html", "/"] {
            #expect(!TypedURL.looksLikeURL(input, filePaths: false))
        }
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/900"))
    func filePathsAreAddresses() {
        for input in ["/Users/me/notes/README.html", "/Users/me/My Notes/a b.html", "~/Desktop/a.html", "~", "/", "/r/swift"] {
            #expect(TypedURL.looksLikeURL(input))
        }
        for (input, expected) in [
            ("/Users/me/notes/README.html", "file:///Users/me/notes/README.html"),
            ("  /Users/me/My Notes/a b.html  ", "file:///Users/me/My%20Notes/a%20b.html"),
            ("/", "file:///"),
            ("/r/swift", "file:///r/swift"),
            ("/tmp/a#1?x=%20.html", "file:///tmp/a%231%3Fx=%2520.html"),
            ("/Users/me/dir/", "file:///Users/me/dir/"),
        ] {
            #expect(TypedURL.fromInput(input, home: "/Users/me") == expected)
        }
        #expect(TypedURL.pinnedDestination("/tmp/a.html") == "file:///tmp/a.html")
        #expect(TypedURL.navigation(typed: "/Users/me/a b.html", rowURL: nil, rowIsForTyped: false) == "file:///Users/me/a%20b.html")
    }

    @Test(arguments: [
        ("example.org/new?q=1", "https://example.org/new?q=1" as String?),
        ("  https://Example.com/a#b  ", "https://Example.com/a#b"),
        ("localhost:3000", "http://localhost:3000"),
        ("192.168.1.1/admin", "http://192.168.1.1/admin"),
        ("file:///tmp/a.html", "file:///tmp/a.html"),
        ("about:blank", "about:blank"),
        ("", nil),
        ("hello world", nil),
        ("notes", nil),
        ("javascript:alert(1)", nil),
        ("https://", nil),
        ("http:///path", nil),
    ])
    func pinnedDestination(input: String, url: String?) {
        #expect(TypedURL.pinnedDestination(input) == url)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/512"))
    func textTypedPastAGoToRowIsSearchedUnlessItIsAnAddress() {
        // Still the row's text: the row's address.
        #expect(TypedURL.navigation(typed: "example.com", rowURL: "https://example.com/", rowIsForTyped: true) == "https://example.com/")
        // A comma typed before the rows caught up: not an address, so it is searched.
        #expect(TypedURL.navigation(typed: "example.com,", rowURL: "https://example.com/", rowIsForTyped: false) == nil)
        // More of an address typed past the row: that address.
        #expect(TypedURL.navigation(typed: "example.com/shop", rowURL: "https://example.com/", rowIsForTyped: false) == "https://example.com/shop")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/545"), arguments: [
        ("chapter-2.16", false),
        ("3.14", false),
        ("v2.5", false),
        ("example.com", true),
        ("sub.example.co.uk/path", true),
        ("example.com:8080/a", true),
        ("192.168.1.1", true),
        ("localhost:3000", true),
    ])
    func aTopLevelDomainHasALetter(input: String, isAddress: Bool) {
        #expect(TypedURL.looksLikeURL(input) == isAddress)
    }

    /// "go/docs" opens a company's short link once "go" was entered as an address, over HTTP, as in Chromium's omnibox;
    /// Cra searched for it every time (YashashGaurav, GoLinks). Before that, and for "and/or" always, it is a search.
    @Test(.bug("https://github.com/crabrowser/cra/issues/2344"))
    func aOneWordHostTypedBeforeIsAnAddress() {
        for input in ["go/docs", "GO/docs", "go/docs/a?q=1#b", "go/no-go"] {
            #expect(TypedURL.looksLikeURL(input, typedHosts: ["go"]), "\(input)")
            #expect(!TypedURL.looksLikeURL(input), "\(input): never typed")
        }
        for input in ["and/or", "24/7", "km/h", "go", "go/docs and more", "gone/docs"] {
            #expect(!TypedURL.looksLikeURL(input, typedHosts: ["go"]), "\(input)")
        }
        #expect(TypedURL.fromInput("go/docs") == "http://go/docs")
        #expect(TypedURL.navigation(typed: "go/docs", rowURL: nil, rowIsForTyped: false, typedHosts: ["go"]) == "http://go/docs")
        #expect(TypedURL.navigation(typed: "go/docs", rowURL: nil, rowIsForTyped: false) == nil)
        #expect(SidebarAddressEdit.commit(typed: "go/docs", currentURL: "", pinned: false, typedHosts: ["go"]) { "search:" + $0 } == .load("http://go/docs"))
        #expect(SidebarAddressEdit.commit(typed: "go/docs", currentURL: "", pinned: false) { "search:" + $0 } == .load("search:go/docs"))
    }

    /// A slash at the end makes one word an address the first time too, as in Chromium's omnibox.
    @Test(.bug("https://github.com/crabrowser/cra/issues/2344"))
    func aOneWordHostWithASlashAtTheEndIsAnAddress() {
        for input in ["go/", "go/docs/", "intranet/"] {
            #expect(TypedURL.looksLikeURL(input), "\(input)")
            #expect(TypedURL.fromInput(input) == "http://" + input)
        }
        for input in ["24/7/", "and/or", "go /"] { #expect(!TypedURL.looksLikeURL(input), "\(input)") }
        #expect(TypedURL.fromInput("localhost/path") == "http://localhost/path")
    }

    /// Only hosts of one word, entered as an address (not just visited), in the bar's profile.
    @Test(.bug("https://github.com/crabrowser/cra/issues/2344"))
    func typedHostsComeFromTheProfilesTypedHistory() {
        let work = UUID()
        func entry(_ url: String, typed: Int?, profile: UUID?) -> HistoryEntry {
            var e = HistoryEntry(url: url, title: "", lastVisit: .now, visitCount: 1)
            e.typedCount = typed
            e.visited(in: profile)
            return e
        }
        let history = [entry("http://go/docs", typed: 1, profile: work), entry("http://Wiki/", typed: 2, profile: nil),
                       entry("http://seen/a", typed: nil, profile: work), entry("https://example.com/a", typed: 3, profile: work),
                       entry("http://[::1]/a", typed: 1, profile: work)]
        #expect(TypedURL.typedHosts(in: history, on: work) == ["go"])
        #expect(TypedURL.typedHosts(in: history, on: nil) == ["wiki"])
    }

    @Test func searchesAreNotAddresses() {
        #expect(!TypedURL.looksLikeURL("cra browser"))
        #expect(TypedURL.looksLikeURL("view-source:https://example.com"))
        #expect(TypedURL.fromInput("example.com") == "https://example.com")
        #expect(TypedURL.fromInput("localhost:3000/a") == "http://localhost:3000/a")
        #expect(TypedURL.fromInput("http://localhost:3000") == "http://localhost:3000")
        #expect(TypedURL.fromInput("mailto:a@example.com") == "mailto:a@example.com")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1248"), arguments: [
        ("localhosting.com", "https://localhosting.com"),
        ("localhosting.com:3000", "https://localhosting.com:3000"),
        ("localhost.evil.example/login", "https://localhost.evil.example/login"),
        ("localhost", "http://localhost"),
        ("localhost:3000", "http://localhost:3000"),
        ("localhost/path", "http://localhost/path"),
        ("localhost:3000/path?q#f", "http://localhost:3000/path?q#f"),
        ("localhost?q=1", "http://localhost?q=1"),
        ("localhost.", "http://localhost."),
        ("localhost:", "http://localhost:"),
        ("cra.localhost:18766", "https://cra.localhost:18766"),
        ("app.localhost", "https://app.localhost"),
        ("127.0.0.1:8080", "http://127.0.0.1:8080"),
    ])
    func onlyLocalhostItselfOpensOverHTTP(input: String, url: String) {
        #expect(TypedURL.fromInput(input) == url)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3086"), arguments: [
        ("[::1]", "http://[::1]"),
        ("[::1]:8080", "http://[::1]:8080"),
        ("[2001:db8::A]:65535/Admin?q=1#top", "http://[2001:db8::A]:65535/Admin?q=1#top"),
        ("[::ffff:192.0.2.1]?q=1", "http://[::ffff:192.0.2.1]?q=1"),
        ("https://[::1]:8443", "https://[::1]:8443"),
        ("::1", nil), ("[:::1]", nil), ("[example]", nil), ("[::1", nil),
        ("[::1]:65536", nil), ("[::1]:abc", nil), ("[::1]@example.com", nil),
    ] as [(String, String?)])
    func bracketedIPv6(input: String, url: String?) {
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == url)
    }

    /// As in Chromium's omnibox (autocomplete_input_unittest.cc, "http://foo/bar baz"): once a scheme names the kind of
    /// address, a space after the host is part of it. A space in the host makes it a search.
    @Test(.bug("https://github.com/crabrowser/cra/issues/3091"), arguments: [
        ("https://en.wikipedia.org/w/index.php?search=hello world", "https://en.wikipedia.org/w/index.php?search=hello%20world"),
        ("  https://example.com/my page?q=a  b#the end ", "https://example.com/my%20page?q=a%20%20b#the%20end"),
        ("https://example.com?q=a b", "https://example.com?q=a%20b"),
        ("https://example.com/a%20b c", "https://example.com/a%20b%20c"),
        ("HTTP://localhost:3000/a b", "HTTP://localhost:3000/a%20b"),
        ("obsidian://open?vault=My Notes", "obsidian://open?vault=My%20Notes"),
        ("file:///Users/me/My File.pdf", "file:///Users/me/My%20File.pdf"),
        ("https://example.com is down", nil), ("https://example.com ?q=a", nil), ("https:// example.com/a", nil),
        ("https:///a b", nil), ("https://", "https://"), ("what is https://example.com/a b", nil),
        ("example.com?q=a b", nil), ("example.com/a b", nil), ("cra browser", nil),
    ] as [(String, String?)])
    func aSpaceAfterTheHostOfAFullAddressIsPartOfIt(input: String, url: String?) {
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == url)
        if let url { #expect(TypedURL.fromInput(input) == url) }
    }

    /// The iPhone's bar, a pinned tab's address and the sidebar's address field read it the same way.
    @Test(.bug("https://github.com/crabrowser/cra/issues/3091"))
    func aFullAddressWithASpaceOpensFromEveryField() {
        let typed = "https://example.com/find?q=hello world", url = "https://example.com/find?q=hello%20world"
        #expect(MobileSuggestions.destination(forTyped: typed, engine: .google) == url)
        #expect(TypedURL.pinnedDestination(typed) == url)
        // The iPhone opens no files, so a file's address with a space stays a search there.
        #expect(!TypedURL.looksLikeURL("file:///a b", filePaths: false))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3160"), arguments: [
        ("file:/tmp/Project notes.pdf", "file:/tmp/Project%20notes.pdf"),
        ("FILE://localhost/tmp/My%20File 2", "file://localhost/tmp/My%20File%202"),
        ("View-Source:https://example.com/a b?q=x y#z", "view-source:https://example.com/a%20b?q=x%20y#z"),
        ("view-source:http://[::1]:8080/?q=two words", "view-source:http://[::1]:8080/?q=two%20words"),
        ("file:some words", nil), ("file://server/share notes", nil),
        ("view-source:https://example.com is down", nil), ("view-source:https:///a b", nil),
        ("view-source:two words", nil), ("view-source:view-source:https://example.com/a b", nil),
    ] as [(String, String?)])
    func spacesInLocalFileAndSourceAddresses(input: String, url: String?) {
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == url)
        #expect(TypedURL.pinnedDestination(input) == url)
        if input.lowercased().hasPrefix("file:") { #expect(!TypedURL.looksLikeURL(input, filePaths: false)) }
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3130"), arguments: [
        ("ABOUT:blank", "about:blank"), ("View-Source:https://example.com/Ab", "view-source:https://example.com/Ab"),
        ("DATA:text/plain,Hello", "data:text/plain,Hello"), ("File:/tmp/Test", "file:/tmp/Test"), ("FILE:///tmp/Test", "file:///tmp/Test"),
    ])
    func schemeCasePreservesTheAddress(input: String, opens: String) {
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == opens)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3082"), arguments: ["LOCALHOST", "LocalHost/Admin?Key=Value"])
    func localhostIgnoresCase(input: String) {
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == "http://" + input)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1248"))
    func localhostPrefixesReachTypedDestinations() {
        for input in ["localhost@evil.example", "localhost:3000@evil.example", "localhostfoo", "user@example.com"] {
            #expect(!TypedURL.looksLikeURL(input))
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == nil)
            #expect(TypedURL.pinnedDestination(input) == nil)
            #expect(MobileSuggestions.destination(forTyped: input, engine: .google) == MobileSearch.google.searchURL(input))
        }
        for input in ["localhost@evil.example", "user@example.com"] {
            #expect(TypedURL.fromInput(input) == "https://" + input)
        }
        for input in ["localhosting.com", "localhost.evil.example/login", "localhost", "localhost:3000/path?q#f"] {
            #expect(TypedURL.looksLikeURL(input))
        }
        #expect(TypedURL.pinnedDestination("localhost.evil.example/login") == "https://localhost.evil.example/login")
        #expect(TypedURL.navigation(typed: "localhosting.com", rowURL: nil, rowIsForTyped: false) == "https://localhosting.com")
        #expect(MobileSuggestions.destination(forTyped: "localhosting.com:3000", engine: .google) == "https://localhosting.com:3000")
    }

    @Test(arguments: [
        ("127.0.0.1?q=1", "http://127.0.0.1?q=1"),
        ("127.0.0.1#top", "http://127.0.0.1#top"),
        ("127.0.0.1?q=1#top", "http://127.0.0.1?q=1#top"),
        ("127.0.0.1:8080?q=1", "http://127.0.0.1:8080?q=1"),
        ("127.0.0.1:8080#top", "http://127.0.0.1:8080#top"),
        ("192.0.2.1?foo=bar", "http://192.0.2.1?foo=bar"),
        ("127.0.0.1?", "http://127.0.0.1?"),
        ("127.0.0.1#", "http://127.0.0.1#"),
        ("0.0.0.0", "http://0.0.0.0"),
        ("255.255.255.255", "http://255.255.255.255"),
    ])
    func ipv4WithQueryFragmentAndBoundaryOctetsAreAddresses(input: String, url: String) {
        #expect(TypedURL.looksLikeURL(input), "\(input)")
        #expect(TypedURL.fromInput(input) == url, "\(input)")
        #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == url, "\(input)")
        #expect(TypedURL.pinnedDestination(input) == url, "\(input)")
        #expect(MobileSuggestions.destination(forTyped: input, engine: .google) == url, "\(input)")
    }

    @Test func invalidIPv4OctetsAndSuffixesAreNotIPv4Addresses() {
        for input in ["999.999.999.999", "256.0.0.1", "192.168.1.256", "300.1.2.3:8080/path", "10.0.0.999?q=1"] {
            #expect(!TypedURL.looksLikeURL(input), "\(input)")
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == nil, "\(input)")
            #expect(TypedURL.pinnedDestination(input) == nil, "\(input)")
            #expect(MobileSuggestions.destination(forTyped: input, engine: .google) == MobileSearch.google.searchURL(input), "\(input)")
        }
        for input in ["127.0.0.1?q 1", "127.0.0.1?q\t1", "127.0.0.1:?q", "127.0.0.1@evil.example"] {
            #expect(!TypedURL.looksLikeURL(input), "\(input)")
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == nil, "\(input)")
            #expect(TypedURL.pinnedDestination(input) == nil, "\(input)")
            #expect(MobileSuggestions.destination(forTyped: input, engine: .google) == MobileSearch.google.searchURL(input), "\(input)")
        }
        #expect(TypedURL.looksLikeURL("999.999.999.com"))
        #expect(TypedURL.fromInput("999.999.999.com") == "https://999.999.999.com")
        #expect(TypedURL.fromInput("1.2.3.4.example.com") == "https://1.2.3.4.example.com")
        #expect(TypedURL.fromInput("127.0.0.1@evil.example") == "https://127.0.0.1@evil.example")
        #expect(TypedURL.fromInput("999.999.999.999") == "https://999.999.999.999")
        #expect(TypedURL.fromInput("999.999.999.999:8080") == "https://999.999.999.999:8080")
        #expect(TypedURL.fromInput("127.0.0.1:8080?q=1") == "http://127.0.0.1:8080?q=1")
    }


    /// A device on the local network has no certificate a browser trusts: its name opens over HTTP, as in Chromium.
    @Test(.bug("https://github.com/crabrowser/cra/issues/2958"))
    func namesOnTheLocalNetworkOpenOverHTTP() {
        for input in ["demo.local", "demo.lan", "demo.local:8080", "Demo.LAN:8080/admin?a=1#b", "demo.local.", "nas.home.arpa",
                      "wiki.corp/page", "a.b.internal"] {
            #expect(TypedURL.fromInput(input) == "http://" + input)
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == "http://" + input)
        }
        #expect(TypedURL.fromInput("https://demo.local:8080") == "https://demo.local:8080", "an explicit scheme stays")
        for input in ["demolocal.com:8080", "local.example.com", "demo.local.example.com", "demo.land", "home.com/local"] {
            #expect(TypedURL.fromInput(input) == "https://" + input)
        }
    }

    /// A device's or a container's short name with its port is an address, over HTTP, as in Chromium's omnibox ("foo:81").
    /// It was searched, and read as a link of the kind "openwrt:".
    @Test(.bug("https://github.com/crabrowser/cra/issues/3039"))
    func aOneWordHostWithAPortIsAnAddress() {
        for input in ["openwrt:8080", "nas:5000/admin", "NAS:5000", "my-nas:5000?a=1#b", "nas2:65535", "pi_hole:80#top", "test:80/"] {
            #expect(TypedURL.looksLikeURL(input), "\(input)")
            #expect(TypedURL.fromInput(input) == "http://" + input)
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == "http://" + input)
            #expect(TypedURL.pinnedDestination(input) == "http://" + input)
            #expect(MobileSuggestions.destination(forTyped: input, engine: .google) == "http://" + input)
        }
        #expect(TypedURL.fromInput("https://openwrt:8080") == "https://openwrt:8080", "an explicit scheme stays")
        #expect(TypedURL.fromInput("example.com:8443") == "https://example.com:8443", "a dotted host keeps its rule")
    }

    /// Still searches: the word alone, a time or a ratio, no port or none there is, more than a port after the colon.
    /// And a word that is a link's own kind keeps it: "tel:123" is a number to call.
    @Test(.bug("https://github.com/crabrowser/cra/issues/3039"))
    func aWordAndAColonThatNameNoPortAreNotAnAddress() {
        for input in ["openwrt", "openwrt:", "12:30", "16:9", "openwrt:0", "openwrt:65536", "openwrt:123456", "john:3:16", "site:example.com",
                      "openwrt:80a", "openwrt:8080 login", "a@openwrt:80", "tel:123", "TEL:112", "sms:12345", "facetime:123", "javascript:1"] {
            #expect(!TypedURL.looksLikeURL(input), "\(input)")
            #expect(TypedURL.navigation(typed: input, rowURL: nil, rowIsForTyped: false) == nil, "\(input)")
        }
        for input in ["tel:123", "TEL:112", "sms:12345", "javascript:1", "about:1", "data:1", "file:1", "openwrt:65536"] {
            #expect(TypedURL.fromInput(input) == input)
        }
    }
}
