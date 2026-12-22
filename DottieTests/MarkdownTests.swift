import Testing
@testable import Dottie

struct MarkdownTests {
    @Test func stripsMarkdownDownToPlainText() {
        let body = """
        > @anna-test earlier you said this
        > and this

        ## Heading
        Please look at **this** `value` and the [design doc](https://example.com/doc).
        ![screenshot](https://example.com/shot.png)
        <img width="400" src="https://example.com/shot2.png">
        <!-- hidden note -->
        ```swift
        let secret = 1
        ```
        Keep snake_case and _drop_ the ~~emphasis~~.
        """
        #expect(Markdown.excerpt(of: body)
            == "Heading Please look at this value and the design doc. Keep snake_case and drop the emphasis.")
    }

    @Test func unclosedCodeFenceIsDropped() {
        #expect(Markdown.excerpt(of: "Before\n```\nlet a = 1") == "Before")
    }
}
