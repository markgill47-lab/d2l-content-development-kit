<#
    Builds d2l-content-development-kit.zip from D2L_Code/ — the artifact the
    published site links to and the one faculty actually download.

    This exists because the zip was assembled by hand and drifted. On
    2026-08-12 the shipped zip was found carrying a deployer skill with no
    preflight section at all: the source had been fixed twice over and the
    artifact had not, so the fixes reached nobody. Hand-assembly cannot be
    trusted to notice that; a script can.

    The script therefore does two jobs, and the second matters more:

      1. Build the zip from source.
      2. Prove the zip matches source, and say exactly what changed.

    -Check builds nothing and just reports whether the shipped zip is stale.
    Cheap enough to run before any release, or from CI.

    Usage:
        .\build-kit-zip.ps1 -Check      # is the shipped zip current?
        .\build-kit-zip.ps1             # rebuild it
#>

[CmdletBinding()]
param(
    [string]$Out = "d2l-content-development-kit.zip",
    [switch]$Check,
    [switch]$AllowFailingTests
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root    = Split-Path -Parent $MyInvocation.MyCommand.Path      # D2L_Code
$repo    = Split-Path -Parent $root
$outPath = Join-Path $repo $Out
$prefix  = (Split-Path -Leaf $root)                             # "D2L_Code"

# Kept out of the public build on purpose:
#   probes/      the tenant evidence base - the institution's to disclose
#   dist/        build output, regenerate it
#   *.local.md   working notes naming a real tenant, course or ou
#   Pilot_Response.md  an internal evaluation of a pilot report, not kit
#                      material. Stays in the repo; does not ship.
$excluded = @(
    '^probes[\\/]',
    '^dist[\\/]',
    '[\\/]dist[\\/]',
    '^node_modules[\\/]', '[\\/]node_modules[\\/]',
    '\.local\.md$',
    '^docs[\\/]Pilot_Response\.md$'
)

# Text is compared and packaged with LF endings, always.
#
# Without this the comparison is worthless. Git checks these files out as CRLF
# on Windows while the zip stores LF, so a raw byte hash reports every single
# file as changed - measured, 40 of 40, including files nobody had touched in
# months. A drift report that always cries wolf is not a check, it is noise,
# which is the failure mode this whole script exists to prevent.
#
# Normalising on write also makes the artifact identical from either
# development machine, regardless of core.autocrlf.
$textExt = @('.md', '.js', '.json', '.html', '.htm', '.css', '.ps1', '.py', '.xml', '.txt', '.csv', '.svg')

function Test-IsText([string]$name) {
    return $textExt -contains ([System.IO.Path]::GetExtension($name).ToLower())
}

function ConvertTo-Lf([byte[]]$bytes) {
    $out = New-Object System.Collections.Generic.List[byte]
    for ($i = 0; $i -lt $bytes.Length; $i++) {
        if ($bytes[$i] -eq 13 -and ($i + 1) -lt $bytes.Length -and $bytes[$i + 1] -eq 10) { continue }
        $out.Add($bytes[$i])
    }
    # Assign into a typed local and return that. Returning $out.ToArray()
    # directly lets PowerShell unroll it to Object[], which makes ComputeHash's
    # overload ambiguous; wrapping it with a leading comma then confuses the
    # [byte[]] cast at the call site. A typed local avoids both.
    [byte[]]$result = $out.ToArray()
    return $result
}

function Get-ContentHash([byte[]]$bytes, [string]$name) {
    [byte[]]$b = $bytes
    if (Test-IsText $name) { [byte[]]$b = ConvertTo-Lf $bytes }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($b)) -replace '-', '') }
    finally { $sha.Dispose() }
}

function Get-SourceFiles {
    Get-ChildItem -LiteralPath $root -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($root.Length + 1)
        $skip = $false
        foreach ($p in $excluded) { if ($rel -match $p) { $skip = $true; break } }
        if (-not $skip) {
            $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
            [pscustomobject]@{
                Rel   = $rel -replace '\\', '/'
                Entry = "$prefix/" + ($rel -replace '\\', '/')
                Full  = $_.FullName
                Hash  = Get-ContentHash $bytes $_.Name
            }
        }
    }
}

function Get-ZipEntries([string]$zipPath) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $zipPath)) { return $map }
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        foreach ($e in $zip.Entries) {
            if ($e.FullName.EndsWith('/')) { continue }
            $s  = $e.Open()
            $ms = New-Object System.IO.MemoryStream
            $s.CopyTo($ms); $s.Close()
            $map[$e.FullName] = Get-ContentHash $ms.ToArray() $e.Name
            $ms.Dispose()
        }
    } finally { $zip.Dispose() }
    return $map
}

function Compare-Against([hashtable]$shipped, $sourceFiles) {
    $srcMap = @{}
    foreach ($f in $sourceFiles) { $srcMap[$f.Entry] = $f.Hash }

    $added   = @($srcMap.Keys    | Where-Object { -not $shipped.ContainsKey($_) } | Sort-Object)
    $removed = @($shipped.Keys   | Where-Object { -not $srcMap.ContainsKey($_) }  | Sort-Object)
    $changed = @($srcMap.Keys    | Where-Object { $shipped.ContainsKey($_) -and $shipped[$_] -ne $srcMap[$_] } | Sort-Object)

    [pscustomobject]@{ Added = $added; Removed = $removed; Changed = $changed }
}

$source = @(Get-SourceFiles)
if ($source.Count -eq 0) { throw "No source files found under $root" }

# ------------------------------------------------------------------ check ----

$shipped = Get-ZipEntries $outPath
$diff    = Compare-Against $shipped $source
$drift   = $diff.Added.Count + $diff.Removed.Count + $diff.Changed.Count

if ($Check) {
    Write-Host ""
    Write-Host "Shipped artifact: $outPath"
    if (-not (Test-Path -LiteralPath $outPath)) {
        Write-Host "  MISSING - nothing has been built yet." -ForegroundColor Red
        exit 1
    }
    if ($drift -eq 0) {
        Write-Host "  CURRENT - every file matches source ($($source.Count) files)." -ForegroundColor Green
        Write-Host ""
        exit 0
    }
    Write-Host "  STALE - $drift file(s) differ from source." -ForegroundColor Red
    foreach ($f in $diff.Changed) { Write-Host "    changed  $f" -ForegroundColor Yellow }
    foreach ($f in $diff.Added)   { Write-Host "    missing  $f  (in source, not in the zip)" -ForegroundColor Yellow }
    foreach ($f in $diff.Removed) { Write-Host "    stale    $f  (in the zip, not in source)" -ForegroundColor Yellow }
    Write-Host ""
    Write-Host "  Anyone downloading the kit right now gets the older version." -ForegroundColor Red
    Write-Host "  Rebuild with: .\build-kit-zip.ps1" -ForegroundColor Cyan
    Write-Host ""
    exit 1
}

# ------------------------------------------------------------------ gate ----

# Ship nothing that fails its own tests. The kit's whole argument is that a
# silent failure is worse than a loud one; shipping a red suite is exactly that.
$suites = @(
    @{ Name = 'routing.test.js';  Path = Join-Path $root 'builds\cdk\routing.test.js' },
    @{ Name = 'emulator.test.js'; Path = Join-Path $root 'harness\emulator.test.js' },
    @{ Name = 'lint.test.js';     Path = Join-Path $root 'harness\lint\lint.test.js' }
)

$failed = @()
foreach ($s in $suites) {
    if (-not (Test-Path -LiteralPath $s.Path)) { $failed += "$($s.Name) (missing)"; continue }
    & node $s.Path *> $null
    if ($LASTEXITCODE -ne 0) { $failed += $s.Name } else { Write-Host "  PASS  $($s.Name)" -ForegroundColor Green }
}

if ($failed.Count -gt 0) {
    foreach ($f in $failed) { Write-Host "  FAIL  $f" -ForegroundColor Red }
    if (-not $AllowFailingTests) {
        Write-Host ""
        Write-Host "Refusing to build: the kit does not pass its own tests." -ForegroundColor Red
        Write-Host "Fix them, or re-run with -AllowFailingTests if you know why" -ForegroundColor Cyan
        Write-Host "you are shipping anyway. That flag is loud on purpose." -ForegroundColor Cyan
        Write-Host ""
        exit 1
    }
    Write-Host ""
    Write-Host "SHIPPING WITH FAILING TESTS (-AllowFailingTests): $($failed -join ', ')" -ForegroundColor Yellow
}

# ----------------------------------------------------------------- build ----

# Build to a temporary file and only replace the published artifact once it has
# been verified. Learned immediately: an early version wrote straight to the
# real zip and then threw during verification, destroying the shipped artifact
# to produce a broken one. Nothing should be able to leave the repo worse off
# than it started.
$tmpZip = "$outPath.building"
if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force }

# Entries are written by hand rather than with Compress-Archive, which on
# Windows PowerShell 5.1 writes BACKSLASH separators into the entry names.
# Zip entry names are forward-slash by specification, and the existing shipped
# artifact uses them; a backslash zip reads as an entirely different file list.
try {
    $fs = [System.IO.File]::Open($tmpZip, [System.IO.FileMode]::Create)
    try {
        $archive = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($f in $source) {
                $entry = $archive.CreateEntry($f.Entry, [System.IO.Compression.CompressionLevel]::Optimal)
                [byte[]]$bytes = [System.IO.File]::ReadAllBytes($f.Full)
                if (Test-IsText $f.Full) { [byte[]]$bytes = ConvertTo-Lf $bytes }
                $es = $entry.Open()
                try { $es.Write($bytes, 0, $bytes.Length) } finally { $es.Dispose() }
            }
        } finally { $archive.Dispose() }
    } finally { $fs.Dispose() }

    # --------------------------------------------------- prove it took ----

    # Read the artifact back rather than trusting the build. Everything else in
    # this project asserts after writing; a release is not exempt.
    $after      = Get-ZipEntries $tmpZip
    $afterDiff  = Compare-Against $after $source
    $afterDrift = $afterDiff.Added.Count + $afterDiff.Removed.Count + $afterDiff.Changed.Count
    if ($afterDrift -ne 0) {
        throw "Built zip does not match source ($afterDrift discrepancies). The published artifact has been left untouched."
    }

    Move-Item -LiteralPath $tmpZip -Destination $outPath -Force
} finally {
    if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
}

$zip = Get-Item -LiteralPath $outPath
Write-Host ""
Write-Host "Built: $($zip.FullName)"
Write-Host "Size:  $([math]::Round($zip.Length / 1KB, 1)) KB"
Write-Host "Files: $($source.Count), all verified byte-identical to source"

if ($drift -gt 0) {
    Write-Host ""
    Write-Host "Changed from the previously shipped zip:" -ForegroundColor White
    foreach ($f in $diff.Changed) { Write-Host "  updated  $f" }
    foreach ($f in $diff.Added)   { Write-Host "  added    $f" }
    foreach ($f in $diff.Removed) { Write-Host "  dropped  $f" }
} else {
    Write-Host ""
    Write-Host "No change from the previously shipped zip."
}

Write-Host ""
Write-Host "This zip is linked from the published site and from 03 Install the" -ForegroundColor DarkGray
Write-Host "Skills.html. Deployed copies do NOT update themselves - re-upload it" -ForegroundColor DarkGray
Write-Host "to any course shell already carrying an older one." -ForegroundColor DarkGray
Write-Host ""
