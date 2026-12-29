<div align="center">

# AI 余额悬浮窗（AI Balance Widget）

[English](README.md) | **简体中文**

**轻量级 Windows 桌面 AI 额度与余额监控悬浮窗 · 统一多账号管理 · 中英双语 · 纯本地加密存储**

[![Release](https://img.shields.io/github/v/release/taojeremy0819-wq/ai-balance-widget?style=flat-square)](https://github.com/taojeremy0819-wq/ai-balance-widget/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6?style=flat-square)]()
[![Zero Runtime](https://img.shields.io/badge/Runtime-Zero%20Extra%20Deps-success?style=flat-square)]()
[![i18n](https://img.shields.io/badge/Language-EN%20%7C%20%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-orange?style=flat-square)]()

</div>

---

## 界面预览

> 以下预览图均使用**纯虚构演示数据**离屏渲染生成，不包含任何真实账号或个人余额信息。

<table>
  <tr>
    <th align="center">深色主题（默认）</th>
    <th align="center">浅色主题</th>
  </tr>
  <tr>
    <td align="center"><img src="docs/preview-dark.png" alt="深色主题预览" width="320"></td>
    <td align="center"><img src="docs/preview-light.png" alt="浅色主题预览" width="320"></td>
  </tr>
</table>

<p align="center">
  <strong>统一分服务多账号配置中心</strong><br>
  <img src="docs/preview-accounts.png" alt="统一账号配置窗口预览" width="680">
</p>

---

## 核心特性

- **6 大主流服务集中监控**：**ChatGPT / Codex**、**Gemini**（Antigravity 本地实时额度）、**DeepSeek**（API 余额）、**WorkBuddy**（国内版积分与今日用量）、**Claude**、**Grok**；同时保留原项目更多扩展模块源码。
- **真正可用的多账号管理**：
  - 左侧按服务分类，右侧以复选框控制**每个账号是否在面板中显示**。
  - 列表直接展示可读邮箱（如 `alice@example.com`）或遮罩密钥（如 `sk-de…9f2a`），支持**备注、上移/下移排序、确认删除**。
  - **ChatGPT 内置 OAuth PKCE 登录**：支持浏览器一键登录、**复制登录链接到无痕窗口添加第二个账号**（防止串号），以及从本机 Codex 同步。
  - **DeepSeek / WorkBuddy 多账号**：支持添加多个独立 API Key 或多个 WorkBuddy 账号，并自动向下兼容单账号快照。
- **完整中英双语（自动跟随系统 + 手动切换）**：
  - 默认 `auto` 模式：中文 Windows 自动显示简体中文，英文及其他语言系统自动显示 English。
  - 可在**设置…**中随时切换界面语言，安装向导右上角也支持 **`English / 简体中文`** 实时切换。
- **精简清晰的动态右键菜单**：
  - `立即刷新`
  - `刷新间隔 ▸`（1 / 5 / 15 / 60 分钟）
  - `账号配置 ▸`（仅显示当前已启用的服务，点击直达对应服务的账号管理页）
  - `打开用量页 ▸`（仅显示当前已启用的服务）
  - `设置…`、`浮在窗口上`、`锁定位置`、`无法选中（背景穿透）`、`开机启动`
- **贴心的桌面体验**：
  - 深色 / 浅色双主题、紧凑 / 标准布局、1–3 列排版、透明度调节、高 DPI 自适应。
  - **背景穿透模式**：开启后鼠标完全穿透不遮挡操作，双击或右键托盘图标可随时关闭。
  - **纯本地零依赖**：基于 Windows 10/11 自带 PowerShell + WinForms 与 .NET Framework 原生编译启动器，无需安装 Python / Node.js / Electron。

---

## 下载与安装

### 方式一：一键安装包（推荐）

前往 [Releases 页面](https://github.com/taojeremy0819-wq/ai-balance-widget/releases) 下载 **`AIUsageWidget-Setup-v1.1.0.exe`**：

1. 双击运行安装向导（**无需管理员权限**，默认安装至 `%LOCALAPPDATA%\Programs\AIUsageWidget`）。
2. 向导右上角支持一键切换 **`English / 简体中文`**。
3. 可选创建桌面快捷方式、开始菜单快捷方式、安装后立即启动。
4. 支持直接从 Windows「设置 → 应用」标准卸载，且**覆盖升级时自动保留个人配置、历史数据与本地加密账号**。

### 方式二：绿色便携版

前往 [Releases 页面](https://github.com/taojeremy0819-wq/ai-balance-widget/releases) 下载 **`AIUsageWidget-Portable-v1.1.0.zip`**：

1. 解压到任意固定文件夹。
2. 双击 **`AIUsageWidget.exe`** 即可运行。

### 方式三：从源码自行构建

Windows 10/11 自带 `.NET Framework 4` C# 编译器 `csc.exe`，无需额外安装 SDK：

```powershell
git clone https://github.com/taojeremy0819-wq/ai-balance-widget.git
cd ai-balance-widget
.\build\Build-Release.ps1
```

构建脚本会自动执行 AST 语法检查、中英文语言包键一致性校验与隐私正则扫描，并在 `dist\` 目录输出：
- `AIUsageWidget-Setup-v1.1.0.exe`（单文件图形安装包）
- `AIUsageWidget-Portable-v1.1.0.zip`（绿色便携压缩包）
- `SHA256SUMS.txt`（文件校验哈希）

---

## 快速上手

1. 启动后在屏幕角落会出现悬浮窗卡片（并在右下角系统托盘显示图标）。
2. 若当前开启了「背景穿透」，**右键或双击右下角托盘图标**即可唤醒交互。
3. **右键 → 账号配置**，选择需要使用的服务：
   - **ChatGPT**：点击 `+ 添加 ChatGPT 账号…`，在浏览器完成授权；若需添加第二个账号，点击 **复制登录链接** 并在无痕窗口打开登录。
   - **DeepSeek**：点击 `+ 添加 DeepSeek 账号…`，填写开放平台 `sk-` 开头的 API Key 和可选备注。
   - **WorkBuddy**：点击 `+ 登录 WorkBuddy 账号…`，在浏览器完成腾讯官方登录后自动保存。
   - **Gemini**：开启 Antigravity Powertools 后，点击 `刷新本机账号` 即可只读同步本机实时额度。
4. 在对应服务列表中，**勾选账号即显示在悬浮窗，取消勾选即隐藏**，点击「保存并关闭」立即生效。
5. 双击任意卡片行即可在浏览器打开该服务的官方用量页。

---

## 隐私与安全说明

- **零第三方服务器**：所有查询请求均直接发往各服务官方接口，不经过任何中转、遥测或统计服务。
- **本机加密存储**：所有登录凭据与 API Key 均通过 **Windows 当前用户 DPAPI** 加密保存于 `%LOCALAPPDATA%\AIUsageWidget\accounts\*.snapshot`，并收紧文件 ACL 权限仅当前用户与系统可读。
- **开源可审计**：启动器、卸载器、安装包与全部业务脚本源码 100% 开源（无混淆、无闭源二进制黑盒）。

---

## 致谢与开源借鉴

本项目基于以下优秀开源项目二次开发，并保留全部原始 MIT 许可证与署名，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)：

| 来源项目 | 许可协议 | 借鉴 / 复用内容 |
| :--- | :--- | :--- |
| [Regine88/ai-usage-widget](https://github.com/Regine88/ai-usage-widget) | MIT License | 悬浮窗主体架构、多供应商额度/余额解析、DPAPI 加密快照存储、配置与布局引擎 |
| [Javis603/token-monitor](https://github.com/Javis603/token-monitor/tree/v0.74.0) (v0.74.0) | MIT License | WorkBuddy 国内版官方网页 OAuth 登录协议、凭据刷新契约及积分包解析映射（PowerShell 移植） |
| Antigravity Powertools | 本地快照读取 | 只读读取本机 `quota-snapshots.json` 展示 Gemini 实时额度 |

---

## 许可证

本项目基于 [MIT License](LICENSE) 开源发布。
