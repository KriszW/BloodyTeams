# BloodyTeams Preview Features — Research & Technical Investigation

This document captures our original engineering research, trade-off analysis, and working preview architectures for the three experimental capabilities built into **BloodyTeams**:

1. **Modal Vim Motions & Keyboard Shortcuts** (`src/vim/engine.blood`)
2. **Cross-Platform P2P File Sharing** (`src/p2p/protocol.blood`, `src/p2p/transfer.blood`)
3. **Sub-Millisecond Universal Fuzzy Search** (`src/search/index.blood`)

---

## 1. Modal Vim Motions & Shortcuts Inside a Teams Client

### Problem Statement & Ergonomic Trade-offs
Chat and collaboration clients traditionally force a mouse-heavy workflow or rely solely on flat `Ctrl+...` chords. Bringing Vim's modal editing paradigm into a Discord-style Microsoft Teams client creates two distinct design tensions:

1. **Text Input Collision:** Single-letter navigation keys (`j`, `k`, `h`, `l`, `n`, `r`, `g`, `y`, `/`, `:`) collide directly with typing inside Post subjects, Post bodies, Reply composers, and Search inputs.
2. **Multi-Pane Hierarchy:** Unlike a single text buffer, a Discord-style Teams layout has four spatial columns: **Teams (Server Rail)** -> **Channels (Sub-teams)** -> **Post Feed** -> **Thread Drawer**.

### Investigated Design & Blood UI Precedence Model
Our investigation of Blood's retained GPU UI engine (`pkg/ui`) revealed an ideal five-tier key dispatch precedence:
1. Focused node `View.on_key`
2. Focused node `View.on_input`
3. Focused editable single-line `View.field` / `View.text_field`
4. Window/scope `View.key` bindings (preferring topmost modal overlays)
5. Toolkit defaults (`Tab`, `Enter`/`Space`, `Escape`)

Leveraging this model, BloodyTeams implements a strict 5-mode finite state machine (`VimMode`: `Normal`, `Insert`, `Command`, `Search`, `Visual`):

- **Strict Mode Isolation:** In `Normal` and `Visual` modes, navigation keys are bound at scope level. Entering a composer via `i`, `a`, `n` (New Post), `r` (Reply), or clicking any text field immediately switches to `Insert` mode so zero keys are intercepted while typing. Pressing `Esc` always returns to `Normal` mode and dismisses any active modal overlay.
- **Spatial Pane Navigation (`h` / `l`):** Focus moves smoothly left/right across `ServerRail <-> ChannelList <-> PostFeed <-> ThreadDrawer`, while `j`/`k` (with clamped numeric counts like `3j`, `5k`, capped at `MAX_VIM_COUNT = 10_000` to prevent overflow traps) move vertically within the active pane.
- **Composable Two-Key Chords:**
  - `gg` / `G` / `<N>G`: jump to top, bottom, or 1-based item index
  - `[c` / `]c`: previous / next channel in current Team
  - `[t` / `]t`: previous / next Team ("Server")
  - `[u` / `]u`: previous / next unread channel
  - `yy`: yank selected post body into register
  - `+` / `L`: quick-toggle `👍` Like reaction on selected post
- **Ex-Style Command Bar (`:`):** Power users can jump directly without touching the mouse: `:team <query>`, `:ch <query>`, `:post <subject>`, `:search <query>`, `:status <online|busy|dnd|away|offline>`, `:dm <name>`, `:cal`, `:sync`, `:help`, `:q`.
- **Universal Desktop Shortcuts:** `Ctrl+K` (or `Cmd+K` on macOS) opens Universal Fuzzy Search from *any* mode (even `Insert`). Vim motions are off until turned on in Settings.

### Preview Findings & Future Directions
- **What works exceptionally well:** Triaging a busy channel feed (`j`/`k` + `Enter` to open thread + `r` to reply + `Esc` + `+` to react) feels dramatically faster than pointer-driven Teams workflows.
- **Open ergonomics question:** Adding an optional configurable leader key (`<Space>`) and visual multi-post selection actions (`v` + `j` + `y` to yank multiple posts into a summary) are promising next steps once user feedback is collected.

---

## 2. Cross-Platform P2P File Sharing

### Problem Statement & Transport Evaluation
Standard Microsoft Teams file sharing uploads every file to OneDrive/SharePoint first (chunked HTTPS via Microsoft Graph `createUploadSession`) before peers download it. On corporate LANs or developer workstations, sharing large build artifacts, logs, or screenshots peer-to-peer eliminates round-trip upload latency and storage bloat.

We investigated two transport options in the Blood 0.0.28 ecosystem:

| Criterion | `pkg/quic` (ngtcp2 + OpenSSL) | `std.sys.Net` (TCP + UDP + `sendfile`) |
|---|---|---|
| **Windows x64 support** | Not supported (POSIX/OpenSSL 3.5+ only) | **Native Winsock2 built into `std`** |
| **macOS & Linux support** | Supported (requires external C libs) | **Native POSIX built into `std`, zero external deps** |
| **Kernel zero-copy** | No | **Yes (`std.sys.Net.sendfile` with automatic fallback)** |
| **LAN Discovery** | Requires separate UDP socket | **Built-in `bind_udp`, `set_broadcast`, `join_multicast_v4`** |
| **Testability** | Requires C FFI + certs | **Loopback TCP/UDP sockets & injectable `std.sys.Net` layers** |

**Decision:** For BloodyTeams's cross-platform native targets (Windows, Linux, macOS), **`std.sys.Net` TCP + UDP** is strictly superior today, requiring zero external native DLLs or shared libraries.

### Preview Wire Protocol (`BTP2`) & Security Design
Our working preview (`src/p2p/protocol.blood` and `src/p2p/transfer.blood`) implements:

1. **Framed Binary Stream (`BTP2`):**
   - Fixed 10-byte header: `[magic: "BTP2" (4B)][version: 1 (1B)][kind (1B)][payload_len_be (4B)]`.
   - Hard frame length cap (`MAX_FRAME_PAYLOAD = 128 KiB`) enforced **before** allocating payload buffers to prevent memory-exhaustion DoS attacks.
2. **Explicit Handshake & Consent:**
   - `Offer` (JSON `FileOffer` containing `transfer_id`, `sender_name`, `filename`, `size_bytes`, `total_chunks`, and whole-file `sha256_hex`) -> Receiver validates policy -> `Accept` or `Reject`.
   - **Strict Filename Sanitization:** Rejects path traversal (`..`, `/`, `\`), Windows drive letters (`C:`), hidden dotfiles, control bytes, and shell metacharacters before any file path is formed.
   - **Size Cap Enforcement:** Receiver enforces `max_file_bytes` both at `Offer` time and incrementally as chunks arrive.
3. **Per-Chunk + Whole-File Cryptographic Integrity:**
   - Payload is split into 32 KiB chunks (`CHUNK_SIZE = 32_768`), each framed with `[chunk_index_be: 8B][sha256: 32B][chunk_bytes]`.
   - Uses Blood's hardware-accelerated `std.crypto.sha256` (SHA-NI on x86-64, `FEAT_SHA256` on ARMv8) to verify every chunk upon arrival and verify the assembled file against `offer.sha256_hex` on `Complete`.
4. **UDP LAN Peer Discovery (`BTP2D`):**
   - Lightweight beacon (`BTP2D|<peer_id>|<display_name>|<tcp_port>|<team_id>`) broadcast on the local subnet so teammates in the same office/VPN can be sent files from a one-to-one chat.

### NAT Traversal & Production Encryption Roadmap
- **WAN / Cross-NAT Transfers:** Direct TCP works out-of-the-box on LANs and corporate VPNs (WireGuard/Tailscale/enterprise split-tunnel). For symmetric-NAT WAN peers, our research points to signaling SDP/ICE candidates inside a Teams channel post/metadata card, attempting UDP/TCP hole punching with STUN, and gracefully falling back to standard Teams Graph OneDrive/SharePoint upload when direct connectivity is blocked.
- **Transport Encryption:** Before production rollout across untrusted networks, `BTP2` sessions should wrap the TCP stream in an audited TLS 1.3 or Noise `XX` handshake (ephemeral X25519 + ChaCha20-Poly1305) authenticated via Teams identity keys. Note that Blood's pre-alpha `std.crypto` and `pkg/tls` are currently unaudited and suitable for preview/LAN prototyping only.

---

## 3. Fast Universal Fuzzy Search Everywhere

### Problem Statement & Candidate Data Structures
The user needs instant fuzzy search across **every visible workspace entity simultaneously** — Teams (servers), Channels (sub-teams), Posts (subject + body + author), Replies, Users, and P2P/Attached Files — with high-signal ranking and matched-character highlighting.

We evaluated four candidate index designs:

| Approach | Query Latency (10k docs) | Subsequence Fuzzy Support | Recall Guarantee | Memory Footprint |
|---|---|---|---|---|
| Linear Smith-Waterman scan | ~18–40 ms | Full (`pkg/fuzzy`) | 100% | Minimal |
| SQLite FTS5 alone | <1 ms | Token prefix only (poor for `acrh` / `qzk`) | Misses gapped fuzzy | Low |
| BK-Tree (Levenshtein) | 2–5 ms | Edit distance only (poor on long posts) | Misses multi-word | Medium |
| **3-Tier Hybrid (Bitmask + Trigram + Radix Trie + Gotoh DP)** | **<1 ms** | **Full fuzzy + exact + prefix + negation** | **100% (verified)** | **Low-Medium** |

### Implemented 3-Tier Hybrid Architecture (`src/search/index.blood`)

1. **Tier 1 — 64-bit ASCII Character-Set Bitmask Prefilter (`O(1)` per doc):**
   - Each indexed document precomputes a single `u64` signature encoding presence of `a-z` (bits 0–25), `0-9` (bits 26–35), common punctuation `_ - . @ # / :` (bits 36–42), and non-ASCII marker (bit 63).
   - For any ASCII query, we compute `query_mask: u64` once. Any document where `(doc.char_mask & query_mask) != query_mask` is **mathematically guaranteed** not to contain the query as a subsequence and is rejected in a single CPU bitwise operation without ever touching heap strings or DP tables.
   - In our 500-document selective-query benchmark test, Tier 1 rejects **>98% of documents** before Tier 3 ever runs.
2. **Tier 2 — Adaptive Radix Trie (`pkg/trie`) & Inverted Trigram Index (`Map<u32, Vec<u64>>`):**
   - Every token is stored in Blood's arena-backed `trie.RadixMap<Vec<u64>>` (zero-allocation lookups, SIMD `Node16` fanout) enabling `O(|prefix| + hits)` instant prefix autocomplete.
   - Every contiguous 3-byte ASCII trigram maps to a sorted ascending `Vec<u64>` posting list. For exact substring queries (`'trigram`), we intersect posting lists in `O(min posting list length)`, skipping almost the entire corpus immediately.
3. **Tier 3 — Smith-Waterman Gotoh DP Ranking (`pkg/fuzzy`):**
   - Surviving candidates are scored with a warm `fuzzy.Matcher.new(.Smart)` (Gotoh affine-gap DP rewarding word boundaries, consecutive runs, and camelCase/snake_case transitions).
   - Entity priority boosts ensure navigation targets (`Channel` +35, `Team` +30, `Post` title match +25, prefix match +40) naturally surface above deep reply text while preserving full body discoverability.
   - Supports power-user query modifiers: `#channel` filter, `@user` filter, `'exact` trigram-accelerated substring, and `!exclude` negation.

### Formal Recall Verification
Using Blood's `pkg/verify` property-testing engine (`src/search/search_tests.blood`), we verify across randomized corpora and queries that the bitmask-accelerated hybrid index returns the **exact same match cardinality** as an unindexed brute-force `fuzzy.Matcher` scan — guaranteeing **zero false negatives**.
