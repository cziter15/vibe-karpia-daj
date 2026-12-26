$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$base = 'https://github.com/godotengine/godot-builds/releases/download/4.4.1-stable'
$work = Join-Path ([IO.Path]::GetTempPath()) ('Karpia-' + [guid]::NewGuid().ToString('N'))
$out = Join-Path $work 'Windows'
$destination = Join-Path $PSScriptRoot 'Karpia-Windows-x64.zip'
if (Test-Path -LiteralPath $destination) { throw 'Przenies poprzedni Karpia-Windows-x64.zip przed kolejnym eksportem.' }
New-Item -ItemType Directory -Path $out -Force | Out-Null
function Get-KarpiaTool([string]$name) {
    $file = Join-Path $work $name
    Write-Host "Pobieranie $name"
    Invoke-WebRequest -UseBasicParsing -Uri "$base/$name" -OutFile $file
    $digest = (Get-FileHash -LiteralPath $file -Algorithm SHA512).Hash
    if ($checks -notmatch ('(?im)^' + $digest + '\s+\*?(?:\./)?' + [regex]::Escape($name) + '\s*$')) {
        throw "Nie udalo sie zweryfikowac SHA512 dla $name"
    }
    return $file
}
try {
    $checksumFile = Join-Path $work 'SHA512-SUMS.txt'
    Invoke-WebRequest -UseBasicParsing -Uri "$base/SHA512-SUMS.txt" -OutFile $checksumFile
    $checks = Get-Content -LiteralPath $checksumFile -Raw
    $editor = Get-KarpiaTool 'Godot_v4.4.1-stable_win64.exe.zip'
    $templates = Get-KarpiaTool 'Godot_v4.4.1-stable_export_templates.tpz'
    Expand-Archive -LiteralPath $editor -DestinationPath $work
    New-Item -ItemType File -Path (Join-Path $work '_sc_') | Out-Null
    $tpl = Join-Path $work 'editor_data/export_templates/4.4.1.stable'
    New-Item -ItemType Directory -Path $tpl -Force | Out-Null
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($templates)
    try {
        foreach ($name in 'windows_release_x86_64.exe','windows_debug_x86_64.exe') {
            $entry = $archive.GetEntry("templates/$name")
            if (!$entry) { throw "Brak szablonu $name" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $tpl $entry.Name))
        }
    } finally { $archive.Dispose() }
    $godot = Join-Path $work 'Godot_v4.4.1-stable_win64_console.exe'
    $exe = Join-Path $out 'Karpia.exe'
    $pck = Join-Path $out 'Karpia.pck'
    & $godot --headless --path $PSScriptRoot --import
    if ($LASTEXITCODE -ne 0) { throw 'Blad importu projektu.' }
    & $godot --headless --path $PSScriptRoot --export-release 'Windows Desktop' $exe
    if ($LASTEXITCODE -ne 0 -or !(Test-Path $exe) -or !(Test-Path $pck)) { throw 'Blad eksportu EXE lub PCK.' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Godot-License.txt') -Destination $out
    Compress-Archive -Path "$out/*" -DestinationPath $destination
    Write-Host "Gotowe - $destination"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
