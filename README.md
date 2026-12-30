# BloodyTeams

A fast, native **Microsoft Teams** desktop client written in **Blood**, built from our own protocol and systems research. It features a **red-black obsidian & crimson theme** and a **Discord-inspired layout** where Teams act as servers, sub-teams act as channels, and channel posts behave like structured posts with subjects, importance badges, reactions, and threaded replies.

## Highlights

- **Native GPU Desktop UI (`pkg/ui`)**: Renders natively on **macOS** (Metal + AppKit), **Windows** (Direct3D 12 + DirectWrite + Win32, zero external DLLs), and **Linux** (Vulkan/wgpu + Wayland/X11 + FreeType/HarfBuzz).
- **Red-Black Crimson Design System**: High-contrast obsidian backgrounds (`#09090B` / `#0F0E11` / `#141216`) paired with crisp crimson accents (`#DC2626` / `#EF4444` / `#991B1B`).
- **Discord-Style Layout with True Post Semantics**:
  - **Left Server Rail**: Teams rendered as server icons with initials, active crimson indicators, and unread badges.
  - **Channel Sidebar**: Sub-teams/channels (`#` standard, `🔒` private, `↗` shared) + bottom presence selector.
  - **Post Feed**: Top-level Posts with bold Subject titles, High/Urgent importance pills, formatted Markdown/Teams HTML content, interactive reaction pills, attachment chips, and dedicated New Post Composer (Subject + Body + Importance).
  - **Thread Drawer**: Collapsible right drawer displaying the parent post, chronological replies, and a dedicated Reply Composer.
- **Researched Teams Protocol Stack & Pure-Blood SQLite Cache**:
  - Typed HTTP client targeting Microsoft Graph v1.0, Authz (`regionGtms`), `chatsvc` reactions/emotions, Presence v1, and Trouter WebSocket wire framing.
  - Pure-Blood SQLite 3 offline cache (`pkg/sql` + `pkg/sql/sqlite`) with forward-only schema migrations.
  - Built-in stateful **Mock Microsoft Teams HTTP Server** (`src/mock/`) for offline demos and deterministic E2E testing.

## Preview Features (Researched & Implemented)

See [docs/PREVIEW_RESEARCH.md](docs/PREVIEW_RESEARCH.md) for our technical investigation, architecture trade-offs, and algorithm analysis.

1. **Modal Vim Motions & Shortcuts (`src/vim/`)**:
   - `Normal`, `Insert`, `Command`, `Search`, and `Visual` modes with strict input isolation.
   - Spatial pane navigation (`h`/`l`), count prefixes (`3j`, `5k`, `2G`), two-key chords (`gg`, `yy`, `[c`/`]c`, `[t`/`]t`, `[u`/`]u`), ex-commands (`:team`, `:ch`, `:post`, `:search`, `:status`, `:p2p`, `:help`, `:q`), and desktop shortcuts (`Ctrl+K`, `Ctrl+P`, `?`).
2. **Cross-Platform P2P File Sharing (`src/p2p/`)**:
   - Pure-Blood cross-platform TCP + UDP (`std.sys.Net`) `BTP2` framed protocol with explicit Offer/Accept/Reject handshakes, strict filename path-traversal sanitization, 32 KiB chunking, per-chunk + whole-file hardware-accelerated SHA-256 verification, and UDP LAN peer discovery beacons.
3. **Fast Universal Fuzzy Search (`src/search/`)**:
   - 3-tier hybrid engine indexing **everything visible** (Teams, Channels, Posts, Replies, Users, P2P/Attached Files):
     1. **64-bit ASCII Character-Set Bitmask** (`O(1)` single-instruction candidate rejection)
     2. **Adaptive Radix Trie (`pkg/trie`) + Inverted Trigram Posting Lists** (`O(k)` prefixes & exact `'substring` narrowing)
     3. **Smith-Waterman Gotoh DP (`pkg/fuzzy`)** with match-position highlights, `#channel`/`@user`/`!exclude` modifiers, and property-tested 100% recall vs brute-force scan.

## Getting Started

### Prerequisites
- **Blood `0.0.28`** (installed automatically via `./scripts/install-toolchain.sh` with SHA-256 verification)
- **Clang 19+** (`clang-19` on Ubuntu 24.04 with `BLOOD_CC=clang-19`, Apple Clang on macOS, LLVM `clang.exe` + `lld-link.exe` on Windows)
- On Linux desktop GUI builds: Wayland/X11/FreeType/HarfBuzz headers and `wgpu-native` (optional for headless `blood test`)

### Quick Start

```bash
# 1. Install pinned Blood toolchain
./scripts/install-toolchain.sh
export PATH="$PWD/.toolchain/0.0.28:$PATH"

# 2. Type-check and lint
blood check
blood lint

# 3. Run full test suite (unit happy/sad/bad, property tests, TCP P2P, and UI-click E2E tests)
blood test

# 4. Build native binary
blood build -o dist/bloodyteams

# 5. Launch against the built-in local Mock Teams HTTP server
./dist/bloodyteams --mock

# Or connect to a custom endpoint & bearer token
./dist/bloodyteams --server http://127.0.0.1:8080 --token "$MY_TOKEN"
```

## Testing Strategy

- **Unit Tests (Happy / Sad / Bad paths)**: `src/model/model_tests.blood`, `src/api/api_tests.blood`, `src/cache/cache_tests.blood`, `src/vim/vim_tests.blood`, `src/search/search_tests.blood`, `src/p2p/p2p_tests.blood`, `src/ui/ui_tests.blood`, `src/main_tests.blood`.
- **Property-Based Verification (`pkg/verify`)**: Proves zero false negatives in the 3-tier hybrid fuzzy search index.
- **Live Loopback TCP Tests**: Exercises both the local Mock Teams HTTP server (`src/mock/mock_tests.blood`) and multi-chunk SHA-256 verified P2P file transfers (`src/p2p/p2p_tests.blood`).
- **Real UI-Click E2E Tests (`src/e2e_tests.blood`)**: Boots the live local Mock Teams HTTP server on `127.0.0.1`, renders the real `pkg/ui` native UI headlessly (`ui.Scene` + `ui.Window.headless`), looks up real laid-out widget bounding boxes (`scene.rect_of(id)`), synthesizes real pointer clicks and keystrokes at widget coordinates, audits layout integrity via `ui.lint_layout`, and verifies real HTTP requests received by the Mock Teams API.

## Cross-Platform CI & Releases

- **CI (`.github/workflows/ci.yml`)**: Runs checks, linting, full unit & E2E tests, and native binary builds on **Linux x64**, **macOS arm64**, and **Windows x64**.
- **Release (`.github/workflows/release.yml`)**: Pushing a `v*` tag (or running via `workflow_dispatch`) builds, verifies, checksums (`SHA256SUMS.txt`), and publishes native release bundles:
  - `bloodyteams-<ver>-linux-x64.tar.gz` & `.deb`
  - `bloodyteams-<ver>-macos-arm64.app.zip`
  - `bloodyteams-<ver>-windows-x64.zip`

## Documentation

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — System architecture, Teams protocol integration, and SQLite cache
- [docs/PREVIEW_RESEARCH.md](docs/PREVIEW_RESEARCH.md) — Technical research behind Vim motions, P2P file sharing, and hybrid fuzzy search

## License

MIT — see [LICENSE](LICENSE).
