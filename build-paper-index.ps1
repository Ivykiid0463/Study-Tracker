$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$rows = @(
  Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.pdf' | ForEach-Object {
    $relative = [System.IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/')
    $name = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
    $combined = "$relative $name"
    $yearMatch = [regex]::Match($combined, '(?<!\d)(20\d{2})(?!\d)')
    $gradeMatch = [regex]::Match($combined, '(?i)grade\s*(10|11|12)')
    $paperMatch = [regex]::Match($combined, '(?i)(?:paper\s*|\bP)([12])\b')
    $type = if ($combined -match '(?i)possible answers|memo|marking guideline|marking memorandum') { 'Marking guideline' }
      elseif ($combined -match '(?i)answer\s*book') { 'Answer book' }
      elseif ($combined -match '(?i)addendum') { 'Addendum' }
      elseif ($combined -match '(?i)errata') { 'Errata' }
      else { 'Question paper' }
    $language = if ($combined -match '(?i)english\s*(?:and|&)\s*afrikaans|afrikaans\s*(?:and|&)\s*english|\bAfr\s*&\s*Eng\b|\bEng\s*&\s*Afr\b|Eng&Afr') { 'Bilingual' }
      elseif ($combined -match '(?i)afrikaans|\bAfr\b|Afrikaan') { 'Afrikaans' }
      elseif ($combined -match '(?i)english|\bEng\b') { 'English' }
      else { 'Not specified' }
    [pscustomobject]@{
      file = $relative
      name = $name
      grade = if ($gradeMatch.Success) { $gradeMatch.Groups[1].Value } elseif ($combined -match '(?i)mathematics/\d{4}') { '12' } else { '' }
      year = if ($yearMatch.Success) { $yearMatch.Groups[1].Value } else { '' }
      subject = if ($combined -match '(?i)mathematics\s*literacy') { 'Mathematical Literacy' } else { 'Mathematics' }
      paper = if ($paperMatch.Success) { "Paper $($paperMatch.Groups[1].Value)" } else { '' }
      language = $language
      type = $type
    }
  }
)
$rows = @($rows | Sort-Object -Property @{Expression='year';Descending=$true}, grade, subject, paper, language, type, name)
$json = ConvertTo-Json -InputObject $rows -Depth 4 -Compress
$output = "window.paperBankIndex = $json;`n"
$encoding = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'paper-index.js'), $output, $encoding)
Write-Output "Indexed $($rows.Count) PDF files in paper-index.js"
