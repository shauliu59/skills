---
name: repo-usage-scan
description: 用户想快速了解某个 GitHub 公开仓库是干什么的、怎么用、值不值得深读时触发。触发场景包括“看看这个仓库是干嘛的”“这个 repo 是什么”“帮我快速了解 https://github.com/xxx/yyy”“这个项目值得看吗”。只针对公开仓库。
---

# GitHub 公开仓库用途速览

把一个 GitHub 公开仓库快速变成一份「这是什么 / 项目类型 / 怎么用 / 值不值得看」的结构化结论。

## 触发与不触发

**触发**：用户给出 GitHub 仓库 URL 或 `owner/repo`，想快速了解其用途、是否值得深读、怎么上手。用户说「这个仓库是干嘛的」「这是什么项目」「帮我看看这个 repo」等同义表达。

**不触发**：
- 私有仓库或需要认证/授权的仓库（本 skill 只用匿名 API，不支持）——直接告知用户本 skill 仅支持公开仓库
- 用户明确要深度代码分析、clone 下来改代码、跑起来调试
- 用户只要某一段 README 的翻译或解释

## 步骤

1. **定位脚本**：本 skill 目录下的 `scripts/repo-usage-scan.ps1`（用 `$PSScriptRoot` 自定位，可从任意目录执行；不要假设 cwd 在 skill 目录）。从 URL 或 `owner/repo` 输入，运行：
   ```powershell
   powershell -ExecutionPolicy Bypass -File "<本skill目录>/scripts/repo-usage-scan.ps1" -Repo "owner/repo"
   ```
   （脚本接受 `owner/repo` 或完整 `https://github.com/owner/repo` URL；自动重试网络抖动，10 分钟缓存同仓库。）

2. **判断项目类型**：结合脚本输出的「类型信号」+ 文件树 + README 开头，判断属于哪类：
   - **软件项目**（有 `package.json`/`pyproject.toml`/`Cargo.toml`/`go.mod`/`pom.xml` 等 + `src/` 或构建配置）
   - **文档/教程**（几乎只有 `.md`、`docs/`，无构建配置）
   - **Agent Skill 包**（有 `SKILL.md` + `manifest.json`，或描述里写 "skill"）
   - **配置/脚手架**（如 `.github/`、模板、dotfiles）
   - 拿不准时，基于 README 的「安装/快速开始」段判断它是给「用的人」还是「开发者」的。

3. **产出结构化结论**，按这个模板，用中文（保留英文技术名词）：
   ```
   ## <仓库名> 速览
   - 这是什么：1-2 句，基于描述 + README
   - 项目类型：软件 / 文档教程 / Agent Skill / 配置
   - 核心用法：怎么装、怎么跑、主要入口（引用 README 关键命令）
   - 值不值得看：<适合谁> / <不适合谁>，依据 stars、最近更新、README 质量、是否活跃维护
   - 快速上手要点：2-3 条最关键的信息
   ```
   如果脚本输出的 README 被截断或不完整，明确说明「以下基于 README 开头部分」。

## 已知限制

- 仅支持公开仓库；不碰 token/GITHUB_TOKEN（公司共享出口 IP 的匿名配额可能瞬时 403，脚本已自动重试；若仍失败，等几分钟再试或直接手动查）。
- 文件树只取顶层，不递归；如需深层结构，单独用 GitHub 网页或其它手段。
- README 全文较长时可能被终端截断，按需只取关键部分。
