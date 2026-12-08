<#
  Build a plain-text quote index out of DSH conversation logs.

  Output is one markdown line per utterance: "- HH:mm the words", grouped under a
  "## YYYY-MM-DD" heading per day. Because it is plain text, querying it is a grep.
#>
[CmdletBinding()]
param(
    [string]$ConversationsDir = (Join-Path $HOME '.dsh/worlds/default/conversations'),
    [string]$OutFile = (Join-Path $HOME '.dsh/quote-index/quotes.md'),
    # 'user' = only what the human said. 'assistant' = only the agent. 'both' tags each line.
    [ValidateSet('user', 'assistant', 'both')]
    [string]$Role = 'user',
    [int]$MaxLength = 300,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
try {
    if ($PSVersionTable.PSEdition -eq 'Desktop') { [Console]::OutputEncoding = [Text.Encoding]::UTF8 }
} catch { }

# [System.IO.File] and Test-Path -LiteralPath resolve relative paths against the *process*
# working directory, which does not follow Set-Location. Normalize first.
function Resolve-FullPath {
    param([string]$Path)
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}

$convPath = Resolve-FullPath $ConversationsDir
$outPath = Resolve-FullPath $OutFile

if (-not (Test-Path -LiteralPath $convPath -PathType Container)) {
    Write-Error "no such directory: $convPath  (expected one YYYY-MM-DD.jsonl file per day)"
}
$files = @(Get-ChildItem -LiteralPath $convPath -Filter '*.jsonl' -File | Sort-Object Name)
if ($files.Count -eq 0) {
    Write-Error "no *.jsonl files under $convPath"
}

$outDir = Split-Path -Parent $outPath
if ($outDir -and -not (Test-Path -LiteralPath $outDir -PathType Container)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}

$sb = New-Object Text.StringBuilder
$dayCount = 0
$said = 0
$droppedDuplicate = 0
$droppedEmpty = 0
$truncated = 0

foreach ($f in $files) {
    $body = New-Object Text.StringBuilder
    $prev = $null
    foreach ($line in Get-Content -LiteralPath $f.FullName -Encoding UTF8) {
        if (-not $line.Trim()) { continue }
        try { $o = $line | ConvertFrom-Json } catch { continue }
        if ($Role -eq 'both') {
            if ($o.role -notin @('user', 'assistant')) { continue }
        } elseif ($o.role -ne $Role) { continue }

        # An attached image arrives as a JSON blob glued onto the sentence, either before
        # or after it. Keep the sentence, drop the blob. The blob nests one level
        # (originalDimensions), so the inner object has to be allowed for.
        $c = [string]$o.content
        $c = [regex]::Replace($c, '\{"type":"[a-z]+","attachment":\{(?:[^{}]|\{[^{}]*\})*\}\}', ' ')
        $c = ($c -replace "`r?`n", ' ') -replace '\s{2,}', ' '
        $c = $c.Trim()
        if (-not $c) { $droppedEmpty++; continue }

        # A repeat of the line right before it is a resend of the same turn.
        if ($c -eq $prev) { $droppedDuplicate++; continue }
        $prev = $c

        $shown = $c
        if ($MaxLength -gt 0 -and $shown.Length -gt $MaxLength) {
            $shown = $shown.Substring(0, $MaxLength) + [char]0x2026
            $truncated++
        }

        $stamp = ''
        if ($o.occurredAt) {
            try { $stamp = ([datetime]$o.occurredAt).ToLocalTime().ToString('HH:mm') } catch { }
        }
        $tag = if ($Role -eq 'both') { '[' + $o.role + '] ' } else { '' }
        [void]$body.AppendLine("- $stamp $tag$shown")
        $said++
    }
    if ($body.Length -eq 0) { continue }
    [void]$sb.AppendLine("`n## $($f.BaseName)")
    [void]$sb.Append($body.ToString())
    $dayCount++
}

$header = @(
    '# Quote index'
    "role=$Role  days=$dayCount  lines=$said  source=$convPath"
    "generated=$((Get-Date).ToString('yyyy-MM-dd HH:mm'))  local time; a line is '- HH:mm the words'"
)
[System.IO.File]::WriteAllText($outPath, (($header -join "`r`n") + "`r`n" + $sb.ToString()), (New-Object Text.UTF8Encoding($false)))

if (-not $Quiet) {
    [pscustomobject]@{
        OutFile          = $outPath
        Bytes            = (Get-Item -LiteralPath $outPath).Length
        Files            = $files.Count
        Days             = $dayCount
        Lines            = $said
        Truncated        = $truncated
        DroppedDuplicate = $droppedDuplicate
        DroppedEmpty     = $droppedEmpty
    } | Format-List
}
