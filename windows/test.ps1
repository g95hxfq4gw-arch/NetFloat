$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try {
    $fx="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
    & "$fx\csc.exe" /nologo /target:exe /out:Check.exe Meter.cs Check.cs
    if ($LASTEXITCODE) {throw 'Test compilation failed'}
    .\Check.exe --offline
    if ($LASTEXITCODE) {throw 'Meter tests failed'}
    $dir = (Resolve-Path '..\dist').Path
    $msi = Join-Path $dir 'NetFloat-1.1.0.msi'
    function Invoke-Installer([string]$operation) {
        $log = Join-Path $dir "msi-$operation.log"
        $params = "/$operation `"$msi`" /qn /norestart /L*v `"$log`""
        $r = Start-Process msiexec.exe -ArgumentList $params -WindowStyle Hidden -PassThru -Wait
        if ($r.ExitCode -ne 0) {
            Get-Content $log -Tail 40
            throw "MSI $operation failed with $($r.ExitCode)"
        }
    }
    $exe = Join-Path $env:LOCALAPPDATA 'NetFloat\NetFloat.exe'
    if (Test-Path $exe) { throw 'Use a clean test VM' }
    Invoke-Installer i
    try {
        if ((Get-FileHash $exe).Hash -ne (Get-FileHash '.\NetFloat.exe').Hash) {throw 'Payload mismatch'}
        foreach ($name in 'DesktopDirectory','Programs') {
            $link = Join-Path ([Environment]::GetFolderPath($name)) 'NetFloat.lnk'
            if (!(Test-Path $link)) {throw "Missing $name shortcut"}
            if ((New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath -ne $exe) {throw 'Shortcut target mismatch'}
        }
        $p = Start-Process $exe -ArgumentList '--check' -WindowStyle Hidden -Wait -PassThru
        if ($p.ExitCode -ne 0) {throw 'Installed program self-test failed'}
    } finally {Invoke-Installer x}
    if (Test-Path $exe) {throw 'Failed to uninstall'}
    Write-Output 'PASS: MSI install, shortcuts, payload, WPF smoke test and uninstall'
} finally { Pop-Location }
