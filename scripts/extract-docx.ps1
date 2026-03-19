param(
  [string]$DocxPath = '',
  [string]$OutputPath = '.\data\site-data.js'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Join-Chars {
  param([int[]]$Codes)
  return (-join ($Codes | ForEach-Object { [char]$_ }))
}

function Get-XmlFromZipEntry {
  param(
    [System.IO.Compression.ZipArchive]$Zip,
    [string]$EntryName
  )

  $entry = $Zip.GetEntry($EntryName)
  if (-not $entry) {
    return $null
  }

  $reader = [System.IO.StreamReader]::new($entry.Open())
  try {
    return [xml]$reader.ReadToEnd()
  }
  finally {
    $reader.Close()
  }
}

function Get-TextFromNode {
  param(
    [System.Xml.XmlNode]$Node,
    [System.Xml.XmlNamespaceManager]$Ns
  )

  if (-not $Node) {
    return ''
  }

  return (($Node.SelectNodes('.//w:t', $Ns) | ForEach-Object { $_.'#text' }) -join '').Trim()
}

if ([string]::IsNullOrWhiteSpace($DocxPath)) {
  $firstDocx = Get-ChildItem -LiteralPath . -Filter *.docx | Select-Object -First 1
  if (-not $firstDocx) {
    throw 'No .docx document found in the current directory.'
  }
  $DocxPath = $firstDocx.FullName
}

if (-not (Test-Path -LiteralPath $DocxPath)) {
  throw "Document not found: $DocxPath"
}

$abstractLabel = Join-Chars 0x6458, 0x8981, 0xFF1A
$keywordLabel = Join-Chars 0x5173, 0x952E, 0x8BCD, 0xFF1A
$conclusionTitle = Join-Chars 0x7ED3, 0x8BED
$prefaceTitle = Join-Chars 0x5BFC, 0x8A00
$pendingText = Join-Chars 0x5F85, 0x8865, 0x5145
$cnNumerals = Join-Chars 0x4E00, 0x4E8C, 0x4E09, 0x56DB, 0x4E94, 0x516D, 0x4E03, 0x516B, 0x4E5D, 0x5341
$majorHeadingPattern = '^[{0}]、' -f $cnNumerals
$minorHeadingPattern = '^（[{0}]）' -f $cnNumerals
$keywordSeparator = [string][char]0xFF1B

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $DocxPath))

try {
  $documentXml = Get-XmlFromZipEntry -Zip $zip -EntryName 'word/document.xml'
  $coreXml = Get-XmlFromZipEntry -Zip $zip -EntryName 'docProps/core.xml'

  if (-not $documentXml) {
    throw "word/document.xml not found in $DocxPath"
  }

  $ns = [System.Xml.XmlNamespaceManager]::new($documentXml.NameTable)
  $ns.AddNamespace('w', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')

  $paragraphs = @()
  foreach ($p in $documentXml.SelectNodes('//w:body/w:p', $ns)) {
    $text = Get-TextFromNode -Node $p -Ns $ns
    if ([string]::IsNullOrWhiteSpace($text)) {
      continue
    }

    $styleNode = $p.SelectSingleNode('w:pPr/w:pStyle', $ns)
    $style = ''
    if ($styleNode) {
      $style = $styleNode.GetAttribute('val', 'http://schemas.openxmlformats.org/wordprocessingml/2006/main')
    }

    $paragraphs += [pscustomobject]@{
      style = $style
      text = $text
    }
  }

  if ($paragraphs.Count -eq 0) {
    throw "No readable paragraphs were extracted from $DocxPath"
  }

  $title = $paragraphs[0].text
  $creator = ''
  if ($coreXml) {
    $creatorNode = $coreXml.SelectSingleNode("//*[local-name()='creator']")
    if ($creatorNode) {
      $creator = $creatorNode.InnerText.Trim()
    }
  }

  $abstract = ''
  $keywords = ''
  $sections = @()
  $currentSection = $null
  $sectionCounter = 0

  foreach ($item in $paragraphs[1..($paragraphs.Count - 1)]) {
    $text = $item.text

    if ($text.StartsWith($abstractLabel)) {
      $abstract = $text.Substring($abstractLabel.Length).Trim()
      continue
    }

    if ($text.StartsWith($keywordLabel)) {
      $keywords = $text.Substring($keywordLabel.Length).Trim()
      continue
    }

    $isHeading = ($text -match $majorHeadingPattern) -or ($text -match $minorHeadingPattern) -or ($text -eq $conclusionTitle)
    if ($isHeading) {
      $sectionCounter++
      $level = if (($text -match $majorHeadingPattern) -or ($text -eq $conclusionTitle)) { 2 } else { 3 }
      $slugBase = ($text -replace '[^\p{L}\p{Nd}]+', '-').Trim('-').ToLowerInvariant()
      if ([string]::IsNullOrWhiteSpace($slugBase)) {
        $slugBase = "section-$sectionCounter"
      }

      $currentSection = [ordered]@{
        id = '{0}-{1}' -f $sectionCounter.ToString('D2'), $slugBase
        title = $text
        level = $level
        paragraphs = @()
      }
      $sections += $currentSection
      continue
    }

    if (-not $currentSection) {
      $sectionCounter++
      $currentSection = [ordered]@{
        id = '{0}-preface' -f $sectionCounter.ToString('D2')
        title = $prefaceTitle
        level = 2
        paragraphs = @()
      }
      $sections += $currentSection
    }

    $currentSection.paragraphs += $text
  }

  $excerpt = if ($abstract.Length -gt 120) { $abstract.Substring(0, 120) + '...' } else { $abstract }

  $payload = [ordered]@{
    site = [ordered]@{
      title = 'XR Data Space'
      subtitle = 'Academic archive for trust data space studies'
      description = 'A polished HTML5 reading site generated from the source Word manuscript.'
      repoName = 'xr-data space'
      updatedAt = (Get-Date).ToString('yyyy-MM-dd')
    }
    article = [ordered]@{
      title = $title
      author = if ($creator) { $creator } else { $pendingText }
      affiliation = $pendingText
      journal = $pendingText
      abstract = $abstract
      excerpt = $excerpt
      keywords = ($keywords -split [regex]::Escape($keywordSeparator) | ForEach-Object { $_.Trim() } | Where-Object { $_ })
      sections = $sections
    }
  }

  $json = $payload | ConvertTo-Json -Depth 8 -Compress
  $outputDir = Split-Path -Parent $OutputPath
  if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir | Out-Null
  }

  Set-Content -LiteralPath $OutputPath -Value ("window.SITE_DATA = $json;") -Encoding UTF8
}
finally {
  $zip.Dispose()
}
