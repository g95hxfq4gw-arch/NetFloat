param([string]$OutDir=$PSScriptRoot)
$ErrorActionPreference='Stop'
$destination=[IO.Path]::GetFullPath($OutDir)
$installer=New-Object -ComObject WindowsInstaller.Installer
function Invoke-Msi($Object,$Member,$Values=$null,$Mode='InvokeMethod'){
    $Object.GetType().InvokeMember($Member,$Mode,$null,$Object,$Values)
}
function Invoke-Sql($Sql,$Record=$null){
    $view=Invoke-Msi $db OpenView @($Sql.Replace('~',[char]96))
    try {
        if($Record){Invoke-Msi $view Execute @($Record)}
        else{Invoke-Msi $view Execute}
    } finally {Invoke-Msi $view Close}
}
function New-MsiTable($name,$cols,$pk){
    $definitions=foreach($c in $cols.Split(',')){
        $n,$t=$c.Trim().Split(' ',2)
        "~$n~ $t"
    }
    $keys=($pk.Split(',')|ForEach-Object {"~$_~"}) -join ','
    Invoke-Sql "CREATE TABLE ~$name~ ($($definitions -join ',') PRIMARY KEY $keys)"
}
function Add-MsiRow($table,[array]$values){
    $view=Invoke-Msi $db OpenView @("SELECT * FROM "+[char]96+$table+[char]96)
    try {
        Invoke-Msi $view Execute
        $record=Invoke-Msi $installer CreateRecord @([int]$values.Count)
        for($i=0;$i -lt $values.Count;$i++) {
            $v=$values[$i]
            if($null -eq $v){continue}
            if($v -is [int]) {Invoke-Msi $record IntegerData @(($i+1),$v) SetProperty}
            else {Invoke-Msi $record StringData @(($i+1),[string]$v) SetProperty}
        }
        Invoke-Msi $view Modify @(1,$record)
    } finally {Invoke-Msi $view Close}
}
function Add-Blob($table,$key,$file) {
    $rec=Invoke-Msi $installer CreateRecord @(2)
    Invoke-Msi $rec StringData @(1,$key) SetProperty
    Invoke-Msi $rec SetStream @(2,$file)
    Invoke-Sql "INSERT INTO ~$table~ (~Name~,~Data~) VALUES (?,?)" $rec
}
Push-Location $PSScriptRoot
try {
    $exe=Get-Item -LiteralPath NetFloat.exe
    $msi=Join-Path $destination 'NetFloat-1.1.0.msi'
    & makecab.exe /D CompressionType=MSZIP NetFloat.exe NetFloat.cab
    if ($LASTEXITCODE){throw 'cab failed'}
    $db=Invoke-Msi $installer OpenDatabase @([string]$msi,3)
    $si=Invoke-Msi $db SummaryInformation @(16) GetProperty
    $meta=@{1=[int16]1252;2='Installation Database';3='NetFloat 1.1';4='NetFloat';5='Installer,MSI';6='Per-user network meter';7='Intel;1033';9=[guid]::NewGuid().ToString('B').ToUpper();14=200;15=10;18='Windows Installer';19=2}
    foreach($i in $meta.Keys) { Invoke-Msi $si Property @($i,$meta[$i]) SetProperty }
    Invoke-Msi $si Persist
    New-MsiTable Property 'Property CHAR(72) NOT NULL,Value CHAR(0) NOT NULL LOCALIZABLE' Property
    $props=@{ProductName='NetFloat';ProductVersion='1.1.0';ProductLanguage='1033';Manufacturer='NetFloat';ProductCode='{B778EDEA-991C-4030-92ED-E9126053331D}';UpgradeCode='{5FDD85DB-82F7-4917-99B9-1C78B2674309}';ARPNOMODIFY='1';ARPPRODUCTICON='NetFloat.exe';ARPCOMMENTS='Live network traffic and session totals';INSTALLLEVEL='1'}
    foreach ($p in $props.Keys) {Add-MsiRow Property @($p,$props[$p])}
    New-MsiTable Directory 'Directory CHAR(72) NOT NULL,Directory_Parent CHAR(72),DefaultDir CHAR(255) NOT NULL LOCALIZABLE' Directory
    Add-MsiRow Directory @('TARGETDIR',$null,'SourceDir')
    Add-MsiRow Directory @('LocalAppDataFolder','TARGETDIR','.')
    Add-MsiRow Directory @('INSTALLDIR','LocalAppDataFolder','NetFloat')
    Add-MsiRow Directory @('DesktopFolder','TARGETDIR','.')
    Add-MsiRow Directory @('ProgramMenuFolder','TARGETDIR','.')
    New-MsiTable Component 'Component CHAR(72) NOT NULL,ComponentId CHAR(38),Directory_ CHAR(72) NOT NULL,Attributes SHORT NOT NULL,Condition CHAR(255),KeyPath CHAR(72)' Component
    Add-MsiRow Component @('Meter','{A6D4D6CC-39B5-43AB-AE89-A59EAF142C07}','INSTALLDIR',4,$null,'InstalledVersion')
    New-MsiTable Registry 'Registry CHAR(72) NOT NULL,Root SHORT NOT NULL,Key CHAR(255) NOT NULL LOCALIZABLE,Name CHAR(255) LOCALIZABLE,Value CHAR(0) LOCALIZABLE,Component_ CHAR(72) NOT NULL' Registry
    Add-MsiRow Registry @('InstalledVersion',1,'Software\NetFloat','Version','[ProductVersion]','Meter')
    New-MsiTable Feature 'Feature CHAR(38) NOT NULL,Feature_Parent CHAR(38),Title CHAR(64) LOCALIZABLE,Description CHAR(255) LOCALIZABLE,Display SHORT,Level SHORT NOT NULL,Directory_ CHAR(72),Attributes SHORT NOT NULL' Feature
    Add-MsiRow Feature @('Main',$null,'NetFloat','Traffic monitor',1,1,'INSTALLDIR',0)
    New-MsiTable FeatureComponents 'Feature_ CHAR(38) NOT NULL,Component_ CHAR(72) NOT NULL' 'Feature_,Component_'
    Add-MsiRow FeatureComponents @('Main','Meter')
    New-MsiTable File 'File CHAR(72) NOT NULL,Component_ CHAR(72) NOT NULL,FileName CHAR(255) NOT NULL LOCALIZABLE,FileSize LONG NOT NULL,Version CHAR(72),Language CHAR(20),Attributes SHORT,Sequence SHORT NOT NULL' File
    Add-MsiRow File @('NetFloat.exe','Meter','NetFloat.exe',[int]$exe.Length,'1.1.0.0','0',512,1)
    New-MsiTable Media 'DiskId SHORT NOT NULL,LastSequence SHORT NOT NULL,DiskPrompt CHAR(64) LOCALIZABLE,Cabinet CHAR(255),VolumeLabel CHAR(32),Source CHAR(72)' DiskId
    Add-MsiRow Media @(1,1,$null,'#NetFloat.cab',$null,$null)
    Add-Blob _Streams NetFloat.cab "$PSScriptRoot\NetFloat.cab"
    New-MsiTable Icon 'Name CHAR(72) NOT NULL,Data OBJECT NOT NULL' Name
    Add-Blob Icon NetFloat.exe $exe.FullName
    New-MsiTable Shortcut 'Shortcut CHAR(72) NOT NULL,Directory_ CHAR(72) NOT NULL,Name CHAR(128) NOT NULL LOCALIZABLE,Component_ CHAR(72) NOT NULL,Target CHAR(72) NOT NULL,Arguments CHAR(255),Description CHAR(255) LOCALIZABLE,Hotkey SHORT,Icon_ CHAR(72),IconIndex SHORT,ShowCmd SHORT,WkDir CHAR(72)' Shortcut
    foreach($folder in 'DesktopFolder','ProgramMenuFolder'){
        Add-MsiRow Shortcut @("SC$folder",$folder,'NetFloat','Meter','[#NetFloat.exe]',$null,'NetFloat - Live network traffic',$null,'NetFloat.exe',0,1,'INSTALLDIR')
    }
    New-MsiTable RemoveFile 'FileKey CHAR(72) NOT NULL,Component_ CHAR(72) NOT NULL,FileName CHAR(255) LOCALIZABLE,DirProperty CHAR(72) NOT NULL,InstallMode SHORT NOT NULL' FileKey
    Add-MsiRow RemoveFile @('AppDir','Meter',$null,'INSTALLDIR',2)
    $cost=@{CostInitialize=800;FileCost=900;CostFinalize=1000}
    $normal=$cost+@{ValidateProductID=700;InstallValidate=1400;InstallInitialize=1500;ProcessComponents=1600;UnpublishFeatures=1800;RemoveRegistryValues=2600;RemoveShortcuts=3200;RemoveFiles=3500;RemoveFolders=3600;InstallFiles=4000;CreateShortcuts=4500;WriteRegistryValues=5000;RegisterUser=6000;RegisterProduct=6100;PublishFeatures=6300;PublishProduct=6400;InstallFinalize=6600}
    $sets=@{InstallExecuteSequence=$normal;InstallUISequence=($cost+@{ExecuteAction=1300});AdminExecuteSequence=($cost+@{InstallValidate=1400;InstallInitialize=1500;InstallAdminPackage=3900;InstallFiles=4000;InstallFinalize=6600});AdminUISequence=($cost+@{ExecuteAction=1300})}
    foreach($table in $sets.Keys) {
        New-MsiTable $table 'Action CHAR(72) NOT NULL,Condition CHAR(255),Sequence SHORT' Action
        foreach($key in $sets[$table].Keys) {Add-MsiRow $table @($key,$null,$sets[$table][$key])}
    }
    Invoke-Msi $db Commit
    Get-Item $msi | Select-Object Name,Length
} finally {Pop-Location}
