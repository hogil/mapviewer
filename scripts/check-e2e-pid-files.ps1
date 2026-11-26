$ErrorActionPreference = "Stop"

function Read-ScriptAst {
    param([string]$Name)

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        (Join-Path $PSScriptRoot $Name), [ref]$tokens, [ref]$errors
    )
    if ($errors.Count -gt 0) {
        throw ($errors -join "`n")
    }
    return $ast
}

$runner = Read-ScriptAst "run-e2e-playwright.ps1"
foreach ($name in @("Stop-StaleE2EServers", "Get-E2ETrackedPidProcesses")) {
    $definition = $runner.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $false)
    . ([scriptblock]::Create($definition.Extent.Text))
}
$cleanup = Read-ScriptAst "cleanup-e2e.ps1"
$cleanupPidLoop = $cleanup.EndBlock.Statements | Where-Object {
    $_ -is [System.Management.Automation.Language.IfStatementAst] -and
    $_.Extent.Text.StartsWith('if (Test-Path $tmpRoot)')
}

function Get-ChildItem {
    param($Path, $Filter, [switch]$File, $ErrorAction)
    # Supply the vanished file first, as if it was removed after enumeration.
    $script:pidFiles
}

function Get-Process {
    param($Id, $ErrorAction)
    [pscustomobject]@{ Id = $Id }
}

function Get-CimInstance {
    param($ClassName, $Filter, $ErrorAction)
    $id = [int]($Filter -replace '^ProcessId=')
    [pscustomobject]@{ ProcessId = $id; ParentProcessId = 1; Name = "test"; CommandLine = "test" }
}

function Stop-ProcessTree { param($ProcessId) $script:stopped += $ProcessId }
function Stop-ProcessTreeSafe { param($ProcessId, $Reason) $script:stopped += $ProcessId }

$repoRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("mapviewer-pid-test-" + [guid]::NewGuid())
$tmpRoot = Join-Path $repoRoot ".codex-tmp"
$null = New-Item -Path $tmpRoot -ItemType Directory -Force
$script:pidFiles = @("vanished", "empty", "blank", "valid") | ForEach-Object {
    [System.IO.FileInfo]::new((Join-Path $tmpRoot ("e2e-server-{0}.pid" -f $_)))
}
$expectedPid = 12345
try {
    [System.IO.File]::WriteAllText($pidFiles[1].FullName, "")
    [System.IO.File]::WriteAllText($pidFiles[2].FullName, "  `r`n")
    [System.IO.File]::WriteAllText($pidFiles[3].FullName, " $expectedPid `r`n")
    $tracked = @(Get-E2ETrackedPidProcesses -PidFilters "e2e-server-*.pid")
    if ($tracked.Count -ne 1 -or $tracked[0].ProcessId -ne $expectedPid) {
        throw "Tracking failed to skip vanished and empty PID files"
    }

    $script:stopped = @()
    Stop-StaleE2EServers
    if ($stopped.Count -ne 1 -or $stopped[0] -ne $expectedPid) {
        throw "Startup cleanup failed to skip vanished and empty PID files"
    }

    [System.IO.File]::WriteAllText($pidFiles[1].FullName, "")
    [System.IO.File]::WriteAllText($pidFiles[2].FullName, "  `r`n")
    [System.IO.File]::WriteAllText($pidFiles[3].FullName, " $expectedPid `r`n")
    $script:stopped = @()
    # Each cleanup filter receives the same input from the mock. The first pass removes it.
    & ([scriptblock]::Create($cleanupPidLoop.Extent.Text))
    if ($stopped.Count -ne 1 -or $stopped[0] -ne $expectedPid) {
        throw "Shutdown cleanup failed to skip vanished and empty PID files"
    }
    Write-Host "PASS tracked, startup and shutdown PID reads skip vanished or empty PID files"
} finally {
    foreach ($pidFile in $pidFiles) {
        Remove-Item -LiteralPath $pidFile.FullName -ErrorAction SilentlyContinue
    }
    [System.IO.Directory]::Delete($tmpRoot)
    [System.IO.Directory]::Delete($repoRoot)
}
