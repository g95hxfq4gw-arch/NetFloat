#requires -Version 7
param([switch]$CheckOnly)
$ErrorActionPreference="Stop"
$dest=if($CheckOnly){Join-Path $PSScriptRoot '..\TestSetup'}else{Join-Path $env:LOCALAPPDATA 'NetFloat-PS'}
$desktop=if($CheckOnly){$dest}else{[Environment]::GetFolderPath('DesktopDirectory')}
$null=New-Item -ItemType Directory -Path $dest -Force
$exe=(Get-Process -Id $PID).Path
$scriptPath=Join-Path $dest 'NetFloat.ps1'
$link=Join-Path $desktop 'NetFloat-PS.lnk'
if (Test-Path -LiteralPath $link) {
    $old=(New-Object -ComObject WScript.Shell).CreateShortcut($link)
    if (!$old.Arguments.Contains($scriptPath)) {throw "已存在同名快捷方式，请先检查 $link"}
}
foreach($file in 'NetFloat.ps1','NetFloat.ico') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $dest -Force
}
$ws=New-Object -ComObject WScript.Shell
$sc=$ws.CreateShortcut($link)
$sc.TargetPath=$exe
$sc.Arguments='-NoProfile -STA -WindowStyle Hidden -File "'+$scriptPath+'"'
$sc.WorkingDirectory=$dest
$sc.IconLocation=(Join-Path $dest 'NetFloat.ico')+',0'
$sc.Description='NetFloat · 实时网速'
$sc.Save()
$read=$ws.CreateShortcut($link)
if ($read.TargetPath -ne $exe -or $read.Arguments -ne $sc.Arguments) {throw '快捷方式校验失败'}
Write-Output "桌面快捷方式已创建：$link"
