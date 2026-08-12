<#
    Packages the built topics and their downloads into an IMS Content Package
    that a faculty member can import themselves:

        Course Admin -> Import / Export / Copy Components -> Import Components

    This is the ALTERNATIVE to the browser-driven route in the
    d2l-activity-deployer skill. Nothing here needs a file server, a browser,
    page JavaScript, a signed-in extension, or a local-network permission. It is
    what you hand someone when you do not want them anywhere near any of that.

    Two things that break this kind of package, both borrowed the hard way from
    build-scorm.ps1 and the deployer skill:

      - imsmanifest.xml must sit at the ROOT of the zip. Compress-Archive on a
        *folder path* nests everything one level down. Passing "folder\*" is
        what keeps the manifest at the root.
      - The topic title comes from the manifest <title>, NOT the file name. That
        is a real advantage over the drop-zone route: no rename is ever needed,
        and renaming a live topic is the one thing that silently destroys a page.

    Usage:
        .\build-course-package.ps1
        .\build-course-package.ps1 -Topics builds\cdk -Out dist\cdk-course.zip
#>

[CmdletBinding()]
param(
    [string]$Topics    = "builds\cdk",
    [string]$Assets    = "..",
    [string]$UnitTitle = "D2L Content Development Kit",
    [string]$Out       = "dist\d2l-content-development-kit-course-package.zip",
    [switch]$SkipLint
)

$ErrorActionPreference = "Stop"

$root       = Split-Path -Parent $MyInvocation.MyCommand.Path
$topicsPath = Join-Path $root $Topics
$assetsPath = Join-Path $root $Assets
$outPath    = Join-Path $root $Out

if (-not (Test-Path -LiteralPath $topicsPath -PathType Container)) {
    throw "Topics folder not found: $topicsPath"
}

# ---------------------------------------------------------------- topics ----

# Sorted by name, which puts 01..05 first and Resources last. The order here is
# the order students see, so it is worth being explicit rather than incidental.
$topicFiles = @(Get-ChildItem -LiteralPath $topicsPath -Filter *.html -File | Sort-Object Name)
if ($topicFiles.Count -eq 0) {
    throw "No .html topics in $topicsPath"
}

# ---------------------------------------------------------------- assets ----

# Which downloads does each page actually link to? Scan for it rather than
# hardcoding: a page that grows a new download should not silently ship without
# it, which is exactly the missing-asset failure the lint gate exists to catch.
$assetsByTopic = @{}
$allAssets     = New-Object System.Collections.Generic.HashSet[string]

foreach ($t in $topicFiles) {
    $text  = Get-Content -LiteralPath $t.FullName -Raw
    $names = [regex]::Matches($text, '[A-Za-z0-9._-]+\.zip') |
             ForEach-Object { $_.Value } |
             Sort-Object -Unique
    $assetsByTopic[$t.Name] = @($names)
    foreach ($n in $names) { [void]$allAssets.Add($n) }
}

# Every referenced download has to be findable, or the package ships with dead
# links that only surface after a faculty member has already imported it.
$assetFiles = @{}
$missing    = @()
foreach ($name in $allAssets) {
    $candidate = Join-Path $assetsPath $name
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        $assetFiles[$name] = (Resolve-Path -LiteralPath $candidate).Path
    } else {
        $missing += $name
    }
}
if ($missing.Count -gt 0) {
    throw "Topics link to downloads that were not found under '$assetsPath': $($missing -join ', ')`nStage them beside the pages - do not remove the links."
}

# ----------------------------------------------------------------- stage ----

$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("cdk-package-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $stage -Force | Out-Null

try {
    foreach ($t in $topicFiles) { Copy-Item -LiteralPath $t.FullName -Destination $stage }
    foreach ($kv in $assetFiles.GetEnumerator()) { Copy-Item -LiteralPath $kv.Value -Destination $stage }

    # ------------------------------------------------------------- lint ----

    # Same gate the browser route runs. The failures it catches are behaviours
    # measured breaking on the tenant, and they break just as silently when the
    # page arrives by import instead of by upload.
    if (-not $SkipLint) {
        $lint = Join-Path $root "harness\lint\lint.js"
        if (-not (Test-Path -LiteralPath $lint)) {
            throw "lint.js not found at $lint. Re-run with -SkipLint only if you know why it is missing."
        }
        $lintOut = & node $lint $stage --avenue topic 2>&1
        if ($LASTEXITCODE -ne 0) {
            $lintOut | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkGray }
            throw "Lint gate failed. Fix the errors above; every one of them fails silently once deployed."
        }
    }

    # --------------------------------------------------------- manifest ----

    function Escape-Xml([string]$s) {
        return $s -replace '&', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;' -replace '"', '&quot;'
    }

    # Manifest hrefs are URIs, so a space is %20 even though the file on disk
    # keeps its space. Encoding only the characters that actually appear here
    # avoids mangling the path separators that EscapeUriString would leave alone
    # but that a blanket encoder would not.
    function To-Href([string]$name) {
        return ($name -replace '%', '%25' -replace ' ', '%20' -replace '#', '%23' -replace '\?', '%3F' -replace '&', '%26')
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
    [void]$sb.AppendLine('<manifest identifier="CDK-MANIFEST" xmlns="http://www.imsglobal.org/xsd/imscp_v1p1" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="http://www.imsglobal.org/xsd/imscp_v1p1 imscp_v1p1.xsd">')
    [void]$sb.AppendLine('  <metadata>')
    [void]$sb.AppendLine('    <schema>IMS Content</schema>')
    [void]$sb.AppendLine('    <schemaversion>1.1.3</schemaversion>')
    [void]$sb.AppendLine('  </metadata>')
    [void]$sb.AppendLine('  <organizations default="ORG-1">')
    [void]$sb.AppendLine('    <organization identifier="ORG-1" structure="rooted-hierarchy">')
    [void]$sb.AppendLine("      <title>$(Escape-Xml $UnitTitle)</title>")
    [void]$sb.AppendLine('      <item identifier="ITEM-UNIT">')
    [void]$sb.AppendLine("        <title>$(Escape-Xml $UnitTitle)</title>")

    $i = 0
    foreach ($t in $topicFiles) {
        $i++
        # The title students see. Taken from the file's base name, which is
        # already the final title by the time anything is built.
        [void]$sb.AppendLine("        <item identifier=`"ITEM-$i`" identifierref=`"RES-$i`"><title>$(Escape-Xml $t.BaseName)</title></item>")
    }

    [void]$sb.AppendLine('      </item>')
    [void]$sb.AppendLine('    </organization>')
    [void]$sb.AppendLine('  </organizations>')
    [void]$sb.AppendLine('  <resources>')

    $i = 0
    $declared = New-Object System.Collections.Generic.List[string]
    foreach ($t in $topicFiles) {
        $i++
        $href = To-Href $t.Name
        [void]$sb.AppendLine("    <resource identifier=`"RES-$i`" type=`"webcontent`" href=`"$href`">")
        [void]$sb.AppendLine("      <file href=`"$href`"/>")
        $declared.Add($t.Name)

        # Carry each download inside the resource of the page that links it.
        # Declaring it here rather than as a standalone resource keeps it
        # reachable from the organization, so importers that only extract
        # referenced resources still bring the file across - and it never
        # becomes a topic of its own, which is what a loose resource risks.
        foreach ($a in $assetsByTopic[$t.Name]) {
            [void]$sb.AppendLine("      <file href=`"$(To-Href $a)`"/>")
            $declared.Add($a)
        }
        [void]$sb.AppendLine('    </resource>')
    }

    [void]$sb.AppendLine('  </resources>')
    [void]$sb.AppendLine('</manifest>')

    $manifestPath = Join-Path $stage "imsmanifest.xml"
    [System.IO.File]::WriteAllText($manifestPath, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))

    # ------------------------------------------------------- validation ----

    # Parses, and every file it declares exists. Same assertion build-scorm.ps1
    # makes, for the same reason: the import error D2L gives is unhelpful.
    [xml]$xml = Get-Content -LiteralPath $manifestPath -Raw
    $declaredHrefs = $xml.GetElementsByTagName("file") | ForEach-Object { $_.GetAttribute("href") }
    $decoded = $declaredHrefs | ForEach-Object { [uri]::UnescapeDataString($_) }
    $absent  = $decoded | Where-Object { -not (Test-Path -LiteralPath (Join-Path $stage $_)) }
    if ($absent) {
        throw "Manifest declares files that are not in the package: $($absent -join ', ')"
    }

    $itemCount = ($xml.GetElementsByTagName("item") | Measure-Object).Count
    if ($itemCount -ne ($topicFiles.Count + 1)) {
        throw "Manifest has $itemCount items; expected $($topicFiles.Count + 1) (one unit plus one per topic)."
    }

    # ------------------------------------------------------------- zip ----

    $outDir = Split-Path -Parent $outPath
    if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    }
    if (Test-Path -LiteralPath $outPath) { Remove-Item -LiteralPath $outPath -Force }

    # The trailing \* is load-bearing: it puts the manifest at the zip root.
    Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $outPath -CompressionLevel Optimal

} finally {
    Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
}

$zip = Get-Item -LiteralPath $outPath
Write-Host ""
Write-Host "Built: $($zip.FullName)"
Write-Host "Size:  $([math]::Round($zip.Length / 1KB, 1)) KB"
Write-Host "Unit:  $UnitTitle"
Write-Host "Topics ($($topicFiles.Count)), in the order students see them:"
foreach ($t in $topicFiles) {
    $linked = $assetsByTopic[$t.Name]
    $note = if ($linked.Count -gt 0) { "  (carries: $($linked -join ', '))" } else { "" }
    Write-Host "  - $($t.BaseName)$note"
}
Write-Host ""
Write-Host "Give the recipient exactly this:"
Write-Host "  Course Admin -> Import / Export / Copy Components -> Import Components"
Write-Host "  -> Start, choose this zip, and accept the defaults."
Write-Host ""
Write-Host "No file server, no browser automation, no permissions to grant." -ForegroundColor DarkGray
Write-Host ""
