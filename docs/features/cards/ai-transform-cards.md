# Feature Spec: On-Device & BYOK AI Transform Cards ("Zero-Tab-Switch AI")

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Target Specification *(Proposed — not yet implemented; see [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **Pro** *(with non-destructive downgrade guarantees; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [Card Creation & Type System](../workspace/card-creation-and-type-system.md), [Dynamic Variables & Live System Tokens](../composition/dynamic-variables-and-tokens.md), [Composable Card Outputs & Token Metrics](../composition/composable-outputs-and-token-metrics.md), [File Drop Shelf Cards](./file-drop-shelf-cards.md), [Overlay Lifecycle & Focus](../platform/overlay-lifecycle-and-focus.md), [Local Storage & Unification](../storage/local-storage-and-unification.md)

## Maintained records

- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP07`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) (`OQ-CARD-*`)

---

## 1. Purpose & Motivation

Today, running a routine AI transform (tightening an email, fixing grammar, explaining a stack trace, converting JSON into Swift/TypeScript structs, translating a message, or summarizing meeting notes) forces a tedious 8-step dance: copy text → switch to browser/chat app → open new chat → paste prompt → paste source text → wait → copy result → switch back → paste.

**AI Transform Cards** (`cardType = ai_transform`) collapse that entire loop into **2 seconds without leaving your app**—while strictly respecting Summon's **local-first, zero-creep privacy** rules:
- **Zero Summon AI Proxy or Mandatory Cloud AI Fees:** Requests run either **100% on-device** (Apple Foundation Models on macOS 26+ or local Ollama / LM Studio) or directly from the user's computer to the user's own **Bring-Your-Own-Key (BYOK)** provider (Gemini, Claude, OpenAI, or any OpenAI-compatible endpoint).
- **Strictly User-Initiated:** Summon NEVER scans the clipboard or sends data to an AI model in the background—execution happens *only* when the user explicitly clicks or triggers an AI Transform card.
- **First-Class Composable Graph Citizen:** An AI Transform card's prompt can embed `@` Snippets, Checklists, Scratchpads, Terminal outputs, File Drop Shelves, and `{{variables}}`, AND its latest output can itself be referenced (`@SummaryAI`) by downstream cards!

---

## 2. Supported Execution Providers (Configured in Settings → AI Providers)

Users configure zero, one, or multiple providers in **Settings → AI Providers** and pick a **Default Provider** (overrideable per AI Transform card):

| Provider Tier | Providers | Network Usage | Platform Support | Credential & Privacy Rule |
| --- | --- | --- | --- | --- |
| **1. On-Device Apple Intelligence (`apple_on_device`)** | Apple Foundation Models (system on-device LLM) | **Zero network calls** (100% offline on-device) | macOS 26+ on Apple Silicon with Apple Intelligence enabled; cleanly marked `"Requires macOS 26+ Apple Silicon"` on older macOS and Windows. | Zero API keys; zero data leaves the Mac; 100% Mac App Store compliant. |
| **2. Local Model Server (`local_openai_compat`)** | **Ollama**, **LM Studio**, or any localhost OpenAI-compatible endpoint (`http://localhost:11434/v1`, `http://localhost:1234/v1`) | **Localhost loopback only** (zero internet egress) | macOS (App Store & Direct) + Windows Direct | Endpoint URL & optional local token stored strictly **machine-local**; includes 1-click **"Test & Fetch Local Models"** button. |
| **3. BYOK Cloud Providers (`byok_gemini`, `byok_anthropic`, `byok_openai`, `byok_custom_compat`)** | User's own API key for Google Gemini, Anthropic Claude, OpenAI, or custom HTTPS OpenAI-compatible endpoint | **Direct device → provider HTTPS only** (never routed through Summon servers!) | macOS (App Store & Direct — strictly user-initiated network access) + Windows Direct | **API keys are stored STRICTLY in OS encrypted credential storage** (macOS Keychain / Windows Credential Manager)—**NEVER** written to local workspace storage files, **NEVER** exported in `.summon.json`, and **NEVER** synced to Summon Cloud! |

### Missing Provider Graceful Onboarding
- If a user creates or clicks an AI Transform card before configuring any provider (or on a machine where their BYOK API key has not been entered yet):
  - On macOS 26+ Apple Silicon with on-device models available, defaults seamlessly to **On-Device (Apple Foundation Models)** so it works immediately with zero setup!
  - Otherwise, displays a calm inline setup card inside the Result Popover / Editor: *"Choose an AI provider (On-Device, Local Ollama, or your own API key) in Settings → AI Providers"* with a 1-click **Open AI Settings…** button.

---

## 3. Card Configuration Properties

Inside the Shared Card Editor for an AI Transform card:
1. **Prompt / Instruction Template (`aiPromptSegments`):**
   - Uses the exact same rich composable editor as Snippet cards—supporting live `@` references (Snippets, Checklists, Scratchpads, Terminal output, File Drop Shelves, upstream AI Transform outputs!) AND dynamic `{{variables}}` / `{{clipboard}}`.
   - **Smart Default Template (on New Card Creation):** Pre-populated cleanly with a helpful structure (e.g., `"Rewrite the following text to be clearer and more concise. Return only the improved text:\n\n{{clipboard}}"`) so new users understand the pattern instantly.
2. **Optional System Instructions (`aiSystemPrompt`):** Collapsible field for persistent system role instructions (e.g., `"Return valid Swift 6 code only. No markdown commentary."`).
3. **Provider & Model Override:** `Default (Use Settings)` or an explicit provider + model ID for this card (e.g., fast local model for grammar fixes vs. frontier BYOK model for architecture reviews).
4. **Output Delivery Mode (`aiOutputMode`):**
   - **`Preview & Confirm` *(Default — safest)*:** Streams the response live inside a crisp floating **Result Popover** right beside the card; user reviews and clicks **`Copy`** / **`Paste`** (`Enter`!) or **`Regenerate`**.
   - **`Direct Copy / Auto-Paste`:** Streams with a compact live progress pill on the card and automatically copies (or auto-pastes if enabled) and dismisses the instant completion finishes—ideal for trusted 1-click transforms like `"Fix Typos"` or `"Format JSON"`! (Includes a 1-click **Cancel / `Esc`** escape hatch while streaming.)
5. **Creativity / Temperature Preset:** Simple 3-step selector (`Precise` / `Balanced` [default] / `Creative`)—no clutter of esoteric sampling sliders.

---

## 4. Activation, Streaming Result Popover & Chaining UX

### 4.1 Activation Flow
1. User triggers the AI Transform card (click canvas card, Master List row, Quick-Jump, or Macro Stack step).
2. Summon resolves `@` references, live system tokens (`{{clipboard}}`, etc.), and prompts the standard **Fill-In Popover** if any interactive `{{variables}}` exist.
3. **Pre-Flight Input Guard:**
   - If the prompt relies on `{{clipboard}}` and the clipboard is empty/non-text, aborts cleanly BEFORE making any model request and shows: `"Copy text to your clipboard first to run ‘<Title>’."`
   - Displays a clear token-size warning confirmation if the assembled prompt exceeds the configured safety warning threshold (default `50,000` estimated tokens, configurable in Settings) so a user never accidentally sends a massive file shelf to a metered BYOK API!
4. **Live Streaming State:**
   - The card's top-left AI Transform badge (`sparkles` / `wand-sparkles`) pulses with the user's configured **Running Glow Color** while generating.
   - Clicking the card again while already running focuses the active Result Popover instead of spawning duplicate paid API calls!
   - **Stop Generating (`■` or `Esc`):** Cancels the in-flight request cleanly right away; partial output already streamed stays readable in the popover so nothing useful is lost.

### 4.2 Streaming Result Popover Controls
When in `Preview & Confirm` mode (or when inspecting the last result):
- **Header:** Card title, provider/model pill (`On-Device` / `Ollama · qwen2.5-coder` / `Claude`), elapsed latency & approximate output tokens (`1.4 s · ~180 tokens`), and **`Stop`** (while streaming) or **`×` Close**.
- **Scrollable Formatted Body:** Smooth streaming Markdown rendering (with 1-click Copy on any fenced code block, plus a `Raw Text` toggle).
- **Footer Actions (Keyboard-First):**
  - **`Paste` / `Copy` (`Enter`):** Copies the final response (and Auto-Pastes if enabled; `⌥+Enter` / `Alt+Enter` copies without Auto-Paste!) and dismisses Summon cleanly.
  - **`Regenerate` (`⌘R` / `Ctrl+R`):** Re-runs the transform with the same resolved inputs.
  - **`Save as Snippet…`:** Creates a brand-new `Snippet` card in the active profile containing the generated output.
  - **`Pin Result` (`📌`):** Tears off and pins the output cleanly on screen (or opens as a temporary pinned note) while Summon hides.

### 4.3 Chainable `@AITransform` Output
- Summon caches the card's **most recent completed output** locally (strictly machine-local—cleared on request or card edit reset).
- Referencing `@SummarizeCall` inside a downstream `@DraftSlackUpdate` Snippet or another AI Transform card pulls `@SummarizeCall`'s latest output directly into the graph!
- In a **Macro Stack**, chaining Step 1 (`@SummarizeCall`) → Step 2 (`@DraftSlackUpdate` referencing `@SummarizeCall`) executes sequentially and feeds Step 1's fresh output straight into Step 2 automatically!

---

## 5. Error Handling & Edge Cases

| Failure Case | Required User-Facing Behavior |
| --- | --- |
| **Offline / Network Unreachable (BYOK Cloud Provider)** | Displays clear error inside popover: `"Offline — cannot reach <Provider>. Switch this card to On-Device / Local Ollama or reconnect."` with **Retry** button. |
| **Invalid or Expired API Key (`401` / `403`)** | Displays `"<Provider> rejected your API key"` with 1-click **Update Key in AI Settings…** button. Never logs or displays the raw API key string. |
| **Rate Limit / Quota Exceeded (`429`)** | Displays `"<Provider> rate limit reached — try again in a moment"` with **Retry** button (never auto-retries aggressively in a hidden loop that burns user quota!). |
| **Local Ollama Server Not Running** | Displays `"Could not connect to Ollama at localhost:11434 — make sure Ollama is running"` with **Retry** button. |
| **Context Window Exceeded by Provider** | Displays honest provider context error plus the card's estimated prompt token count (`~142,000 tokens`) and suggests unchecking files or shortening `@` references. |
| **User Switches Profile or Closes Overlay While Streaming** | Streaming completes cleanly in the background (or cancels immediately if user clicked Stop); completed output is retained as the card's last output and never unexpectedly steals focus or auto-pastes into a different app the user switched to! |

---

## 6. Data Classification, Sync & Export

- **Portable Workspace Data (Synced & Exported):** Card title, description, prompt segments (`@` refs + `{{vars}}`), optional system instructions, output mode (`Preview` vs `Direct`), temperature preset, and non-secret **provider/model name hint** (e.g., `providerKind = byok_anthropic`, `modelId = claude-sonnet-...`).
- **Strictly Local (NEVER Synced, NEVER Exported, NEVER Logged):**
  - All BYOK API keys (OS Keychain / Windows Credential Manager only),
  - Local Ollama / custom endpoint base URLs and local auth tokens,
  - Cached last-generated output text (prevents leaking sensitive transformed clipboard data into cloud sync or shared `.summon.json` files!).

---

## 7. Concrete Worked Examples & Edge Cases

- **Example 1 (Zero-Tab-Switch "Tighten Prose" on Mac App Store With Zero API Keys):** User highlights a rambling paragraph in Slack, presses `⌘C`, presses `⌃Space`, clicks `"Tighten Prose"` (configured to On-Device Apple Foundation Models). Result streams in 1.1 seconds in the Result Popover; user hits `Enter` → clean tightened paragraph copies cleanly (or auto-pastes in Direct/Windows) and returns straight to Slack.
- **Example 2 (Developer "Explain Stack Trace + Local Context"):** Developer builds `"@DiagnoseError"` combining `"Explain the root cause and propose a minimal patch:\n\n### Error\n"` + `[Ref: @TestRunnerTerminal (last 60 lines)]` + `"\n\n### Source\n"` + `[Ref: @AuthDropShelf]` via local Ollama (`qwen2.5-coder`) or BYOK Claude. One click streams a targeted diagnosis right over their IDE without copying files into a browser tab!
- **Example 3 (Sharing an AI Prompt Board Safely via `.summon.json`):** User exports their `"AI Coding Cockpit"` profile (which includes 3 AI Transform cards) and posts it on GitHub. Zero API keys, zero local Ollama URLs, and zero previous clipboard outputs are included in the `.summon.json` file; anyone importing it gets all 3 ready-to-run cards using their own chosen provider!

---

## 8. Open Questions & Needs-Design Items

| ID | Topic | Status | Recommended Default / Notes |
| --- | --- | --- | --- |
| `OQ-CARD-10` | Exact macOS 26 Foundation Models availability & fallback UX across Intel Macs and macOS 14–15 | Needs technical design | Gate On-Device Apple Foundation Models cleanly via runtime OS + Apple Silicon availability check so macOS 14–15, Intel Macs, and Windows seamlessly offer Local Ollama and BYOK without errors or dead UI controls. |
| `OQ-CARD-11` | Whether `Direct Copy / Auto-Paste` mode should abort Auto-Paste if the user switched applications while waiting for a slow model response | Open | **Yes — strictly abort Auto-Paste** if the frontmost external app changed while streaming; still copy the completed result to the clipboard and show a calm `"Result ready — copied to clipboard"` pill so output NEVER pastes into the wrong app! |
