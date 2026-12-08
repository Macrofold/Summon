# Feature Spec: Unified AI Models & Agent Subscriptions (`Settings → AI & Agents`)

- **Applies To:** macOS (App Store & Direct), Windows (Direct)
- **Status:** Canonical Specification *(Implemented & automated-verified across macOS and Windows; live multi-CLI & interactive desktop sign-off tracked in [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md))*
- **Tier:** **All Tiers (Included in Summon Free)** *(all local AI & Agent workflows work in Summon Free within `1` workspace / `15` active cards; see [Open-Core Tiers & Entitlements](../distribution/open-core-tiers-and-entitlements.md))*
- **Related Specs:** [AI Task Cards](./ai-task-cards.md), [AI Quick Chat Cards](./ai-quick-chat-cards.md), [Terminal Cards](../cards/terminal-cards.md), [Local Storage & Unification](../storage/local-storage-and-unification.md), [Personal Cloud Sync](../sync/personal-cloud-sync.md)
- **Related Research:** [Community Workflow Research §2](../../research/desktop-agent-and-hud-workflows.md#2-cli-coding-agents--subscription-harnesses-hn-rclaudeai-x)

## Maintained records

- Technical Design: [Wave 2: Unified AI & Subscription Agents Design](../../projects/ai-agents-and-wave2-design.md)
- Implementation & TODOs: [Open-Source & Expansion Tracker](../../maintainers/open-source-and-v2-expansion.md) (`EXP07`)
- Open Questions: [Needs Design & Open Decisions](../../maintainers/needs-design.md) *(all `OQ-AI-*` resolved)*

---

## 1. Purpose & Motivation

Developers and power users already pay for AI subscriptions (such as **Claude Code** via Claude Pro/Max or **Codex** via ChatGPT Plus/Pro), run local models (Ollama, LM Studio, Apple Intelligence), or hold direct API keys (Anthropic, OpenAI, Gemini). Rather than scattering separate model settings onto individual cards or forcing users to pay twice through a middleman API, Summon provides **one central `Settings → AI & Agents` hub**.

Once a subscription agent, API key, or local model is enabled in `Settings → AI & Agents`, **every AI picker across Summon** (`AI Task` cards, `AI Quick Chat` cards, and global defaults) presents a single unified, grouped list of all available agents and models.

---

## 2. Four Provider Categories in `Settings → AI & Agents`

| Category | Supported Providers | How Authentication & Execution Work | macOS App Store | macOS Direct | Windows Direct |
| --- | --- | --- | --- | --- | --- |
| **1. Subscription CLI Agents** *(Harness Agents)* | **Claude Code**, **Codex**, **Gemini CLI**, plus **Custom CLI Agent** | Uses the user's existing local CLI tool and subscription login in their terminal environment—zero API key required unless desired. Can read/edit files, run tools, and manage sessions. | Omitted at compile time (`#if DIRECT_DISTRIBUTION`) | **Full** | **Full** *(native Windows CLI or inside selected WSL distro!)* |
| **2. API Key Providers (BYOK)** | **Anthropic (Claude)**, **OpenAI**, **Google Gemini**, **OpenRouter / Custom HTTPS OpenAI-Compatible** | Direct HTTPS requests from the user's computer to the provider using the user's own API key (stored strictly in macOS Keychain / Windows Credential Manager). | **Full** | **Full** | **Full** |
| **3. Local Model Servers** | **Ollama**, **LM Studio**, or custom localhost OpenAI-compatible server | Use **Detect Installed Models** to inspect the chosen local server. Label a run offline only when the model executes on this device. A local server can route a request to cloud inference. [Ollama cloud models](https://docs.ollama.com/cloud) | **Full** | **Full** | **Full** |
| **4. On-Device Apple Intelligence** | **Apple Foundation Models** | System built-in on-device language model—zero setup, zero network, zero cost. | **Full** *(macOS 26+ Apple Silicon)* | **Full** *(macOS 26+ Apple Silicon)* | N/A *(macOS-only system model)* |

---

The proposed [provider catalog](../integrations/catalog/README.md#ai-models-and-agent-accounts) configures existing AI Tasks or edition-supported AI Quick Chat sessions. Display the selected route, model or deployment, destination account and supported inputs before Run. A missing or incompatible route keeps the selection and offers alternatives. Changing the destination or billing account requires the user’s choice. A local-only task requires confirmed on-device execution. AI Task retains its [completed-result output](../composition/composable-outputs-and-token-metrics.md). [AI Quick Chat platform behavior](ai-quick-chat-cards.md)

## 3. Subscription CLI Agent Setup & Sign-In UX

Because CLI coding agents (`Claude Code`, `Codex`, etc.) authenticate via their own interactive CLI login flows:

1. **Automatic Detection:** Opening `Settings → AI & Agents` automatically checks standard user shell paths (and configured WSL distros on Windows) for installed agent CLIs and displays honest live status badges for each:
   - **`Ready` (Green):** CLI detected and ready to run, listing selectable model aliases for that agent (e.g., `Claude Code · Default`, `Claude Code · Sonnet`, `Claude Code · Opus`; `Codex · Default`, `Codex · o3 / gpt-5-codex`).
   - **`Sign-In Needed` (Amber):** CLI binary is installed, but not yet signed into an active subscription/account. Shows a 1-click **`Sign In…`** button that opens a clean floating Summon terminal window running that agent's official login command so the user completes browser OAuth in seconds!
   - **`Not Installed` (Muted):** Shows concise install instructions (e.g., official install command with a 1-click **Copy** or **Run in Terminal** button) plus a **`Refresh`** button.
2. **Custom Binary Path / WSL Shell Option:** Advanced users with non-standard installations (or Windows developers keeping `claude` / `codex` inside `WSL: Ubuntu`) can pick the exact shell / path per agent in 1 click.

---

## 4. API Key, Local Server & Default Picker UX

### 4.1 Adding & Testing an API Key or Local Server
- Clicking **`+ Add API Key`** or configuring **Ollama / LM Studio**:
  - Masked key input (paste-friendly, never echoed in logs or plaintext storage) + **`Verify & Load Models`** button.
  - Displays a clean verified checkmark and enables all models available to that key/server in the unified picker.
  - Includes 1-click **`Remove Key`** (immediately purges from OS Keychain / Credential Manager).

### 4.2 Unified Model & Agent Picker Contract (Everywhere in Summon)
Whenever a user picks an AI model/agent (such as inside an **AI Task** card, **AI Quick Chat** card, or **Settings → Default AI**), Summon renders **one consistent grouped picker**:
- **`Default`** *(uses the user's chosen Global Default in `Settings → AI & Agents`: separate defaults for **Agent / Repo Tasks** vs. **Quick Text Tasks** so each card type gets the smartest out-of-the-box default!)*
- **Group 1 — Coding & Desktop Agents (Subscriptions):** e.g., `Claude Code (Default)`, `Claude Code (Opus)`, `Codex (Default)`, `Gemini CLI` *(Note: `AI Quick Chat` cards and worktree/folder `AI Task` cards filter to or highlight Agent harnesses capable of terminal/tool execution; text-only `AI Task` cards allow picking **either** a CLI Agent subscription OR a direct API/Local/On-Device model!)*
- **Group 2 — On-Device & Local Models:** e.g., `Apple Intelligence (On-Device)`, `Ollama · qwen2.5-coder`, `LM Studio · llama-3.3`
- **Group 3 — API Key Models (BYOK):** e.g., `Claude Sonnet (API Key)`, `GPT-5 (API Key)`, `Gemini Pro (API Key)`

### 4.3 Graceful Cross-Device & Cross-Edition Fallback
When a workspace is synced or imported onto another computer (e.g., macOS Direct → Windows Direct, or Direct → Mac App Store):
- Cards store a **non-secret provider & model identifier** (e.g., `agent:claude-code / opus` or `byok:anthropic / claude-sonnet`).
- If that provider/key is not yet configured on the current computer—or if a synced CLI Agent card is opened inside a sandboxed build—the card preserves its stored selection untouched (never corrupting the synced card!) and shows a calm inline prompt (`"Set up Claude API key in AI Settings…"` or `"Switch to an API Key or Apple Intelligence model to run on this device"`).

---

## 5. Data Classification, Privacy & Sync Boundaries

- **Portable / Synced Hint Only:** Non-secret `providerId` and `modelId` strings stored on individual `AI Task` and `AI Quick Chat` cards.
- **Strictly Machine-Local (NEVER Synced, NEVER Exported in `.summon.json`, NEVER Sent to Summon Servers):**
  - All BYOK API keys (OS Keychain / Windows Credential Manager only),
  - Local CLI agent login sessions/tokens (managed natively by each CLI tool on disk/keychain),
  - Custom binary paths, WSL distro overrides, and local Ollama/LM Studio URLs.

---

## 6. Concrete Worked Examples & Edge Cases

- **Example 1 (Zero-API-Key Subscription Workflow):** Developer already has `Claude Code` and `Codex` logged in on their Mac. They open `Settings → AI & Agents`—both show **`Ready`** automatically with zero setup! Every `AI Task` and `AI Quick Chat` card immediately lists both subscriptions and their models in the dropdown.
- **Example 2 (Signing Into Codex From Inside Summon):** User installs `codex`, opens `Settings → AI & Agents`, sees `Codex · Sign-In Needed`, clicks **`Sign In…`**, completes OpenAI login in the browser, and sees status flip to **`Ready`** automatically.
- **Example 3 (Using Both Subscription Agents & Apple Intelligence):** User sets **Default Agent** = `Claude Code` (for repo/email/tool tasks) and **Default Quick Model** = `Apple Intelligence` (for instant offline grammar/tone rewrites). Creating either kind of `AI Task` automatically picks the right default while letting any card override its model in one dropdown.

---

## 7. Resolved Design Decisions

| ID | Topic | Status | Decision |
| --- | --- | --- | --- |
| `OQ-AI-01` | Supporting user-defined **Custom CLI Agent** profiles alongside built-in presets (`Claude Code`, `Codex`, `Gemini CLI`) | **Resolved** | Stored locally in `local_device_state.custom_cli_agents_json` and executed via `CustomPTYAdapter` ([Wave 2 Design §3.1](../../projects/ai-agents-and-wave2-design.md#31-login-shell-path--wsl-cli-discovery-off-main-actor)). |
| `OQ-AI-02` | Runtime detection of macOS 26+ On-Device Apple Foundation Models across Intel Macs, macOS 14–15, and Windows | **Resolved** | Guarded via `#if canImport(FoundationModels)` + `#available(macOS 26.0, *)` + `SystemLanguageModel.default.availability` ([Wave 2 Design §3.2](../../projects/ai-agents-and-wave2-design.md#32-on-device-apple-intelligence-oq-ai-02-resolved)). |
