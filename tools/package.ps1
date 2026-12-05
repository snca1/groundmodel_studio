[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$sourceRoot = Join-Path $projectRoot 'lua'
$distRoot = Join-Path $projectRoot 'dist'
$archivePath = Join-Path $distRoot 'groundmodel_studio.zip'
$stagingPath = Join-Path $distRoot 'groundmodel_studio.zip.tmp'

$requiredEntries = @(
    'lua/ge/extensions/editor/groundmodelStudio.lua',
    'lua/ge/extensions/groundmodelStudio/model.lua',
    'lua/ge/extensions/groundmodelStudio/storage.lua',
    'lua/ge/extensions/groundmodelStudio/usage.lua',
    'lua/ge/extensions/groundmodelStudio/behavior.lua',
    'lua/ge/extensions/groundmodelStudio/graphs.lua',
    'lua/ge/extensions/groundmodelStudio/terrain.lua',
    'lua/ge/extensions/groundmodelStudio/units.lua'
)
foreach ($entry in $requiredEntries) {
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot $entry) -PathType Leaf)) {
        throw "Required source is missing: $entry"
    }
}

$sourceFiles = @(Get-ChildItem -LiteralPath $sourceRoot -Recurse -File -Filter '*.lua' | Sort-Object FullName)
if ($sourceFiles.Count -eq 0) { throw 'No Lua source files found.' }
[IO.Directory]::CreateDirectory($distRoot) | Out-Null
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$stream = [IO.File]::Open($stagingPath, [IO.FileMode]::Create, [IO.FileAccess]::ReadWrite)
try {
    $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create, $true)
    try {
        foreach ($source in $sourceFiles) {
            $relativePath = $source.FullName.Substring($projectRoot.Length + 1).Replace('\', '/')
            if (-not $relativePath.StartsWith('lua/') -or $relativePath.Contains('../')) {
                throw "Invalid source path: $relativePath"
            }
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive, $source.FullName, $relativePath, [IO.Compression.CompressionLevel]::Optimal
            ) | Out-Null
        }
    } finally {
        $archive.Dispose()
    }
} finally {
    $stream.Dispose()
}

$verifiedArchive = [IO.Compression.ZipFile]::OpenRead($stagingPath)
try {
    $entryNames = @($verifiedArchive.Entries | ForEach-Object { $_.FullName })
    if ($entryNames.Count -ne $sourceFiles.Count) { throw 'ZIP entry count does not match the source files.' }
    foreach ($requiredEntry in $requiredEntries) {
        if ($requiredEntry -cnotin $entryNames) { throw "ZIP entry is missing: $requiredEntry" }
    }
    foreach ($entry in $verifiedArchive.Entries) {
        if (-not $entry.FullName.StartsWith('lua/') -or $entry.FullName.Contains('\') -or $entry.FullName.Contains('../')) {
            throw "Invalid ZIP entry: $($entry.FullName)"
        }
        $reader = [IO.StreamReader]::new($entry.Open(), [Text.Encoding]::UTF8)
        try { $archivedSource = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $originalSource = [IO.File]::ReadAllText((Join-Path $projectRoot $entry.FullName), [Text.Encoding]::UTF8)
        if ($archivedSource -cne $originalSource) { throw "ZIP content differs from source: $($entry.FullName)" }
    }
} finally {
    $verifiedArchive.Dispose()
}

Move-Item -LiteralPath $stagingPath -Destination $archivePath -Force
$outputFile = Get-Item -LiteralPath $archivePath
Write-Output "Created $($outputFile.FullName) ($($outputFile.Length) bytes; $($sourceFiles.Count) Lua files verified)."
