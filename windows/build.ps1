$ErrorActionPreference="Stop"
Push-Location $PSScriptRoot
try {
    $fx="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
    & "$fx\csc.exe" /nologo /target:winexe /platform:anycpu /optimize+ /win32icon:NetFloat.ico /out:NetFloat.exe "/lib:$fx\WPF" /r:PresentationFramework.dll,PresentationCore.dll,WindowsBase.dll,System.Xaml.dll /resource:Main.xaml,Main.xaml Meter.cs App.cs
    if($LASTEXITCODE) {throw 'compile failed'}
} finally {Pop-Location}
