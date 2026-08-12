# repo-usage-scan

Claude Code skill：快速把任意 GitHub **公开**仓库变成一份「这是什么 / 项目类型 / 怎么用 / 值不值得看」的结构化结论。

## 功能

一条命令拉取并输出：

- 仓库元数据（描述 / 语言 / stars / forks / 创建与推送时间 / 默认分支）
- 顶层文件树（目录与文件分开）
- 类型信号（识别 `package.json`、`pyproject.toml`、`Cargo.toml`、`SKILL.md`、`manifest.json` 等，帮助判断项目类型）
- README 全文

然后由 Claude 综合这些信息产出结构化结论。

## 安装

将本目录放到 Claude Code 的 skills 目录：

```powershell
# Windows（个人 skill 目录）
Copy-Item -Recurse . $HOME\.claude\skills\repo-usage-scan
```

或直接 clone 本仓库到 skills 目录：

```powershell
git clone git@github.com:shauliu59/repo-usage-scan.git $HOME\.claude\skills\repo-usage-scan
```

## 使用

在 Claude Code 里说：

- 「看看这个仓库是干嘛的 https://github.com/owner/repo」
- 「这个 repo 是什么？」
- 「这个项目值不值得看？」

底层脚本也可独立运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\repo-usage-scan.ps1 -Repo "owner/repo"
```

接受 `owner/repo` 或完整 URL。无 token，匿名访问，10 分钟文件缓存（`$env:TEMP\repo-usage-scan\cache.json`），网络抖动自动重试最多 3 次。

## 限制

- 仅支持**公开**仓库；私有仓库需要授权，不在本 skill 范围。
- 文件树只取顶层，不递归。
- 公司共享出口 IP 的匿名 API 配额可能瞬时打满（403），重试即可恢复。
