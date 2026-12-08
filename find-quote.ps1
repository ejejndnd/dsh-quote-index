<#
  Query the quote index built by build-quote-index.ps1.

  Substring match, not a tokenizer: Chinese has no word boundaries, so any term
  that appears literally in the sentence is found. Reports day + original line.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string[]]$Word,
    [string]$IndexFile = (Join-Path $HOME '.dsh/quote-index/quotes.md'),
    [string]$Since,
    [string]$Until,
    # Show this many hits; 0 means all.
    [int]$Max = 3,
    [switch]$Count
)

$ErrorActionPreference = 'Stop'
try {
    if ($PSVersionTable.PSEdition -eq 'Desktop') { [Console]::OutputEncoding = [Text.Encoding]::UTF8 }
} catch { }

# Test-Path -LiteralPath and Get-Content -LiteralPath resolve relative paths against the
# *process* working directory, which does not follow Set-Location. Normalize first.
$indexPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($IndexFile)

if (-not (Test-Path -LiteralPath $indexPath -PathType Leaf)) {
    Write-Error "no index at $indexPath  -- run build-quote-index.ps1 first"
}
if ($Since -and $Since -notmatch '^\d{4}-\d{2}-\d{2}$') { Write-Error "-Since wants YYYY-MM-DD" }
if ($Until -and $Until -notmatch '^\d{4}-\d{2}-\d{2}$') { Write-Error "-Until wants YYYY-MM-DD" }

$day = ''
$hits = New-Object Collections.Generic.List[object]
$ordinal = 0
$cmp = [StringComparer]::Ordinal
foreach ($l in Get-Content -LiteralPath $indexPath -Encoding UTF8) {
    if ($l -match '^## (\S+)') { $day = $Matches[1]; continue }
    if ($l -notmatch '^- ') { continue }
    $ordinal++
    if ($Since -and $cmp.Compare($day, $Since) -lt 0) { continue }
    if ($Until -and $cmp.Compare($day, $Until) -gt 0) { continue }
    foreach ($w in $Word) {
        if ($l.IndexOf($w, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $hits.Add([pscustomobject]@{ Ordinal = $ordinal; Day = $day; Line = $l.Trim(); Matched = $w })
            break
        }
    }
}

if ($hits.Count -eq 0) {
    "no hit: $($Word -join ' / ')"
    return
}
if ($Count) {
    "hits=$($hits.Count)"
    $hits | Group-Object Matched | Sort-Object Count -Descending | ForEach-Object { "  {0,5}  {1}" -f $_.Count, $_.Name }
    return
}

"# $($hits.Count) hit(s) of $ordinal indexed lines"
$shown = 0
foreach ($h in $hits) {
    $shown++
    if ($Max -gt 0 -and $shown -gt $Max) {
        "  ... $($hits.Count - $Max) more  (-Max 0 prints all, -Count summarizes)"
        break
    }
    "{0}  {1}  #{2}" -f $h.Day, $h.Line, $h.Ordinal
}
