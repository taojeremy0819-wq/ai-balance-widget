# Third-Party Notices & Attributions

本仓库（`ai-balance-widget`）是在开源社区优秀项目基础上进行的二次开发与增强，特此致谢并保留全部原始许可声明。

---

## 1. Regine88/ai-usage-widget (MIT License)

- **仓库地址**：https://github.com/Regine88/ai-usage-widget
- **借鉴 / 基于部分**：
  - Windows 桌面悬浮窗主架构（`app/AiUsageWidget.ps1`）
  - 多供应商额度与余额查询模块（ChatGPT/Codex、Gemini、Claude、Grok、Kimi、Cline、Cursor、GLM/Z.AI、GitHub Copilot、OpenRouter、Command Code、DeepSeek）
  - Windows 当前用户 DPAPI 加密快照存储机制（`app/SecureSnapshot.ps1`）
  - 配置验证、布局引擎、双语本地化与趋势历史模块
- **许可协议**：MIT License

---

## 2. Javis603/token-monitor v0.74.0 (MIT License)

- **仓库地址**：https://github.com/Javis603/token-monitor/tree/v0.74.0
- **借鉴 / 移植部分**：
  - `app/WorkBuddyQuota.ps1` 移植了 WorkBuddy 国内版官方网页 OAuth 登录协议、凭据续期契约与积分包解析映射：
    - `https://github.com/Javis603/token-monitor/blob/v0.74.0/src/shared/providers/workbuddy/oauth.js`
    - `https://github.com/Javis603/token-monitor/blob/v0.74.0/src/electron/providers/workbuddy/oauthLogin.js`
    - `https://github.com/Javis603/token-monitor/blob/v0.74.0/src/shared/providers/workbuddy/limits.js`
- **说明**：本项目为纯 PowerShell 移植实现，不捆绑也不依赖 Token Monitor 或 Electron。
- **原始 MIT 许可证**：

```text
MIT License

Copyright (c) 2026 Javis

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 3. 本项目新增与改进内容

在以上开源基础之上，本项目主要新增与重构了以下功能：

- **统一分服务多账号配置中心**：按服务分组管理账号（ChatGPT / Gemini / DeepSeek / WorkBuddy / Claude / Grok），支持单个服务下多账号勾选显隐、添加/登录、删除、备注与排序。
- **ChatGPT 官方 OAuth PKCE 登录弹窗**（`app/CodexLogin.ps1`）：支持直接浏览器授权登录、一键复制登录链接到无痕窗口添加第二个账号（避免串号），以及从本机 Codex 同步。
- **DeepSeek 与 WorkBuddy 多账号扩展**：支持保存并独立展示多个 DeepSeek API Key 与多个 WorkBuddy 国内版账号，同时向下兼容原有单账号快照。
- **精简动态右键菜单与设置面板**：消除重复与无效菜单项，右键菜单仅动态展示已启用服务。
- **开源 C# 一键安装包工程**（`build/`）：提供完全开源、零第三方依赖的 Windows 单文件安装包（`AIUsageWidget-Setup-v1.0.0.exe`）、启动器（`AIUsageWidget.exe`）与标准卸载器（`Uninstall.exe`），升级时自动保留个人配置与账号。

---

## 4. Antigravity Powertools

- Gemini 本地实时额度通过只读读取本机 Antigravity Powertools 写入的 `quota-snapshots.json` 实现（不含任何私钥提取或篡改逻辑）。
