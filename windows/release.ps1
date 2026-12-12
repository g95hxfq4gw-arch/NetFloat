$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try {
    $dir = (New-Item -ItemType Directory -Force '..\dist').FullName
    & .\build.ps1
    & .\Package.ps1 -OutDir $dir
    Copy-Item NetFloat.ico portable\NetFloat.ico -Force
    Compress-Archive -Path portable\* -DestinationPath "$dir\NetFloat-PowerShell.zip" -Force
} finally { Pop-Location }
