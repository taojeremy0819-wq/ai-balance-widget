<div align="center">

# AI Balance Widget

**English** | [简体中文](README.zh-CN.md)

**Lightweight Windows desktop widget for monitoring AI quotas & API balances · Unified multi-account manager · Local DPAPI encryption**

[![Release](https://img.shields.io/github/v/release/taojeremy0819-wq/ai-balance-widget?style=flat-square)](https://github.com/taojeremy0819-wq/ai-balance-widget/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6?style=flat-square)]()
[![Zero Runtime](https://img.shields.io/badge/Runtime-Zero%20Extra%20Deps-success?style=flat-square)]()
[![i18n](https://img.shields.io/badge/Language-EN%20%7C%20%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-orange?style=flat-square)]()

</div>

---

## Previews

> All screenshots below are rendered off-screen with **purely fictional demo data** and contain no real account or balance information.

<table>
  <tr>
    <th align="center">Dark Theme (Default)</th>
    <th align="center">Light Theme</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/preview-dark-en.png" alt="Dark theme preview" width="320"></td>
    <td align="center"><img src="docs/preview-light-en.png" alt="Light theme preview" width="320"></td>
  </tr>
</table>

<p align="center">
  <strong>Unified Multi-Account Configuration Center</strong><br>
  <img src="docs/preview-accounts-en.png" alt="Accounts configuration preview" width="680">
</p>

---

## Key Features

- **6 Major AI Providers in One Card**: **ChatGPT / Codex**, **Gemini** (local Antigravity live quota), **DeepSeek** (API balance), **WorkBuddy** (China-region credits & daily usage), **Claude**, and **Grok**. Additional provider modules from upstream are preserved in `app/`.
- **Unified Multi-Account Management**:
  - Clean two-pane manager: services on the left, accounts with **visibility checkboxes** on the right.
  - Shows readable identities (e.g., `alice@example.com` or masked key `sk-de…9f2a`) instead of raw hashes. Supports **add, delete (with confirmation), alias, and reorder**.
  - **Built-in ChatGPT OAuth PKCE Sign-In**: Browser authorization flow with a **Copy link** button so you can sign in to a second account in an incognito window without session clashes, plus **Sync local Codex**.
  - **Multi-Account DeepSeek & WorkBuddy**: Save multiple API keys or WorkBuddy accounts independently while staying compatible with legacy single-account snapshots.
- **Minimal Dynamic Context Menu**:
  - `Refresh now`
  - `Refresh interval ▸` (1 / 5 / 15 / 60 minutes)
  - `Accounts ▸` (dynamically lists only enabled providers; opens straight to that provider)
  - `Open usage page ▸` (only shows enabled providers)
  - `Settings…`, `Always on top`, `Lock position`, `Click-through (background mode)`, `Run at startup`
- **Bilingual (English / Simplified Chinese)**:
  - Defaults to `auto` — automatically follows your Windows display language (English on non-Chinese systems, Simplified Chinese on Chinese systems).
  - Switch language manually anytime in **Settings…** or directly inside the Setup wizard (`English / 简体中文` button).
- **Thoughtful Desktop Experience**:
  - Dark & Light themes, Compact / Full layout, 1–3 columns, adjustable opacity, high-DPI scaling.
  - **Click-through mode**: Ignores mouse hover/clicks so it never gets in the way; double-click or right-click the tray icon to turn it off.
  - **Zero Extra Runtime**: Powered by Windows 10/11 built-in PowerShell + WinForms and a tiny native .NET Framework launcher — no Node.js, Python, or Electron required.

---

## Download & Install

### Option 1: Single-File Setup Wizard (Recommended)

Download **`AIUsageWidget-Setup-v1.1.0.exe`** from the [Releases page](https://github.com/taojeremy0819-wq/ai-balance-widget/releases):

1. Run the installer (**no administrator privileges required**; installs to `%LOCALAPPDATA%\Programs\AIUsageWidget` by default).
2. Supports instant language switching (`English / 简体中文`) right inside the wizard.
3. Optional desktop shortcut, Start Menu shortcut, and launch-on-finish.
4. Standard uninstall via Windows **Settings → Apps**. **Upgrades preserve your settings, history, and encrypted local accounts.**

### Option 2: Portable ZIP

Download **`AIUsageWidget-Portable-v1.1.0.zip`** from the [Releases page](https://github.com/taojeremy0819-wq/ai-balance-widget/releases):

1. Extract to a fixed folder.
2. Double-click **`AIUsageWidget.exe`**.

### Option 3: Build from Source

Uses Windows 10/11 built-in `.NET Framework 4` C# compiler (`csc.exe`) — no extra SDK needed:

```powershell
git clone https://github.com/taojeremy0819-wq/ai-balance-widget.git
cd ai-balance-widget
.\build\Build-Release.ps1
```

The build script runs AST syntax checks, bilingual JSON key-parity validation, and a privacy regex scan, then outputs to `dist\`:
- `AIUsageWidget-Setup-v1.1.0.exe`
- `AIUsageWidget-Portable-v1.1.0.zip`
- `SHA256SUMS.txt`

---

## Quick Start

1. Launch the widget; the card appears in the corner and an icon is placed in the system tray.
2. If **Click-through mode** is enabled, **right-click or double-click the tray icon** to interact.
3. Open **Right-click → Accounts** and pick a provider:
   - **ChatGPT**: Click `+ Add ChatGPT account…` to authorize in your browser (use **Copy link** + incognito window for a second account).
   - **DeepSeek**: Click `+ Add DeepSeek account…` and paste an `sk-` API key with an optional alias.
   - **WorkBuddy**: Click `+ Sign in to WorkBuddy…` to complete official browser sign-in.
   - **Gemini**: With Antigravity Powertools active, click `Refresh local account` to read your live local quota snapshot.
4. **Check** an account to display it on the panel, **uncheck** to hide it, then click **Save and close**.
5. Double-click any provider card to open its official usage page.

---

## Privacy & Security

- **No third-party servers**: Every request goes straight to each provider's official endpoint. Zero telemetry, analytics, or relays.
- **Encrypted local storage**: Credentials and API keys are encrypted with **Windows current-user DPAPI** under `%LOCALAPPDATA%\AIUsageWidget\accounts\*.snapshot`, with ACLs restricted to your user account and SYSTEM.
- **100% open & auditable**: Launcher, uninstaller, setup wizard, and all PowerShell scripts are plain open-source code with no obfuscation.

---

## Credits & License

This project builds on the following open-source projects, preserving all original MIT notices (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)):

| Upstream Project | License | What We Used / Adapted |
| :--- | :--- | :--- |
| [Regine88/ai-usage-widget](https://github.com/Regine88/ai-usage-widget) | MIT License | Core widget architecture, multi-provider quota/balance parsers, DPAPI snapshot storage, config & layout engine |
| [Javis603/token-monitor](https://github.com/Javis603/token-monitor/tree/v0.74.0) (v0.74.0) | MIT License | WorkBuddy China-region OAuth browser sign-in protocol, refresh contract, and credit-package mapping (PowerShell port) |
| Antigravity Powertools | Local snapshot | Read-only parsing of local `quota-snapshots.json` for Gemini live quota |

Licensed under the [MIT License](LICENSE).
