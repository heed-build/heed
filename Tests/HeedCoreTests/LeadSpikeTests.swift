@testable import HeedCore
import Testing

struct LeadSpikeTests {
    @Test func theSwarmServerListsItsToolsAndRoutesACall() throws {
        let calls = LiveLog<String>()
        let server = SwarmMCPServer { tool, input in
            calls.append("\(tool) \(input?["question"]?.string ?? "")")
            return RecallToolResult(text: "asked", isError: false)
        }
        let list = try #require(server.handle(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#))
        let names = JSONValue.parse(list)?["result"]?["tools"]?.array?.compactMap { $0["name"]?.string }
        #expect(names == ["ask", "note", "report"])
        let call = try #require(server.handle(
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"ask","arguments":{"question":"Q?"}}}"#
        ))
        #expect(JSONValue.parse(call)?["result"]?["content"]?.array?.first?["text"]?.string == "asked")
        #expect(calls.all == ["ask Q?"])
        let unknown = try #require(server
            .handle(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"rm"}}"#))
        #expect(JSONValue.parse(unknown)?["error"]?["code"]?.int == -32602)
        #expect(server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    }

    @Test func aQuestionCardTakesOneAnswerAndTheDigestKeepsIt() {
        var feed = LeadFeed()
        feed.agent("Hel")
        feed.agent("lo")
        let question = feed.ask("Which?", options: ["a", "b"])
        #expect(feed.items.first == .agent("Hello"))
        #expect(feed.openQuestions.map(\.id) == [question.id])
        let first = feed.answer(question.id, with: "a")
        let second = feed.answer(question.id, with: "b")
        #expect(first)
        #expect(!second, "a card is answered once")
        #expect(feed.openQuestions.isEmpty)
        for index in 0 ..< 30 {
            feed.line("n\(index)")
        }
        #expect(feed.digest(last: 3).contains("the owner answered \"a\""), "decisions outlive the window")
    }

    @Test func aLeadSessionIsLockedToReadToolsAndNamesTheServer() {
        let params = ACP.leadSessionParams(cwd: "/r", mcpServers: [["name": "heed-swarm"]], serverName: "heed-swarm")
        #expect(params["mcpServers"]?.array?.count == 1)
        let settings = params["_meta"]?["claudeCode"]?["options"]?["settings"]
        #expect(settings?["permissions"]?["allow"]?.array?.compactMap(\.string).contains("mcp__heed-swarm") == true)
        #expect(settings?["permissions"]?["deny"]?.array?.compactMap(\.string).contains("Bash") == true)
        #expect(params["_meta"]?["claudeCode"]?["options"]?["settingSources"]?.array?.isEmpty == true)
    }
}
