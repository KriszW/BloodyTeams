# BloodyTeams Architecture

**BloodyTeams** is a fast, native desktop Microsoft Teams client built in **Blood 0.0.28** from our own protocol and systems research, featuring a **red-black obsidian & crimson** visual design and a **Discord-inspired workspace layout** where Teams behave as servers, sub-teams/channels behave as channels, and channel posts work as true structured posts with titles, importance levels, reactions, attachments, and dedicated reply threads.

## Design Pillars

1. **Zero-WebView Native GPU UI (`pkg/ui`)**: Renders directly via Blood's retained GPU UI engine — Metal on macOS, Direct3D 12 + DirectWrite on Windows (zero external DLLs), and Vulkan/wgpu + Wayland/X11 + HarfBuzz/FreeType on Linux.
2. **Discord-Like Information Hierarchy**:
   - **Far-Left Server Rail (72 pt):** Circular/squircle Team ("Server") badges with initials, active crimson indicator pills, unread badges, and quick toggles for Universal Fuzzy Search, P2P File Sharing, and Shortcuts Help.
   - **Channel Sidebar (240 pt):** Active Team banner + grouped Sub-team Channels (`#` Standard, `🔒` Private, `↗` Shared) + unread/mention pills + bottom user presence control bar.
   - **Structured Post Feed (flex fill):** Posts render as elevated obsidian cards with bold Subject titles, High/Urgent crimson badges, author + timestamp metadata, rich parsed content, interactive emoji reaction toggles, attachment chips, and clickable reply-thread summaries, paired with a New Post Composer (Subject + Body + Importance).
   - **Right Contextual Drawer (340 pt collapsible):** Opens a Post's full Thread & Reply Composer on click/Enter, or switches to the P2P File Sharing drawer.
   - **Modal Overlays:** Universal Fuzzy Search (`/` or `Ctrl+K`), Vim Command Bar (`:`), and Interactive Shortcuts Cheat Sheet (`?`).
3. **Researched Microsoft Teams Protocol Layer (`src/api/`, `src/model/`)**:
   - Typed Microsoft Graph v1.0 client for Teams, Channels, Channel Posts (`$expand=replies`), Post Replies, Edits, and Soft-Deletes.
   - Teams internal service integration for Authz regional endpoint discovery (`regionGtms`), `chatsvc` emoji reactions (`properties?name=emotions`), Presence v1 batch lookup and availability updates, and Trouter WebSocket wire-frame parsing (`1:::`, `2::`, `3:::`, `5:::`, `6:::`).
   - Strict RFC 3986 path-segment encoding for Teams thread identifiers (`19:...@thread.tacv2`) and XSS-safe HTML/Markdown conversion using Blood's `pkg/html`.
4. **Pure-Blood SQLite 3 Offline Cache (`src/cache/`)**:
   - Built on Blood's pure-Blood `pkg/sql` + `pkg/sql/sqlite` (`bsqlite`) engine with forward-only schema migrations (`schema_migrations`), WAL mode, and parameterized `sql"..."` queries.
5. **Deterministic Headless Click-Through E2E Verification (`src/mock/`, `src/e2e_tests.blood`)**:
   - A full stateful local Mock Microsoft Teams HTTP server (`127.0.0.1:<ephemeral_port>`) speaks the exact Teams API wire contracts, enforces Bearer authentication, logs every HTTP call, and supports fault injection (401, 404, 500/503, malformed JSON).
   - E2E tests boot the real HTTP mock server and drive the real `pkg/ui` layout engine headlessly (`ui.Scene` + `ui.Window.headless`), looking up actual laid-out widget bounding boxes (`scene.rect_of(id)`), clicking real pointer coordinates (`ui.Input.Move/Down/Up`), typing into real fields (`ui.Input.Commit/Key`), auditing frames with `ui.lint_layout`, and verifying live HTTP traffic on the mock server.

## Module Map

| Directory | Namespace | Responsibility |
|---|---|---|
| `src/model/` | `bloodyteams.model` | Core domain structs (`Team`, `Channel`, `Post`, `Reply`, `Reaction`, `Attachment`, `UserProfile`, `PresenceStatus`), validation, HTML/Markdown codec |
| `src/api/` | `bloodyteams.api` | Endpoint URL builders, regional endpoint rewriting, Trouter WebSocket frame codec, auth session/authz exchange, typed HTTP `TeamsClient` |
| `src/cache/` | `bloodyteams.cache` | Pure-Blood SQLite 3 offline persistence and forward-only schema migrations |
| `src/mock/` | `bloodyteams.mock` | Stateful local Mock Microsoft Teams HTTP server (`http.App` + real loopback TCP) with synthetic seed workspace & fault injection |
| `src/vim/` | `bloodyteams.vim` | Preview: Modal Vim motion engine (`Normal`/`Insert`/`Command`/`Search`/`Visual`), count prefixes, chords, ex-commands |
| `src/search/` | `bloodyteams.search` | Preview: 3-tier hybrid fuzzy search engine (64-bit ASCII bitmask + inverted trigram index + `trie.RadixMap` + `fuzzy.Matcher` Gotoh DP) |
| `src/p2p/` | `bloodyteams.p2p` | Preview: Cross-platform `BTP2` framed TCP file transfer + per-chunk/whole-file SHA-256 verification + UDP LAN discovery beacons |
| `src/ui/` | `bloodyteams.ui` | Red-black obsidian/crimson theme, Discord-style UI views, state controller, and desktop entrypoint |
| `src/e2e_tests.blood` | `bloodyteams.e2e` | End-to-end UI-click tests driving the real UI against the live local Mock Teams HTTP server |

See [docs/PREVIEW_RESEARCH.md](PREVIEW_RESEARCH.md) for deep technical investigations of the Vim motions, P2P file sharing, and hybrid fuzzy search preview features.
