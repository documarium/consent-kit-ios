/// Puts a screen together from the settings, the decision and the words.
enum Builder {
    private static func input(_ d: Drawn) -> Elements.Input {
        let c = d.config
        return Elements.Input(rule: d.rule, purposes: c.purposes, policyUrl: c.policyUrl,
                              ownReopenLink: c.ownReopenLink, measuringSold: c.measuringSold,
                              recipients: c.recipients?.names.count ?? 0,
                              abroad: c.recipients?.abroad, elsewhere: d.elsewhere)
    }

    private static func buttons(_ parity: Parity, _ screen: String, _ w: Words) -> [Action] {
        parity.row(screen).map { Action(action: $0.action, label: w.t($0.key)) }
    }

    private static func policy(_ d: Drawn, _ w: Words) -> Link? {
        Links.safe(d.config.policyUrl).map { Link(label: w.t("policy"), url: $0) }
    }

    static func banner(_ parity: Parity, _ d: Drawn, _ w: Words, _ decision: Decide.Decision,
                       middle: Bool) -> Banner? {
        let c = d.config
        let kind: Banner.Kind = decision.ask == .notice ? .notice : .first
        guard let elements = Elements.shown(parity, kind.rawValue, input(d)) else { return nil }
        var b = Banner(drawn: d, kind: kind, rightToLeft: w.rightToLeft, elements: elements)
        b.policy = policy(d, w)
        b.stop = w.fullStop
        b.buttons = buttons(parity, kind.rawValue, w)
        if kind == .first {
            b.middle = middle
            b.label = w.t("title", ["name": c.name])
            let running = Words.runningUnasked(c.purposes, d.rule)
            let first = w.firstWords(c.name,
                                     running: running.isEmpty ? nil
                                         : w.purposeList(running, c.scripts),
                                     asking: w.purposeList(decision.asking, c.scripts),
                                     receives: d.rule.texts == "eu"
                                         ? w.receivesWords(c.recipients) : nil)
            b.lead = first.0
            b.end = first.1
            b.settings = w.settings(usLinks: d.rule.usLinks, ownReopenLink: c.ownReopenLink)
        } else {
            b.label = w.t("notice.label")
            b.lead = w.noticeWords(c.name, w.purposeList(c.purposes, c.scripts),
                                   sale: Words.saysSale(d.rule.texts, c.purposes, c.measuringSold))
            if d.rule.usLinks && c.ownReopenLink { b.doNotSell = w.t("doNotSell") }
            b.californiaIcon = d.rule.usLinks
        }
        return b
    }

    /// `consentId` is `nil` until a first choice has made one: its line is then left out.
    static func window(_ parity: Parity, _ d: Drawn, _ w: Words, _ granted: Choices,
                       consentId: String?, marketingFirst: Bool) -> ChoicesWindow? {
        let c = d.config
        guard let elements = Elements.shown(parity, "choices", input(d)) else { return nil }
        var m = ChoicesWindow(drawn: d, rightToLeft: w.rightToLeft, elements: elements)
        m.title = w.settings(usLinks: d.rule.usLinks, ownReopenLink: c.ownReopenLink)
        m.close = w.t("choices.close")
        m.intro = w.t("choices.intro", ["name": c.name]) + " "
            + w.t("choices.change", ["button": m.title])
            + (Words.saysKept(d.rule.id) ? " " + w.t("choices.kept") : "")
        if Words.saysProfiles(d.rule.id, c.purposes) { m.profiles = w.t("choices.profiles") }
        if d.rule.usLinks {
            m.doNotSell = w.t("doNotSell")
            m.doNotSellRight = w.t("doNotSell.right")
            if let url = Links.safe(c.limitUrl) {
                m.limitText = w.t("limit.yes")
                m.limit = Link(label: w.t("limit.link"), url: url)
            } else {
                m.limitText = w.t(c.hasLimit && c.limitUrl == nil ? "limit.none" : "limit.unknown")
            }
        }
        var order = c.purposes
        if marketingFirst, let at = order.firstIndex(of: .marketing) {
            order.remove(at: at)
            order.insert(.marketing, at: 0)
        }
        for p in order {
            var names: [String] = []
            for s in c.scripts where s.purpose == p.key && !names.contains(s.name) {
                names.append(s.name)
            }
            m.purposes.append(PurposeRow(
                purpose: p, title: w.t("row.\(p.key).title"), text: w.t("row.\(p.key).text"),
                uses: Words.saysUses(d.rule.id, p) ? w.t("row.uses") : nil,
                usedBy: names.isEmpty ? nil
                    : w.t("usedBy", ["names": names.joined(separator: ", ")]),
                checked: granted[p]))
        }
        if let r = c.recipients, !r.names.isEmpty {
            let around = w.splitAt("recipients", "names", ["count": String(r.count)])
            m.recipientsBefore = around.0
            m.recipientsSeparator = w.t("list.separator")
            m.recipients = r.names.enumerated().map { i, name in
                Link(label: name, url: i < r.links.count ? Links.safe(r.links[i]) : nil)
            }
            var abroad = ""
            if d.rule.texts == "eu", let where_ = r.abroad {
                abroad = " " + w.t(where_ == "us" ? "recipients.abroad.us" : "recipients.abroad")
            } else if d.elsewhere {
                // A company that keeps the data in Europe keeps it in another country too.
                abroad = " " + w.t(r.abroad == "us"
                                   ? "recipients.elsewhere.us" : "recipients.elsewhere")
            }
            m.recipientsAfter = (r.count > r.names.count ? " …" : "") + around.1 + abroad
        }
        m.buttons = buttons(parity, "choices", w)
        m.consentId = consentId.map { w.t("consentId", ["id": $0]) }
        m.policy = policy(d, w)
        return m
    }
}
