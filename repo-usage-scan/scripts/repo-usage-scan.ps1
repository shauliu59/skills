<#
.SYNOPSIS
    快速查看 GitHub 公开仓库用途：元数据 + README + 文件树 + 类型信号，一条命令。
.DESCRIPTION
    匿名访问 GitHub API 与 raw.githubusercontent.com，无需 token。
    只支持公开仓库。网络层错误 / 429 / 5xx 自动重试最多 3 次。
    10 分钟文件缓存（$env:TEMP\repo-usage-scan\cache.json），同仓库重复查询秒回。
.PARAMETER Repo
    owner/repo 或完整 https://github.com/owner/repo URL。
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\repo-usage-scan.ps1 -Repo joeseesun/qiaomu-learning
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Repo
)

$ErrorActionPreference = 'Stop'

# 支持 owner/repo 或完整 URL 两种输入
if ($Repo -match 'github\.com/([^/]+/[^/]+)') {
    $Repo = $Matches[1]
}
$Repo = $Repo.TrimStart('/').TrimEnd('/')
if ($Repo -notmatch '^[^/]+/[^/]+$') {
    Write-Error "格式应为 owner/repo，例如 joeseesun/qiaomu-learning"
    exit 1
}

$headers = @{ 'User-Agent' = 'repo-usage-scan' }

# 带重试的请求：网络层错误 / 限速 429 / 服务端 5xx 才重试，最多 3 次；4xx（如 404）直接抛错
function Invoke-GhrRest {
    param([string]$Uri)
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            return Invoke-RestMethod -Uri $Uri -Headers $headers
        } catch {
            $code = 0
            try { $code = [int]$_.Exception.Response.StatusCode } catch {}
            $retryable = $code -eq 0 -or $code -eq 429 -or $code -ge 500
            if (-not $retryable -or $attempt -eq 3) { throw }
            Start-Sleep -Milliseconds (600 * $attempt)
        }
    }
}

# 文件缓存：命中且未过期则返回缓存对象，否则 $null
# 注意：entries 统一用普通 hashtable（indexer 访问，避免键含 "/" 时被当作点分属性路径）
$cacheDir = Join-Path $env:TEMP 'repo-usage-scan'
$cacheFile = Join-Path $cacheDir 'cache.json'
$cacheTtlSec = 600
function Read-Cache {
    param([string]$Key)
    if (-not (Test-Path $cacheFile)) { return $null }
    try {
        $cache = Get-Content -Raw -Encoding UTF8 $cacheFile | ConvertFrom-Json
        $entries = @{}
        foreach ($p in $cache.entries.PSObject.Properties) { $entries[$p.Name] = $p.Value }
        if (-not $entries.ContainsKey($Key)) { return $null }
        $e = $entries[$Key]
        if (((Get-Date) - (Get-Date $e.stamp)).TotalSeconds -gt $cacheTtlSec) { return $null }
        return $e
    } catch { return $null }
}
function Write-Cache {
    param([string]$Key, $Value)
    if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Force $cacheDir | Out-Null }
    $entries = @{}
    if (Test-Path $cacheFile) {
        try {
            $old = Get-Content -Raw -Encoding UTF8 $cacheFile | ConvertFrom-Json
            foreach ($p in $old.entries.PSObject.Properties) { $entries[$p.Name] = $p.Value }
        } catch {}
    }
    $entries[$Key] = $Value
    @{ entries = $entries } | ConvertTo-Json -Depth 6 | Set-Content -Path $cacheFile -Encoding UTF8
}

# ---- 取数据：优先缓存 ----
$cached = Read-Cache -Key $Repo
if ($cached) {
    $meta = $cached.meta
    $readme = $cached.readme
    $tree = $cached.tree
    $signals = $cached.signals
} else {
    try {
        $meta = Invoke-GhrRest -Uri "https://api.github.com/repos/$Repo"
    } catch {
        Write-Error "获取仓库信息失败: $($_.Exception.Message)"
        exit 1
    }
    # README 走 raw CDN，不受 API 限速
    $readme = $null
    foreach ($f in @('README.md', 'README.markdown', 'README.rst', 'readme.md', 'README')) {
        try {
            $readme = Invoke-GhrRest -Uri "https://raw.githubusercontent.com/$Repo/$($meta.default_branch)/$f"
            break
        } catch {}
    }
    # 顶层文件树：用 git trees API（返回对象含 tree 数组，规避 PS5.1 对纯数组 JSON 的包裹问题；不带 recursive 参数即只返回顶层）
    $tree = @()
    try {
        $g = Invoke-GhrRest -Uri "https://api.github.com/repos/$Repo/git/trees/$($meta.default_branch)"
        foreach ($e in @($g.tree)) { $tree += $e }
    } catch { $tree = @() }
    # 类型信号：检测能反映项目类型的文件
    $signalNames = @(
        'package.json', 'pyproject.toml', 'requirements.txt', 'setup.py', 'Pipfile',
        'go.mod', 'Cargo.toml', 'pom.xml', 'build.gradle', 'Dockerfile',
        'manifest.json', 'SKILL.md', 'plugin.json', 'app.json', 'composer.json', 'Gemfile',
        'sfdx-project.json', 'package-lock.json', 'yarn.lock'
    )
    $signals = @()
    foreach ($item in $tree) {
        if ($signalNames -contains $item.path) { $signals += $item.path }
        elseif ($item.path -match '\.(apex|cls)$') { $signals += $item.path }
    }
    Write-Cache -Key $Repo -Value @{ meta = $meta; readme = $readme; tree = $tree; signals = $signals; stamp = (Get-Date -Format o) }
}

# ---- 输出 ----
Write-Host "仓库: $($meta.full_name)" -ForegroundColor Cyan
if ($meta.description) { Write-Host "描述: $($meta.description)" }
Write-Host "语言: $($meta.language) | Stars: $($meta.stargazers_count) | Forks: $($meta.forks_count)"
Write-Host "创建: $($meta.created_at.Substring(0,10)) | 最近推送: $($meta.pushed_at.Substring(0,10)) | 默认分支: $($meta.default_branch)"

Write-Host ""
Write-Host "=== 文件树（顶层） ===" -ForegroundColor Green
$dirs = $tree | Where-Object { $_.type -eq 'tree' } | Select-Object -ExpandProperty path
$files = $tree | Where-Object { $_.type -eq 'blob' } | Select-Object -ExpandProperty path
if ($dirs) { Write-Host ("目录: " + ($dirs -join ', ')) }
if ($files) { Write-Host ("文件: " + ($files -join ', ')) }
if (-not $dirs -and -not $files) { Write-Host "(无法获取文件树)" }

if ($signals) {
    Write-Host ""
    Write-Host "=== 类型信号 ===" -ForegroundColor Green
    Write-Host ("检测到: " + ($signals -join ', '))
}

if ($readme) {
    Write-Host ""
    Write-Host "--- README ---" -ForegroundColor Green
    Write-Host $readme
} else {
    Write-Host ""
    Write-Host "(未找到 README)"
}




