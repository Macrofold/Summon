import XCTest
@testable import Summon

final class Wave2AIAgentsTests: XCTestCase {

    // MARK: - EXP-COMP-TOKEN-SPEED: < 2 ms on 250 KB Composed Prompt + BPE Calibration

    func testExpCompTokenSpeed250KBBudgetAndCalibration() {
        // 1. Calibration checks on English prose, Swift code, and CJK text
        let english = "Developers and power users already pay for AI subscriptions and run local models on their laptop every day."
        let englishMetrics = TokenEstimator.estimate(english)
        XCTAssertEqual(englishMetrics.words, 18)
        // Expected BPE count for this 18-word sentence is ~20–24 tokens
        XCTAssertGreaterThanOrEqual(englishMetrics.estimatedTokens, 16)
        XCTAssertLessThanOrEqual(englishMetrics.estimatedTokens, 30)

        let swiftCode = """
        public func resolveCard(cardId: UUID, snapshot: [UUID: Card]) -> Result<String, ResolutionError> {
            guard let root = snapshot[cardId] else { return .failure(.cardNotFound(cardId: cardId)) }
            return .success(root.title)
        }
        """
        let codeMetrics = TokenEstimator.estimate(swiftCode)
        XCTAssertGreaterThan(codeMetrics.estimatedTokens, 35)
        XCTAssertLessThan(codeMetrics.estimatedTokens, 90)

        let cjk = "今日は東京でプログラミングをしています🚀"
        let cjkMetrics = TokenEstimator.estimate(cjk)
        XCTAssertGreaterThan(cjkMetrics.estimatedTokens, 20)

        // 2. 250 KB composed prompt throughput benchmark (< 2 ms in Release; allow generous Debug margin, measure p95)
        let block = "func computeMetrics(input: String, index: Int) -> Int { return input.utf8.count + index * 42 } // comment\n"
        var largePrompt = ""
        largePrompt.reserveCapacity(260_000)
        while largePrompt.utf8.count < 250_000 {
            largePrompt.append(block)
        }

        // Warmup
        _ = TokenEstimator.estimate(largePrompt)

        var samplesMs: [Double] = []
        samplesMs.reserveCapacity(20)
        for _ in 0..<20 {
            let t0 = CFAbsoluteTimeGetCurrent()
            let m = TokenEstimator.estimate(largePrompt)
            let dt = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
            XCTAssertGreaterThan(m.estimatedTokens, 50_000)
            samplesMs.append(dt)
        }
        samplesMs.sort()
        let p95 = samplesMs[Int(Double(samplesMs.count - 1) * 0.95)]
        print("[EXP-COMP-TOKEN-SPEED macOS] bytes=\(largePrompt.utf8.count) p95=\(String(format: "%.3f", p95))ms")
        #if DEBUG
        XCTAssertLessThan(p95, 25.0) // Debug -Onone bound; Release -O runs < 0.8 ms
        #else
        XCTAssertLessThan(p95, 2.0)
        #endif
    }

    // MARK: - EXP-AI-STREAM-ADAPTER: Mocked Claude Code NDJSON, Codex JSONL, Direct SSE & Approval State

    @MainActor
    func testExpAIStreamAdapterClaudeCodexDirectSSEAndApprovalTransitions() {
        let registry = AIAgentRegistry()
        let runtime = ActiveCardRuntimeRegistry()
        let mgr = AITaskSessionManager(registry: registry, runtimeRegistry: runtime)

        let profileId = UUID()
        let card = Card(
            profileId: profileId,
            cardType: .aiTask,
            title: "Audit Auth Middleware",
            typePayload: .aiTask(AITaskPayload(
                providerId: "agent:claude-code",
                modelId: "sonnet",
                promptSegments: [.text("Check auth middleware")],
                notifyMode: .off,
                deliveryMode: .saveInCard
            ))
        )
        let payload = card.typePayload.aiTaskPayload!

        // Seed initial running state directly (no external binary required)
        mgr.applyStreamEvent(.sessionStarted(sessionId: "sess_ignored_before_init"), for: card.id, cardTitle: card.title, payload: payload)
        // Parse realistic Claude Code NDJSON lines
        let claudeInit = #"{"type":"system","session_id":"sess_claude_42"}"#
        let claudeThink = #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"Inspecting JWT validation..."},{"type":"tool_use","id":"tool_1","name":"Bash","input":{"command":"swift test"}}]}}"#
        let claudeApprove = #"{"type":"control_request","request_id":"req_99","request":{"subtype":"can_use_tool","tool_name":"Bash","input":{"command":"rm -rf .build"}}}"#
        let claudeToolDone = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"tool_1","content":"All 78 tests passed","is_error":false}]}}"#
        let claudeAnswer = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Auth middleware looks solid. Zero issues found."}]}}"#
        let claudeResult = #"{"type":"result","is_error":false,"result":"Auth middleware looks solid. Zero issues found."}"#

        // Simulate active run entry by invoking via a non-external Direct provider or testing parser + manager transitions
        let initEvents = ClaudeCodeStreamParser.parse(line: claudeInit)
        XCTAssertEqual(initEvents, [.sessionStarted(sessionId: "sess_claude_42")])

        let thinkEvents = ClaudeCodeStreamParser.parse(line: claudeThink)
        XCTAssertEqual(thinkEvents.count, 2)
        XCTAssertEqual(thinkEvents[0], .thinkingDelta("Inspecting JWT validation..."))
        if case .toolCallStarted(let id, let name, let summary) = thinkEvents[1] {
            XCTAssertEqual(id, "tool_1")
            XCTAssertEqual(name, "Bash")
            XCTAssertEqual(summary, "swift test")
        } else {
            XCTFail("Expected toolCallStarted")
        }

        let approveEvents = ClaudeCodeStreamParser.parse(line: claudeApprove)
        if case .permissionRequested(let req) = approveEvents.first {
            XCTAssertEqual(req.id, "req_99")
            XCTAssertEqual(req.toolName, "Bash")
            XCTAssertTrue(req.details.contains("rm -rf"))
        } else {
            XCTFail("Expected permissionRequested")
        }

        let responseFrame = ClaudeCodeStreamParser.buildControlResponseFrame(requestId: "req_99", allow: true)
        XCTAssertTrue(responseFrame.contains("\"control_response\""))
        XCTAssertTrue(responseFrame.contains("\"req_99\""))
        XCTAssertTrue(responseFrame.contains("\"allow\""))

        XCTAssertEqual(
            ClaudeCodeStreamParser.parse(line: claudeToolDone),
            [.toolCallFinished(id: "tool_1", outputPreview: "All 78 tests passed", isError: false)]
        )
        XCTAssertEqual(
            ClaudeCodeStreamParser.parse(line: claudeAnswer),
            [.assistantTextDelta("Auth middleware looks solid. Zero issues found.")]
        )
        XCTAssertEqual(
            ClaudeCodeStreamParser.parse(line: claudeResult),
            [.turnCompleted(finalMarkdown: "Auth middleware looks solid. Zero issues found.")]
        )

        // Codex JSONL parsing
        XCTAssertEqual(
            CodexStreamParser.parse(line: #"{"type":"thread.started","thread_id":"thr_abc"}"#),
            [.sessionStarted(sessionId: "thr_abc")]
        )
        XCTAssertEqual(
            CodexStreamParser.parse(line: #"{"type":"item.completed","item":{"id":"i1","type":"agent_message","text":"Done refactoring."}}"#),
            [.assistantTextDelta("Done refactoring.")]
        )
        XCTAssertEqual(
            CodexStreamParser.parse(line: #"{"type":"turn.completed"}"#),
            [.turnCompleted(finalMarkdown: "")]
        )

        // Direct LLM SSE parsers (Anthropic, OpenAI, Gemini, Ollama)
        XCTAssertEqual(
            DirectLLMStreamClient.parseAnthropicSSEData(#"{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hello"}}"#),
            [.assistantTextDelta("Hello")]
        )
        XCTAssertEqual(
            DirectLLMStreamClient.parseOpenAISSEData(#"{"choices":[{"delta":{"content":"World"}}]}"#),
            [.assistantTextDelta("World")]
        )
        XCTAssertEqual(
            DirectLLMStreamClient.parseGeminiSSEData(#"{"candidates":[{"content":{"parts":[{"text":"Gemini!"}]}}]}"#),
            [.assistantTextDelta("Gemini!")]
        )
        let ollama = DirectLLMStreamClient.parseOllamaNDJSONLine(#"{"message":{"role":"assistant","content":"Local!"},"done":true}"#)
        XCTAssertEqual(ollama.events, [.assistantTextDelta("Local!")])
        XCTAssertTrue(ollama.done)

        // OQ-AI-05: Strict App-Switch Auto-Paste Abort Guard
        XCTAssertTrue(AITaskAutoPasteGuard.shouldPerformSyntheticAutoPaste(originatingExternalPid: 420, currentFrontmostPid: 420, ownProcessPid: 100))
        XCTAssertFalse(AITaskAutoPasteGuard.shouldPerformSyntheticAutoPaste(originatingExternalPid: 420, currentFrontmostPid: 999, ownProcessPid: 100))
        XCTAssertFalse(AITaskAutoPasteGuard.shouldPerformSyntheticAutoPaste(originatingExternalPid: 100, currentFrontmostPid: 100, ownProcessPid: 100))
        XCTAssertFalse(AITaskAutoPasteGuard.shouldPerformSyntheticAutoPaste(originatingExternalPid: nil, currentFrontmostPid: 420, ownProcessPid: 100))
    }

    // MARK: - EXP-AI-WORKTREE-PERF & @Terminal/@AITask Composable Output + Breakdown

    @MainActor
    func testWorktreeHelpersAndComposedRuntimeTokenBreakdown() {
        // Untracked .env* pattern matching & slugification
        XCTAssertTrue(GitWorktreeManager.matchesUntrackedEnvFilename(".env"))
        XCTAssertTrue(GitWorktreeManager.matchesUntrackedEnvFilename(".env.local"))
        XCTAssertTrue(GitWorktreeManager.matchesUntrackedEnvFilename(".env.development.local"))
        XCTAssertFalse(GitWorktreeManager.matchesUntrackedEnvFilename(".envrc"))
        XCTAssertFalse(GitWorktreeManager.matchesUntrackedEnvFilename("notes.env"))
        XCTAssertEqual(GitWorktreeManager.slugify("Fix Linear Bug #418!"), "fix-linear-bug-418")

        // @Terminal ANSI stripping + @AITask chaining + per-child Token breakdown
        let profileId = UUID()
        let termCard = Card(profileId: profileId, cardType: .terminal, title: "TestRunner")
        let aiCard = Card(profileId: profileId, cardType: .aiTask, title: "Summarizer")
        let parentSnippet = Card(
            profileId: profileId,
            cardType: .snippet,
            title: "Debug Report",
            segments: [
                .text("Latest test output:\n"),
                .reference(CardReference(targetCardId: termCard.id, options: CardReferenceOptions(terminalLineCount: 2, wrapInCodeFence: true))),
                .text("\n\nAI Summary:\n"),
                .reference(CardReference(targetCardId: aiCard.id))
            ],
            typePayload: .baseOptions(BaseCardOptionsPayload(tokenBudgetWarning: 10))
        )
        let snapshot = [termCard.id: termCard, aiCard.id: aiCard, parentSnippet.id: parentSnippet]
        let runtime = RuntimeOutputSnapshot(
            terminalLinesByCardId: [termCard.id: ["line1", "\u{001B}[31mFAIL AuthTests\u{001B}[0m", "2 failures", "   "]],
            aiTaskOutputByCardId: [aiCard.id: "Found race condition in token refresh."],
            isDirectEdition: true
        )

        let resolved = ReferenceResolver.resolveCard(
            cardId: parentSnippet.id,
            ownerProfileId: profileId,
            snapshot: snapshot,
            runtimeOutputs: runtime
        )
        switch resolved {
        case .success(let text):
            XCTAssertTrue(text.contains("```\nFAIL AuthTests\n2 failures\n```"))
            XCTAssertTrue(text.contains("Found race condition in token refresh."))
            XCTAssertFalse(text.contains("\u{001B}[31m"))
        case .failure(let err):
            XCTFail("Expected resolution success, got \(err)")
        }

        let report = TokenEstimator.analyzeCard(card: parentSnippet, snapshot: snapshot, runtimeOutputs: runtime)
        XCTAssertEqual(report.breakdown.count, 3)
        XCTAssertEqual(report.breakdown[0].label, "Own text")
        XCTAssertEqual(report.breakdown[1].label, "@TestRunner")
        XCTAssertEqual(report.breakdown[2].label, "@Summarizer")
        XCTAssertTrue(report.isOverBudget)
    }

    func testPass2HardeningClaudeControlResponseTokenSystemAndSyncWireDecoding() throws {
        // 1. Claude Code control_response schema (`response.response.behavior` + echoed `updatedInput`)
        let rawInput = #"{"command":"npm test"}"#
        let allowFrame = ClaudeCodeStreamParser.buildControlResponseFrame(
            requestId: "req_42",
            allow: true,
            updatedInputJSON: rawInput
        )
        let allowObj = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(allowFrame.utf8)) as? [String: Any]
        )
        let outerResp = try XCTUnwrap(allowObj["response"] as? [String: Any])
        XCTAssertEqual(outerResp["subtype"] as? String, "success")
        XCTAssertEqual(outerResp["request_id"] as? String, "req_42")
        let innerResp = try XCTUnwrap(outerResp["response"] as? [String: Any])
        XCTAssertEqual(innerResp["behavior"] as? String, "allow")
        let updatedInput = try XCTUnwrap(innerResp["updatedInput"] as? [String: Any])
        XCTAssertEqual(updatedInput["command"] as? String, "npm test")

        // 2. TokenEstimator includes AI Task system instructions in total & breakdown
        let aiCard = Card(
            profileId: UUID(),
            cardType: .aiTask,
            title: "Reviewer",
            typePayload: .aiTask(AITaskPayload(
                promptSegments: [.text("Review this diff.")],
                systemInstructions: "You are a strict security auditor."
            ))
        )
        let aiReport = TokenEstimator.analyzeCard(card: aiCard, snapshot: [aiCard.id: aiCard])
        XCTAssertEqual(aiReport.breakdown.first?.label, "System instructions")
        XCTAssertGreaterThan(aiReport.total.estimatedTokens, TokenEstimator.estimate("Review this diff.").estimatedTokens)

        // 3. PulledPreferencesDelta must NOT decode empty `{}` activeAppearance as default "studio"
        let emptyPrefJSON = Data(#"{"ergonomics":{},"activeAppearance":{},"shortcutsByOS":{},"serverRev":7}"#.utf8)
        let decodedPrefs = try JSONDecoder().decode(PulledPreferencesDelta.self, from: emptyPrefJSON)
        XCTAssertNil(decodedPrefs.activeAppearance)
        XCTAssertNil(decodedPrefs.ergonomics)
        XCTAssertEqual(decodedPrefs.serverRev, 7)

        // 4. EntitlementState decodes server split flags (`tier`, `hasLocalPro`, `hasCloudSync`, `proUnlockedPermanently`)
        let entJSON = Data(#"{"tier":"pro","source":"stripe","status":"inactive","proUnlockedPermanently":true,"hasLocalPro":true,"hasCloudSync":false,"billingInterval":null,"cancelAtPeriodEnd":false}"#.utf8)
        let ent = try JSONDecoder().decode(EntitlementState.self, from: entJSON)
        XCTAssertEqual(ent.tier, .pro)
        XCTAssertTrue(ent.hasLocalPro)
        XCTAssertFalse(ent.hasCloudSync)
        XCTAssertTrue(ent.proUnlockedPermanently)
    }

    func testClaudeCodeStreamSessionParserDeduplicatesPartialMessagesAndArrayToolResults() {
        let parser = ClaudeCodeStreamSessionParser()

        // Partial thinking + text stream_event deltas arrive first
        let e1 = parser.parse(line: #"{"type":"stream_event","event":{"type":"message_start"}}"#)
        XCTAssertTrue(e1.isEmpty)

        let e2 = parser.parse(line: #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"Checking files..."}}}"#)
        XCTAssertEqual(e2.count, 1)
        if case .thinkingDelta(let text) = e2.first {
            XCTAssertEqual(text, "Checking files...")
        } else {
            XCTFail("Expected thinkingDelta")
        }

        let e3 = parser.parse(line: #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"All done!"}}}"#)
        XCTAssertEqual(e3.count, 1)
        if case .assistantTextDelta(let text) = e3.first {
            XCTAssertEqual(text, "All done!")
        } else {
            XCTFail("Expected assistantTextDelta")
        }

        // Finalized assistant frame repeats thinking & text plus introduces tool_use:
        // already-streamed thinking/text MUST NOT duplicate, while tool_use MUST pass through once.
        let finalized = parser.parse(line: #"{"type":"assistant","message":{"content":[{"type":"thinking","thinking":"Checking files..."},{"type":"text","text":"All done!"},{"type":"tool_use","id":"toolu_abc","name":"Bash","input":{"command":"git status"}}]}}"#)
        XCTAssertEqual(finalized.count, 1)
        if case .toolCallStarted(let id, let name, let summary) = finalized.first {
            XCTAssertEqual(id, "toolu_abc")
            XCTAssertEqual(name, "Bash")
            XCTAssertEqual(summary, "git status")
        } else {
            XCTFail("Expected single toolCallStarted without duplicate text/thinking")
        }

        // Array-of-blocks tool_result content extracts text cleanly
        let toolResult = parser.parse(line: #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"toolu_abc","content":[{"type":"text","text":"On branch feat/composable-mvp"}]}]}}"#)
        XCTAssertEqual(toolResult.count, 1)
        if case .toolCallFinished(let id, let preview, let isError) = toolResult.first {
            XCTAssertEqual(id, "toolu_abc")
            XCTAssertEqual(preview, "On branch feat/composable-mvp")
            XCTAssertFalse(isError)
        } else {
            XCTFail("Expected toolCallFinished from array content")
        }
    }

    func testAIMessageContentParserExtractsMarkdownBlocksLinksFilesAndImages() {
        let md = """
        ## Summary

        > Verified fix in `Summon/Engine/AI/AgentHarnessAdapter.swift:412`.

        - Fixed pipe read hang
        - Added live streaming

        ```swift
        let count = 42
        ```

        | Check | Result |
        | --- | --- |
        | Unit Tests | Pass |

        ![Screenshot](/tmp/demo.png)

        See [Apple Docs](https://developer.apple.com/documentation) and https://example.com/guide for details.
        """
        let parsed = AIMessageContentParser.parse(markdown: md, workingDirectory: "/repo")

        XCTAssertTrue(parsed.blocks.contains { block in
            if case .heading(2, "Summary") = block { return true }
            return false
        })
        XCTAssertTrue(parsed.blocks.contains { block in
            if case .blockquote = block { return true }
            return false
        })
        XCTAssertTrue(parsed.blocks.contains { block in
            if case .bulletList(let items) = block { return items.count == 2 }
            return false
        })
        XCTAssertTrue(parsed.blocks.contains { block in
            if case .codeBlock("swift", let code) = block { return code.contains("let count = 42") }
            return false
        })
        XCTAssertTrue(parsed.blocks.contains { block in
            if case .table(let headers, let rows) = block { return headers == ["Check", "Result"] && rows.count == 1 }
            return false
        })
        XCTAssertEqual(parsed.inlineImages.first?.target, "/tmp/demo.png")
        XCTAssertTrue(parsed.links.contains { $0.urlString == "https://developer.apple.com/documentation" })
        XCTAssertTrue(parsed.links.contains { $0.urlString == "https://example.com/guide" })
        XCTAssertTrue(parsed.files.contains { $0.resolvedPath == "/repo/Summon/Engine/AI/AgentHarnessAdapter.swift" && $0.lineNumber == 412 })
    }

    @MainActor
    func testParallelPendingApprovalFIFOQueueApproveAllAndSpinnerReconciliation() {
        let mgr = AITaskSessionManager(registry: AIAgentRegistry())
        let payload = AITaskPayload(providerId: "agent:claude-code", modelId: "sonnet")
        let card = Card(
            id: UUID(),
            profileId: UUID(),
            cardType: .aiTask,
            title: "Stock Research",
            typePayload: .aiTask(payload)
        )

        // Seed an active run via openChatSession + stream events (no real subprocess spawned)
        mgr.openChatSession(for: card)
        mgr.applyStreamEvent(.toolCallStarted(id: "t1", name: "WebSearch", summary: "PLTR price"), for: card.id, cardTitle: card.title, payload: payload)
        mgr.applyStreamEvent(.toolCallStarted(id: "t2", name: "WebSearch", summary: "PLTR earnings"), for: card.id, cardTitle: card.title, payload: payload)
        mgr.applyStreamEvent(.toolCallStarted(id: "t3", name: "WebSearch", summary: "PLTR news"), for: card.id, cardTitle: card.title, payload: payload)

        // Three parallel control_request frames arrive before the user approves the first one!
        let r1 = PendingApprovalRequest(id: "req_1", toolName: "WebSearch", details: #"{"query":"PLTR price"}"#, rawInputJSON: #"{"query":"PLTR price"}"#)
        let r2 = PendingApprovalRequest(id: "req_2", toolName: "WebSearch", details: #"{"query":"PLTR earnings"}"#, rawInputJSON: #"{"query":"PLTR earnings"}"#)
        let r3 = PendingApprovalRequest(id: "req_3", toolName: "WebSearch", details: #"{"query":"PLTR news"}"#, rawInputJSON: #"{"query":"PLTR news"}"#)
        mgr.applyStreamEvent(.permissionRequested(r1), for: card.id, cardTitle: card.title, payload: payload)
        mgr.applyStreamEvent(.permissionRequested(r2), for: card.id, cardTitle: card.title, payload: payload)
        mgr.applyStreamEvent(.permissionRequested(r3), for: card.id, cardTitle: card.title, payload: payload)

        let stAll = mgr.state(for: card.id)
        XCTAssertEqual(stAll.status, .needsInput)
        XCTAssertEqual(stAll.pendingApprovals.map(\.id), ["req_1", "req_2", "req_3"], "All parallel requests must queue in FIFO order without overwriting")
        XCTAssertEqual(stAll.pendingApproval?.id, "req_1")
        XCTAssertTrue(r1.formattedSummary.contains("PLTR price"))

        // Approving req_1 leaves req_2 and req_3 queued and stays .needsInput
        mgr.respondToApproval(cardId: card.id, requestId: "req_1", allow: true)
        let stAfterOne = mgr.state(for: card.id)
        XCTAssertEqual(stAfterOne.status, .needsInput)
        XCTAssertEqual(stAfterOne.pendingApprovals.map(\.id), ["req_2", "req_3"])

        // Approve All drains remaining requests and returns to .running
        mgr.respondToAllApprovals(cardId: card.id, allow: true)
        let stAfterAll = mgr.state(for: card.id)
        XCTAssertEqual(stAfterAll.status, .running)
        XCTAssertTrue(stAfterAll.pendingApprovals.isEmpty)

        // Completing the turn reconciles any unfinished tool spinners cleanly
        mgr.applyStreamEvent(.turnCompleted(finalMarkdown: "PLTR summary ready."), for: card.id, cardTitle: card.title, payload: payload)
        let stDone = mgr.state(for: card.id)
        XCTAssertEqual(stDone.status, .completed)
        let allToolsFinished = stDone.messages.last?.toolCalls.allSatisfy(\.isFinished) ?? false
        XCTAssertTrue(allToolsFinished, "No tool spinner may remain unfinished after turnCompleted")
    }

    func testCLIAgentCommandBuilderCoversClaudeCodexGeminiAndGrok() {
        let claude = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:claude-code",
            modelId: "opus",
            workingDirectory: "/tmp/repo",
            prompt: "Audit auth",
            systemInstructions: "",
            permissionMode: .plan,
            reasoningEffort: .high,
            resumeSessionId: "sess_1"
        )
        XCTAssertTrue(claude.arguments.contains("--model"))
        XCTAssertTrue(claude.arguments.contains("opus"))
        XCTAssertTrue(claude.arguments.contains("--effort"))
        XCTAssertTrue(claude.arguments.contains("high"))
        XCTAssertTrue(claude.arguments.contains("plan"))
        XCTAssertTrue(claude.arguments.contains("--resume"))
        XCTAssertTrue(claude.keepStdinOpen)

        let codex = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:codex",
            modelId: "gpt-5-codex",
            workingDirectory: "/tmp/repo",
            prompt: "Fix bug",
            systemInstructions: "",
            permissionMode: .autoEdit,
            reasoningEffort: .medium
        )
        XCTAssertTrue(codex.arguments.contains("workspace-write"))
        XCTAssertTrue(codex.arguments.contains("model_reasoning_effort=medium"))
        XCTAssertTrue(codex.usesCodexStreamProtocol)

        let grok = CLIAgentCommandBuilder.buildPlan(
            providerId: "grok",
            modelId: "grok-4",
            workingDirectory: "/tmp/repo",
            prompt: "Explain diff",
            systemInstructions: "",
            permissionMode: .autoEdit,
            reasoningEffort: .high,
            resumeSessionId: "g_sess"
        )
        XCTAssertTrue(grok.arguments.contains("--output-format"))
        XCTAssertTrue(grok.arguments.contains("stream-json"))
        XCTAssertTrue(grok.arguments.contains("--reasoning-effort"))
        XCTAssertTrue(grok.arguments.contains("high"))
        XCTAssertTrue(grok.arguments.contains("acceptEdits"))
        XCTAssertTrue(grok.arguments.contains("-r"))
        XCTAssertTrue(grok.usesClaudeStreamProtocol)

        let gemini = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:gemini",
            modelId: "gemini-2.5-pro",
            workingDirectory: "/tmp/repo",
            prompt: "Summarize",
            systemInstructions: "",
            permissionMode: .autoEdit
        )
        XCTAssertTrue(gemini.arguments.contains("--approval-mode"))
        XCTAssertTrue(gemini.arguments.contains("auto_edit"))
        XCTAssertTrue(gemini.arguments.contains("gemini-2.5-pro"))
    }

    func testAIWorkspaceCommandDiscoveryParsesProjectGlobalCommandsAndSkills() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_CmdDiscovery_\(UUID().uuidString)", isDirectory: true)
        let projectDir = root.appendingPathComponent("project", isDirectory: true)
        let homeDir = root.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir.appendingPathComponent(".claude/commands"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: projectDir.appendingPathComponent(".agents/skills/ship-it"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: homeDir.appendingPathComponent(".claude/commands"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: homeDir.appendingPathComponent(".grok/commands"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try """
        ---
        description: Deploy staging build
        ---
        Run staging deploy checks.
        """.write(to: projectDir.appendingPathComponent(".claude/commands/deploy.md"), atomically: true, encoding: .utf8)

        try """
        ---
        name: ship-it
        description: Run release checklist
        ---
        Verify tests and build.
        """.write(to: projectDir.appendingPathComponent(".agents/skills/ship-it/SKILL.md"), atomically: true, encoding: .utf8)

        try "# Global daily note\nSummarize today.".write(
            to: homeDir.appendingPathComponent(".claude/commands/daily.md"),
            atomically: true,
            encoding: .utf8
        )
        try "Check Grok status.".write(
            to: homeDir.appendingPathComponent(".grok/commands/grok-ping.md"),
            atomically: true,
            encoding: .utf8
        )

        let discovered = AIWorkspaceCommandDiscovery.discoverSlashCommandsSync(
            workingDirectory: projectDir.path,
            sessionCommands: ["custom-agent-cmd"],
            homeDirectory: homeDir.path
        )
        XCTAssertTrue(discovered.contains { $0.name == "deploy" && $0.source == .project && $0.description == "Deploy staging build" })
        XCTAssertTrue(discovered.contains { $0.name == "ship-it" && $0.source == .project && $0.description == "Run release checklist" })
        XCTAssertTrue(discovered.contains { $0.name == "daily" && $0.source == .global })
        XCTAssertTrue(discovered.contains { $0.name == "grok-ping" && $0.source == .global })
        XCTAssertTrue(discovered.contains { $0.name == "custom-agent-cmd" && $0.source == .session })
        XCTAssertTrue(discovered.contains { $0.name == "clear" && $0.source == .builtIn })

        let rankedFiles = AIWorkspaceCommandDiscovery.filterFiles(
            ["docs/README.md", "Summon/Views/CardEditorView.swift", "Summon/Models/Card.swift"],
            query: "card"
        )
        XCTAssertEqual(rankedFiles.first, "Summon/Views/CardEditorView.swift")
    }

    @MainActor
    func testDeveloperModeDefaultsOffPersistsLocallyAndScratchpadAllowsEmptyTitle() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Summon_DevModeTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = CanvasStorePersistence(baseDirectory: tempDir)
        let store = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        store.autosaveDebounceNanoseconds = 0

        XCTAssertFalse(store.settings.developerMode, "Developer Mode must default OFF for clean everyday UX")
        store.updateDeveloperMode(true)
        store.flushPendingSave()

        let relaunched = CanvasStore(persistence: persistence, clipboard: MockClipboard())
        XCTAssertTrue(relaunched.settings.developerMode, "Developer Mode toggle must persist across relaunch")

        // 1-click untitled Scratchpad preserves empty title cleanly
        let draft = CanvasStore.NewCardCreationDraft(
            cardType: .scratchpad,
            title: "",
            cardDescription: "",
            backgroundColorHex: ColorPalette.themeDefault.backgroundHex,
            foregroundColorHex: ColorPalette.themeDefault.foregroundHex,
            colorPresetId: ColorPalette.themeDefault.id,
            segments: [],
            terminalDirectory: "",
            terminalCommand: "",
            showMiniTerminalOnCard: false,
            browserURL: "https://google.com",
            typePayload: .scratchpad(ScratchpadPayload())
        )
        let scratch = relaunched.createConfiguredCard(draft: draft, openInEditor: false)
        XCTAssertEqual(scratch.title, "")
        XCTAssertEqual(scratch.colorPresetId, ColorPalette.themeDefault.id)
    }

    func testAIGitDiffParserAndCanvasOutputHelpers() {
        let porcelain = """
         M Summon/Views/AI/AITaskResultWindowView.swift
        A  Summon/Engine/AI/AIGitDiffReviewService.swift
        R  old/File.swift -> new/File.swift
        ?? scratch/untracked.md
        """
        let statusEntries = AIGitDiffParser.parsePorcelainStatus(porcelain)
        XCTAssertEqual(statusEntries.count, 4)
        XCTAssertEqual(statusEntries[0].path, "Summon/Views/AI/AITaskResultWindowView.swift")
        XCTAssertEqual(statusEntries[0].statusCode, "M")
        XCTAssertFalse(statusEntries[0].isUntracked)
        XCTAssertEqual(statusEntries[2].path, "new/File.swift")
        XCTAssertEqual(statusEntries[2].statusCode, "R")
        XCTAssertEqual(statusEntries[3].path, "scratch/untracked.md")
        XCTAssertEqual(statusEntries[3].statusCode, "?")
        XCTAssertTrue(statusEntries[3].isUntracked)

        let numstat = "42\t7\tSummon/Views/AI/AITaskResultWindowView.swift\n120\t0\tSummon/Engine/AI/AIGitDiffReviewService.swift\n"
        let stats = AIGitDiffParser.parseNumstat(numstat)
        XCTAssertEqual(stats["Summon/Views/AI/AITaskResultWindowView.swift"]?.additions, 42)
        XCTAssertEqual(stats["Summon/Views/AI/AITaskResultWindowView.swift"]?.deletions, 7)
        XCTAssertEqual(stats["Summon/Engine/AI/AIGitDiffReviewService.swift"]?.additions, 120)

        let diff = """
        diff --git a/a.swift b/a.swift
        --- a/a.swift
        +++ b/a.swift
        @@ -1 +1 @@
        -old
        +new
        diff --git a/b.swift b/b.swift
        --- a/b.swift
        +++ b/b.swift
        @@ -1 +1 @@
        +hello
        """
        let split = AIGitDiffParser.splitUnifiedDiffByFile(diff)
        XCTAssertEqual(split.count, 2)
        XCTAssertTrue(split["a.swift"]?.contains("+new") == true)
        XCTAssertTrue(split["b.swift"]?.contains("+hello") == true)

        let md = """
        ## Launch Plan

        - [ ] **Deploy** marketing site to `getsummon.app`
        - [x] Verify DNS & TLS
        1. Ship desktop build
        2) Update changelog
        """
        let checklist = AIOutputCanvasActions.extractChecklistItems(from: md)
        XCTAssertEqual(checklist, [
            "Deploy marketing site to getsummon.app",
            "Verify DNS & TLS",
            "Ship desktop build",
            "Update changelog"
        ])
        XCTAssertEqual(AIOutputCanvasActions.suggestedCardTitle(from: md, fallback: "Note"), "Launch Plan")

        // Verify Builder vs Multi-Role starter prompts tailor cleanly
        let builderPrompts = AIOutputCanvasActions.starterPrompts(profileName: "AI Coding Cockpit", isGitRepo: true)
        XCTAssertTrue(builderPrompts.contains { $0.title.localizedCaseInsensitiveContains("diff") })
        let gamerPrompts = AIOutputCanvasActions.starterPrompts(profileName: "Tabletop GM Screen", isGitRepo: false)
        XCTAssertTrue(gamerPrompts.contains { $0.title.localizedCaseInsensitiveContains("NPC") })
        let writerPrompts = AIOutputCanvasActions.starterPrompts(profileName: "Writer Studio", isGitRepo: false)
        XCTAssertTrue(writerPrompts.contains { $0.title.localizedCaseInsensitiveContains("draft") })
    }

    func testAIGitDiffLineAnnotatorAndBuiltInSlashCommandsAndURLValidation() {
        let unified = """
        diff --git a/App.swift b/App.swift
        --- a/App.swift
        +++ b/App.swift
        @@ -10,3 +10,4 @@ func run() {
         let keep = 1
        -let oldVal = 2
        +let newVal = 2
        +let extra = 3
        """
        let lines = AIGitDiffParser.annotateDiffLines(unified, maxLines: 50)
        let added = lines.filter(\.isAddition)
        XCTAssertEqual(added.count, 2)
        XCTAssertEqual(added[0].newLineNumber, 11)
        XCTAssertNil(added[0].oldLineNumber)
        XCTAssertEqual(added[1].newLineNumber, 12)
        let removed = lines.first(where: \.isDeletion)
        XCTAssertEqual(removed?.oldLineNumber, 11)
        XCTAssertNil(removed?.newLineNumber)

        let builtIns = AIWorkspaceCommandDiscovery.builtInCommands
        for expected in ["diff", "clipboard", "checklist", "summarize", "snippet", "clear"] {
            XCTAssertTrue(builtIns.contains { $0.name == expected }, "Missing built-in command /\(expected)")
        }

        // URL validation rejects empty, non-HTTP schemes, and remote http://; allows localhost http:// and remote https://
        XCTAssertThrowsError(try AIAgentRegistry.validatedBaseURL("").get())
        XCTAssertThrowsError(try AIAgentRegistry.validatedBaseURL("ftp://example.com").get())
        XCTAssertThrowsError(try AIAgentRegistry.validatedBaseURL("http://api.example.com/v1", allowInsecureRemote: false).get())
        XCTAssertEqual(try? AIAgentRegistry.validatedBaseURL("https://openrouter.ai/api/v1/", allowInsecureRemote: false).get(), "https://openrouter.ai/api/v1")
        XCTAssertEqual(try? AIAgentRegistry.validatedBaseURL("http://127.0.0.1:11434/", allowInsecureRemote: false).get(), "http://127.0.0.1:11434")
    }

    @MainActor
    func testAITaskCLIPlansGeminiStreamDirectLLMPayloadsAndCapabilities() throws {
        // 1. Claude Code CLI plan: --append-system-prompt gated to turn 1, --permission-prompt-tool stdio on all non-bypass modes, no --permission-mode default
        let claudeTurn1 = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:claude-code",
            modelId: "sonnet",
            workingDirectory: "/tmp",
            prompt: "Audit routes",
            systemInstructions: "Be concise.",
            permissionMode: .interactive,
            reasoningEffort: .max
        )
        XCTAssertTrue(claudeTurn1.arguments.contains("--append-system-prompt"))
        XCTAssertTrue(claudeTurn1.arguments.contains("--permission-prompt-tool"))
        XCTAssertFalse(claudeTurn1.arguments.contains("--permission-mode"))
        XCTAssertTrue(claudeTurn1.arguments.contains("max"))

        let claudeAuto = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:claude-code",
            modelId: "default",
            workingDirectory: "/tmp",
            prompt: "Follow up",
            systemInstructions: "Be concise.",
            permissionMode: .auto,
            resumeSessionId: "sess_1"
        )
        XCTAssertFalse(claudeAuto.arguments.contains("--append-system-prompt"), "Resume turns must not re-inject system prompt")
        XCTAssertTrue(claudeAuto.arguments.contains("--permission-prompt-tool"))
        XCTAssertTrue(claudeAuto.arguments.contains("--resume"))

        // 2. Codex CLI plan: exec vs resume never passes --full-auto, resume uses -c sandbox_mode=..., images use -i
        let codexInit = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:codex",
            modelId: "gpt-5-codex",
            workingDirectory: "/tmp/repo",
            prompt: "Fix bug",
            systemInstructions: "System rule",
            permissionMode: .auto,
            reasoningEffort: .high,
            imagePaths: ["/tmp/screen.png"]
        )
        XCTAssertFalse(codexInit.arguments.contains("--full-auto"))
        XCTAssertTrue(codexInit.arguments.contains("--approve-for-me"))
        XCTAssertTrue(codexInit.arguments.contains("-i"))
        XCTAssertTrue(codexInit.arguments.contains("/tmp/screen.png"))

        let codexResume = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:codex",
            modelId: "default",
            workingDirectory: "/tmp/repo",
            prompt: "Continue",
            systemInstructions: "System rule",
            permissionMode: .autoEdit,
            resumeSessionId: "thr_99"
        )
        XCTAssertEqual(Array(codexResume.arguments.prefix(4)), ["exec", "resume", "thr_99", "--json"])
        XCTAssertFalse(codexResume.arguments.contains("--sandbox"))
        XCTAssertFalse(codexResume.arguments.contains("--full-auto"))
        XCTAssertTrue(codexResume.arguments.contains("sandbox_mode=\"workspace-write\""))

        // 3. Gemini CLI plan & stream-json parser
        let geminiPlan = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:gemini",
            modelId: "gemini-2.5-pro",
            workingDirectory: "/tmp/repo",
            prompt: "Explain",
            systemInstructions: "",
            permissionMode: .plan,
            resumeSessionId: "gem_1"
        )
        XCTAssertTrue(geminiPlan.usesGeminiStreamProtocol)
        XCTAssertTrue(geminiPlan.arguments.contains("stream-json"))
        XCTAssertTrue(geminiPlan.arguments.contains("--approval-mode"))
        XCTAssertTrue(geminiPlan.arguments.contains("plan"))
        XCTAssertTrue(geminiPlan.arguments.contains("-r"))

        XCTAssertEqual(
            GeminiStreamParser.parse(line: #"{"type":"init","session_id":"gem_42"}"#),
            [.sessionStarted(sessionId: "gem_42")]
        )
        XCTAssertEqual(
            GeminiStreamParser.parse(line: #"{"type":"message","role":"assistant","content":"Hi from Gemini"}"#),
            [.assistantTextDelta("Hi from Gemini")]
        )
        XCTAssertEqual(
            GeminiStreamParser.parse(line: #"{"type":"result","status":"success","response":"Done"}"#),
            [.turnCompleted(finalMarkdown: "Done")]
        )
        XCTAssertEqual(
            GeminiStreamParser.parse(line: "Plain fallback line"),
            [.assistantTextDelta("Plain fallback line\n")]
        )

        // 4. Grok CLI plan: --rules gated to turn 1
        let grokTurn1 = CLIAgentCommandBuilder.buildPlan(
            providerId: "grok",
            modelId: "grok-4",
            workingDirectory: "/tmp",
            prompt: "Summarize",
            systemInstructions: "Use bullets.",
            permissionMode: .interactive
        )
        XCTAssertTrue(grokTurn1.arguments.contains("--rules"))
        XCTAssertTrue(grokTurn1.arguments.contains("Use bullets."))

        // 5. Direct LLM attachments (image + text file) & thinking/reasoning guards
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("summon-direct-att-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let txtFile = tmpDir.appendingPathComponent("notes.md")
        let imgFile = tmpDir.appendingPathComponent("pixel.png")
        try "Hello from notes".write(to: txtFile, atomically: true, encoding: .utf8)
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]).write(to: imgFile)

        let prepared = DirectLLMStreamClient.prepareTurnPayloads(
            for: DirectChatTurn(role: "user", content: "Inspect these", attachedFilePaths: [txtFile.path, imgFile.path])
        )
        XCTAssertEqual(prepared.images.count, 1)
        XCTAssertEqual(prepared.images.first?.mimeType, "image/png")
        XCTAssertTrue(prepared.text.contains("Hello from notes"))

        XCTAssertNil(DirectLLMStreamClient.anthropicThinkingBudget(for: .high, modelId: "claude-3-5-haiku-latest"))
        XCTAssertNotNil(DirectLLMStreamClient.anthropicThinkingBudget(for: .high, modelId: "claude-sonnet-4-5"))
        XCTAssertNotNil(DirectLLMStreamClient.geminiThinkingBudget(for: .medium, modelId: "gemini-2.5-pro"))
        XCTAssertNil(DirectLLMStreamClient.geminiThinkingBudget(for: .medium, modelId: "gemini-1.5-pro"))
        XCTAssertTrue(DirectLLMStreamClient.supportsOpenAIReasoningEffort(modelId: "o3"))
        XCTAssertTrue(DirectLLMStreamClient.supportsOpenAIReasoningEffort(modelId: "grok-3-mini"))
        XCTAssertFalse(DirectLLMStreamClient.supportsOpenAIReasoningEffort(modelId: "gpt-4o"))

        // Anthropic cache_creation_input_tokens counted in usage
        let cacheEvents = DirectLLMStreamClient.parseAnthropicSSEData(
            #"{"type":"message_start","message":{"usage":{"input_tokens":100,"cache_creation_input_tokens":250,"cache_read_input_tokens":50,"output_tokens":0}}}"#
        )
        XCTAssertEqual(cacheEvents, [.usageUpdated(AIContextUsage(inputTokens: 350, cachedInputTokens: 50, outputTokens: 0))])

        // 6. Capabilities: Custom CLI hides permission picker; Macro placeholder scan tolerates un-run @AITask
        XCTAssertTrue(AIProviderCapability.forProvider("agent:custom:my-cli").supportedPermissionModes.isEmpty)

        let pid = UUID()
        let aiStepCard = Card(
            profileId: pid,
            cardType: .aiTask,
            title: "Draft Summary",
            typePayload: .aiTask(AITaskPayload(promptSegments: [.text("Summarize {{topic}}")]))
        )
        let followUpSnippet = Card(
            profileId: pid,
            cardType: .snippet,
            title: "Send Email",
            segments: [
                .text("Recipient: {{email}}\n"),
                .reference(CardReference(targetCardId: aiStepCard.id))
            ]
        )
        let combined = MacroExecutionEngine.combinedPlaceholderTemplate(
            steps: [
                MacroStep(kind: .card, targetCardId: aiStepCard.id),
                MacroStep(kind: .card, targetCardId: followUpSnippet.id)
            ],
            snapshot: [aiStepCard.id: aiStepCard, followUpSnippet.id: followUpSnippet],
            ownerProfileId: pid,
            runtimeOutputs: RuntimeOutputSnapshot()
        )
        XCTAssertTrue(combined.contains("{{topic}}"))
        XCTAssertTrue(combined.contains("{{email}}"))
    }

    @MainActor
    func testReviewHardeningClampingDisplayTitleAndAutoSendGuard() {
        // 1. Gemini CLI never escalates .auto to yolo; clamping maps .auto -> .autoEdit
        let geminiCap = AIProviderCapability.forProvider("agent:gemini")
        XCTAssertEqual(geminiCap.clampPermissionMode(.auto), .autoEdit)
        let geminiAutoPlan = CLIAgentCommandBuilder.buildPlan(
            providerId: "agent:gemini",
            modelId: "gemini-2.5-pro",
            workingDirectory: "/tmp/repo",
            prompt: "Refactor",
            systemInstructions: "",
            permissionMode: .auto
        )
        XCTAssertTrue(geminiAutoPlan.arguments.contains("auto_edit"))
        XCTAssertFalse(geminiAutoPlan.arguments.contains("yolo"))

        // 2. Grok grok-3-mini only accepts low/high reasoning effort (medium clamps to high)
        let grokMiniCap = AIProviderCapability.forProvider("byok:grok", modelId: "grok-3-mini")
        XCTAssertEqual(grokMiniCap.clampReasoningEffort(.medium), .high)
        XCTAssertEqual(DirectLLMStreamClient.resolvedOpenAIReasoningEffort(for: .medium, modelId: "grok-3-mini"), "high")
        XCTAssertEqual(DirectLLMStreamClient.resolvedOpenAIReasoningEffort(for: .low, modelId: "grok-3-mini"), "low")

        // 3. Optional blank title falls back to cardType.displayName and remains searchable
        let pid = UUID()
        let untitledSnippet = Card(profileId: pid, cardType: .snippet, title: "   ", segments: [.text("Body")])
        XCTAssertEqual(untitledSnippet.displayTitle, CardType.snippet.displayName)
        let matches = SearchEngine.search(query: "Snippet", in: pid, cards: [untitledSnippet])
        XCTAssertEqual(matches.first?.card.id, untitledSnippet.id)
        XCTAssertEqual(matches.first?.tier, .title)

        // 4. Resetting an AI Chat suppresses initialPrompt auto-send on reopen in the same session
        let mgr = AITaskSessionManager(registry: AIAgentRegistry())
        let chatId = UUID()
        XCTAssertTrue(mgr.shouldAutoSendInitialPrompt(for: chatId))
        mgr.resetSession(for: chatId)
        XCTAssertFalse(mgr.shouldAutoSendInitialPrompt(for: chatId))
    }
}
