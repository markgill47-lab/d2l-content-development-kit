<#
.SYNOPSIS
  Local half of the deploy preflight (see skills/d2l-activity-deployer).

.DESCRIPTION
  Checks everything about a deployment that can be checked from this machine,
  before anything is created in the D2L course. Prints a plain-language fix for
  each failure, because the person reading the output is usually faculty.

  This script CANNOT check the capability probe. That one only exists inside the
  browser session, and it is the check most likely to fail. See step 1 of the
  skill.

.PARAMETER Stage
  Folder holding the files to deploy: the .html topics and every asset they
  link to, laid out the way the D2L content root will be laid out.

.PARAMETER Avenue
  Lint avenue. 'topic' for HTML content topics, which is the usual case.

.PARAMETER SkipServer
  Skip the CORS server check. Use when deploying by the manual fallback, where
  the browser never fetches files from this machine.

.EXAMPLE
  pwsh harness/preflight.ps1 -Stage ..\staging
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Stage,
    [string]$Avenue = 'topic',
    [switch]$SkipServer
)

$ErrorActionPreference = 'Stop'
$harness = Split-Path -Parent $MyInvocation.MyCommand.Path

$script:Failures = 0
$script:Warnings = 0

function Test-Step {
    param(
        [string]$Name,
        [scriptblock]$Check,
        [string]$Fix,
        [switch]$Advisory
    )
    try {
        $result = & $Check
    } catch {
        $result = @{ ok = $false; detail = $_.Exception.Message }
    }

    $ok = [bool]$result.ok
    $detail = [string]$result.detail

    if ($ok) {
        Write-Host "  PASS  " -ForegroundColor Green -NoNewline
        Write-Host "$Name" -NoNewline
        if ($detail) { Write-Host "  $detail" -ForegroundColor DarkGray } else { Write-Host "" }
        return
    }

    if ($Advisory) {
        $script:Warnings++
        Write-Host "  WARN  " -ForegroundColor Yellow -NoNewline
    } else {
        $script:Failures++
        Write-Host "  FAIL  " -ForegroundColor Red -NoNewline
    }
    Write-Host "$Name"
    if ($detail) { Write-Host "        $detail" -ForegroundColor DarkGray }
    if ($Fix) {
        foreach ($line in $Fix -split "`n") {
            Write-Host "        -> $line" -ForegroundColor Cyan
        }
    }
}

Write-Host ""
Write-Host "D2L deploy preflight (local half)" -ForegroundColor White
Write-Host "stage: $Stage"
Write-Host ""

# --- tooling ------------------------------------------------------------

Test-Step -Name "node is available" -Check {
    $cmd = Get-Command node -ErrorAction SilentlyContinue
    if ($cmd) { @{ ok = $true; detail = (& node --version) } }
    else { @{ ok = $false } }
} -Fix "Install Node.js from https://nodejs.org, then reopen the terminal.
The lint gate below runs on it, and the gate is not optional."

Test-Step -Name "python is available" -Check {
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd) { @{ ok = $true; detail = (& python --version 2>&1) } }
    else { @{ ok = $false } }
} -Advisory:$SkipServer -Fix "Install Python from https://python.org.
Only needed for the automated upload route, which serves files to the
browser from this machine. The manual fallback does not use it."

# --- the staging folder -------------------------------------------------

Test-Step -Name "staging folder exists" -Check {
    if (Test-Path -LiteralPath $Stage -PathType Container) {
        @{ ok = $true; detail = (Resolve-Path -LiteralPath $Stage).Path }
    } else {
        @{ ok = $false; detail = "not found: $Stage" }
    }
} -Fix "Point -Stage at the folder holding the files you want deployed."

if ($script:Failures -gt 0) {
    Write-Host ""
    Write-Host "Stopped: fix the above before going further." -ForegroundColor Red
    Write-Host ""
    exit 1
}

$stagePath = (Resolve-Path -LiteralPath $Stage).Path
$htmlFiles = @(Get-ChildItem -LiteralPath $stagePath -Filter *.html -File)

Test-Step -Name "staging folder holds .html topics" -Check {
    if ($htmlFiles.Count -gt 0) {
        @{ ok = $true; detail = "$($htmlFiles.Count) file(s)" }
    } else {
        @{ ok = $false; detail = "no .html files in $stagePath" }
    }
} -Fix "Copy the built pages into the staging folder."

# The file name becomes the topic title, permanently. Renaming afterwards
# silently corrupts the page, so the name is worth checking while it is free.
Test-Step -Name "topic file names look like titles, not slugs" -Check {
    $slugged = @($htmlFiles | Where-Object { $_.BaseName -match '-' -and $_.BaseName -notmatch '\s' })
    if ($slugged.Count -eq 0) {
        @{ ok = $true }
    } else {
        @{ ok = $false; detail = ($slugged | ForEach-Object { $_.Name }) -join ', ' }
    }
} -Advisory -Fix "These look like web slugs. The file name becomes the topic title students
see, and renaming a live topic destroys the page, so fix the names now.
If this is a published-site build, deploy the source pages instead."

Test-Step -Name "no duplicate-suffixed files from an earlier failed upload" -Check {
    $dupes = @(Get-ChildItem -LiteralPath $stagePath -File | Where-Object { $_.Name -match '\(\d+\)\.' })
    if ($dupes.Count -eq 0) { @{ ok = $true } }
    else { @{ ok = $false; detail = ($dupes | ForEach-Object { $_.Name }) -join ', ' } }
} -Fix "Delete these. A 'name(1).html' is what D2L leaves behind when a replace
was silently declined, and staging one guarantees confusion later."

# --- the gate -----------------------------------------------------------

Test-Step -Name "lint gate passes" -Check {
    $lint = Join-Path $harness 'lint\lint.js'
    if (-not (Test-Path -LiteralPath $lint)) {
        return @{ ok = $false; detail = "lint.js not found at $lint" }
    }
    $out = & node $lint $stagePath --avenue $Avenue 2>&1
    $code = $LASTEXITCODE
    $script:LintOutput = $out
    if ($code -eq 0) {
        @{ ok = $true; detail = "avenue: $Avenue" }
    } else {
        # Topic file names contain spaces, so match on the ':<line>' suffix
        # rather than assuming the name is one token.
        $errLines = @($out | Where-Object { $_ -match '^\s*ERROR' -or $_ -match '\.(html|js|css|zip):\d+' })
        @{ ok = $false; detail = ($errLines -join "`n        ") }
    }
} -Fix "Fix the errors above. They are behaviours measured breaking on the
tenant, and every one of them fails silently once deployed.
Missing-asset errors usually mean a download the pages link to is not
staged beside them - stage it, do not delete the link."

# --- the file server ----------------------------------------------------

if (-not $SkipServer) {
    Test-Step -Name "CORS file server responding on 127.0.0.1:8757" -Check {
        try {
            $r = Invoke-WebRequest -Uri 'http://127.0.0.1:8757/' -UseBasicParsing -TimeoutSec 4
            @{ ok = ($r.StatusCode -eq 200); detail = "HTTP $($r.StatusCode)" }
        } catch {
            @{ ok = $false; detail = 'no response' }
        }
    } -Fix "Start it from the staging folder, in its own terminal, and leave it running:
    cd `"$stagePath`"
    python `"$harness\..\cors_server.py`"
A plain http.server will not do: the browser fetches these files
cross-origin and needs the CORS headers this one sends."

    # The check above proves the server is up FROM THIS MACHINE, which is not
    # the question. The question is whether the browser shares this loopback.
    # Only the browser can answer it, so leave it a nonce to read back.
    $script:Nonce = [guid]::NewGuid().ToString()
    $noncePath = Join-Path $stagePath '_preflight-nonce.txt'
    Set-Content -LiteralPath $noncePath -Value $script:Nonce -Encoding utf8 -NoNewline
}

# --- verdict ------------------------------------------------------------

Write-Host ""
if ($script:Failures -gt 0) {
    Write-Host "Preflight FAILED: $($script:Failures) blocking, $($script:Warnings) advisory." -ForegroundColor Red
    Write-Host "Create nothing in the course until these pass." -ForegroundColor Red
    Write-Host ""
    exit 1
}

Write-Host "Local preflight PASS" -ForegroundColor Green -NoNewline
if ($script:Warnings -gt 0) { Write-Host " ($($script:Warnings) advisory)" -ForegroundColor Yellow } else { Write-Host "" }
Write-Host ""
Write-Host "This PASS does NOT mean you can upload." -ForegroundColor Yellow
Write-Host "Everything above was checked from this machine. The browser is the"
Write-Host "one that has to reach the file server, and it may be a different"
Write-Host "computer entirely. Two browser-side checks decide it, and both have"
Write-Host "stopped a deployment dead:"
Write-Host ""
Write-Host "  1. Is a browser signed in, and is it THIS machine?" -ForegroundColor White
if (-not $SkipServer -and $script:Nonce) {
    Write-Host "     Have the browser fetch:"
    Write-Host "       http://127.0.0.1:8757/_preflight-nonce.txt" -ForegroundColor Cyan
    Write-Host "     It must come back exactly:"
    Write-Host "       $($script:Nonce)" -ForegroundColor Cyan
    Write-Host "     No browser listed at all usually means the Chrome extension"
    Write-Host "     is installed but NOT SIGNED IN. That is the most common"
    Write-Host "     cause, and it reports no error anywhere."
} else {
    Write-Host "     Skipped with -SkipServer, so there is no nonce to check."
    Write-Host "     That is fine for the manual fallback, where the browser"
    Write-Host "     never fetches from this machine. If you intend to upload"
    Write-Host "     automatically, re-run without -SkipServer."
}
Write-Host ""
Write-Host "  2. If that fetch HANGS, it is a permission, not a bug." -ForegroundColor White
Write-Host "     Chrome gates local-network requests. Read the state with:"
Write-Host "       navigator.permissions.query({name:'local-network-access'})" -ForegroundColor Cyan
Write-Host "     If it says 'prompt', Chrome is waiting on a click no script can"
Write-Host "     make: the user must click Allow in the bubble under the address"
Write-Host "     bar. There is nothing in the console to tell you this."
Write-Host ""
Write-Host "  Then the capability probe, twice. See d2l-activity-deployer."
Write-Host ""
exit 0
