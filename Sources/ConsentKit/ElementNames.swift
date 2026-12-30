/// The names of the elements each screen draws, as the parity file writes them. A test holds the
/// file's screens to these, so a new element cannot be left undrawn.
enum ElementNames {
    static let bannerButtons: Set<String> = [
        "button", "button, with California\u{2019}s icon under a US rule",
    ]

    static let bannerWords: Set<String> = [
        "title, for a screen reader only", "what runs without a question", "the question",
        "the withdrawal sentence, the settings link inside it", "the notice",
        "that information may be sold", "Do Not Sell or Share, a sentence",
        "the policy link, a sentence", "how many companies would receive data",
    ]

    /// Never in an app, which has no privacy signal.
    static let notInApps: Set<String> = ["the privacy signal\u{2019}s line"]

    static let choices: Set<String> = [
        "title", "close", "the window\u{2019}s first sentence",
        "Do Not Sell or Share, across the window", "the California line",
        "a purpose: its name, its switch, its sentence, its scripts, the signal\u{2019}s lock",
        "the companies that receive data", "where they may be", "button", "the consent ID",
        "the policy link", "the right Do Not Sell or Share is for",
        "that data may be processed in other countries",
        "at the end of the intro: how long a choice is kept",
        "after the intro: that these tools can identify the visitor or build a profile",
        "under the measuring and the advertising switch: what data these tools use",
    ]
}
