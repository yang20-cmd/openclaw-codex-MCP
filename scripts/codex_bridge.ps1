# codex_bridge.ps1
# OpenClaw -> Codex 桥接脚本
# 用法: powershell -ExecutionPolicy Bypass -File codex_bridge.ps1 -Message "你的问题" [-Timeout 90] [-WorkDir "E:\codex"]
# 输出: Codex 回复文本打印到 stdout，同时写入 $OutputFile

param(
    [Parameter(Mandatory=$true)]
    [string]$Message,

    [int]$Timeout = 90,

    [string]$WorkDir = "E:\codex",

    [string]$OutputFile = "E:\codex\codex_bridge_output.txt",

    [string]$CodexPath = "C:\Users\21773\AppData\Roaming\npm\codex.cmd"
)

# ── 防回声前缀 ──
$Prefix = "[from-openclaw]"

# ── 构造带前缀的消息 ──
$TaggedMessage = "$Prefix $Message"

# ── 临时输出文件 ──
$TempOutput = [System.IO.Path]::GetTempFileName()

try {
    # ── 调用 codex exec ──
    $args = @(
        "exec",
        "--sandbox", "workspace-write",
        "--skip-git-repo-check",
        "-C", $WorkDir,
        "-o", $TempOutput,
        $TaggedMessage
    )

    $processInfo = New-Object System.Diagnostics.ProcessStartInfo
    $processInfo.FileName = $CodexPath
    $processInfo.Arguments = ($args | ForEach-Object {
        if ($_ -match '\s') { "`"$_`"" } else { $_ }
    }) -join " "
    $processInfo.RedirectStandardOutput = $true
    $processInfo.RedirectStandardError = $true
    $processInfo.UseShellExecute = $false
    $processInfo.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $processInfo
    $proc.Start() | Out-Null

    $exited = $proc.WaitForExit($Timeout * 1000)

    if (-not $exited) {
        $proc.Kill()
        Write-Error "ERROR: Codex exec timed out after $Timeout seconds"
        exit 1
    }

    $exitCode = $proc.ExitCode
    $stderr = $proc.StandardError.ReadToEnd()

    if ($exitCode -ne 0 -and $stderr) {
        Write-Error "ERROR: Codex exec failed (exit=$exitCode): $stderr"
        exit 1
    }

    # ── 读取输出文件 ──
    if (Test-Path $TempOutput) {
        $content = Get-Content $TempOutput -Raw -ErrorAction SilentlyContinue
        if ($content) {
            # 写入持久输出文件
            $content | Out-File -FilePath $OutputFile -Encoding UTF8 -NoNewline
            # 打印到 stdout
            Write-Output $content
        } else {
            Write-Error "ERROR: Codex produced no output"
            exit 1
        }
    } else {
        Write-Error "ERROR: Output file not found"
        exit 1
    }

} catch {
    Write-Error "ERROR: $($_.Exception.Message)"
    exit 1
} finally {
    if (Test-Path $TempOutput) {
        Remove-Item $TempOutput -Force -ErrorAction SilentlyContinue
    }
}
