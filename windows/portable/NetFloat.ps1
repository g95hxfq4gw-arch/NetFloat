#requires -Version 7.0
param([switch]$Check,[string]$Preview)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$clock = [Diagnostics.Stopwatch]::StartNew()
$state = @{
    Adapter=''; Alias=''; Interfaces=@(); Bits=$false; Expanded=$false
    Previous=@{}; TotalD=0L; TotalU=0L; Last=0.0; Start=0.0
    History=[Collections.Generic.Queue[object]]::new()
    Label='正在连接'; Ready=$false; Connected=$false; Down=0.0; Up=0.0; Error=$false
}
function Get-TrafficAdapters {
    foreach($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback') {continue}
        try {
            $ip=$nic.GetIPProperties()
            if ($ip.UnicastAddresses.Count -eq 0) {continue}
            $virtual=($nic.Name+' '+$nic.Description) -match 'virtual|vethernet|hyper-v|vmware|tailscale|wireguard|netbird|tap-windows|wintun|vpn|zerotier|tunnel|wi-fi direct|虚拟'
            $auto=(!$virtual -and ([int]$nic.NetworkInterfaceType -in 6,71,243,244,62,117 -or ($nic.NetworkInterfaceType -eq 'Ppp' -and $ip.GatewayAddresses.Count -gt 0)))
            $s=$nic.GetIPStatistics()
            [pscustomobject]@{Id=$nic.Id;Name=$nic.Name;Auto=$auto;Rx=$s.BytesReceived;Tx=$s.BytesSent}
        } catch [Net.NetworkInformation.NetworkInformationException] {continue}
    }
}
function Reset-Traffic {
    $state.Previous=@{}; $state.History.Clear()
    $state.TotalD=0L; $state.TotalU=0L; $state.Start=$clock.Elapsed.TotalSeconds; $state.Last=$state.Start
}
function Update-Traffic([array]$Adapters,[double]$Time) {
    $state.Interfaces=$Adapters
    $new=@{}; $rx=0L; $tx=0L; $state.Ready=$false
    $elapsed=$Time-$state.Last
    foreach($nic in $Adapters) {
        if ($state.Adapter) { if ($nic.Id -ne $state.Adapter) {continue} }
        elseif (!$nic.Auto) {continue}
        $new[$nic.Id]=$nic
        $old=$state.Previous[$nic.Id]
        if ($old -and $elapsed -gt 0) {
            if ($nic.Rx -ge $old.Rx) { $rx+=$nic.Rx-$old.Rx }
            if ($nic.Tx -ge $old.Tx) { $tx+=$nic.Tx-$old.Tx }
            $state.Ready=$true
        }
    }
    $state.Connected=$new.Count -gt 0
    $state.Label=if ($state.Error) {'暂时无法读取网卡'} elseif ($new.Count -gt 1) {"物理网卡 × $($new.Count)"} elseif ($state.Connected) { @($new.Values)[0].Name } elseif ($state.Adapter) {"$($state.Alias) · 离线"} else {'未连接物理网卡'}
    $state.TotalD+=$rx; $state.TotalU+=$tx
    if ($elapsed -gt 5) {$state.History.Clear(); $state.Ready=$false}
    $state.Down=if ($state.Ready) {$rx/$elapsed} else {0.0}
    $state.Up=if ($state.Ready) {$tx/$elapsed} else {0.0}
    if ($state.History.Count -ge 60) {[void]$state.History.Dequeue()}
    if ($elapsed -gt 0.1) { $state.History.Enqueue(@($state.Down,$state.Up)) }
    $state.Last=$Time; $state.Previous=$new
}
function Read-Traffic {
    try { $rows=@(Get-TrafficAdapters); $state.Error=$false }
    catch { $rows=@(); $state.Error=$true }
    Update-Traffic $rows $clock.Elapsed.TotalSeconds
}
function Format-Amount([double]$Value,[switch]$Rate) {
    $bits=$Rate -and $state.Bits
    if ($bits) { $Value*=8; $units='bps','Kbps','Mbps','Gbps','Tbps','Pbps' }
    else { $units='B','KB','MB','GB','TB','PB' }
    $i=0
    while ($Value -ge 999.5 -and $i -lt 5) { $Value/=1000; $i++ }
    $format=if (!$i -or $Value -ge 99.95) {'0'} elseif ($Value -ge 9.995) {'0.0'} else {'0.00'}
    $suffix=if ($Rate -and !$bits) {'/s'} else {''}
    $Value.ToString($format,[Globalization.CultureInfo]::InvariantCulture)+' '+$units[$i]+$suffix
}
if ($Check) {
    function Assert-Traffic($ok,$msg) { if (!$ok) {throw $msg}; Write-Output "PASS  $msg" }
    function Get-Sample([long]$rx,[long]$tx) {
        @{Id='A';Name='WiFi';Auto=$true;Rx=$rx;Tx=$tx}
        @{Id='B';Name='VPN';Auto=$false;Rx=2*$rx;Tx=2*$tx}
    }
    Update-Traffic @(Get-Sample 100 200) 1
    Assert-Traffic ($state.Label -eq 'WiFi' -and !$state.Ready) 'automatic selection and baseline'
    Update-Traffic @(Get-Sample 3100 1700) 2.5
    Assert-Traffic ($state.Down -eq 2000 -and $state.Up -eq 1000) 'actual elapsed time, no tunnel duplication'
    Update-Traffic @(Get-Sample 0 0) 3.5
    Assert-Traffic ($state.TotalD -eq 3000 -and $state.TotalU -eq 1500) 'counter reset'
    Update-Traffic @() 4.5
    Assert-Traffic (!$state.Connected) 'disconnect'
    Update-Traffic @(Get-Sample 50000 60000) 5.5
    Assert-Traffic ($state.TotalD -eq 3000 -and !$state.Ready) 'reconnect'
    Update-Traffic @(Get-Sample 51000 61000) 22
    Assert-Traffic ($state.TotalD -eq 4000 -and !$state.Ready) 'resume'
    $state.Adapter='B'; Reset-Traffic
    for ($i=1;$i -le 75;$i++) { Update-Traffic @(Get-Sample ($i*100) ($i*200)) ($i+25) }
    Assert-Traffic ($state.History.Count -eq 60 -and $state.TotalD -eq 14800 -and $state.TotalU -eq 29600) 'selected adapter and 60 samples'
    $state.Bits=$true
    Assert-Traffic ((Format-Amount 125000 -Rate) -eq '1.00 Mbps' -and (Format-Amount 1000000) -eq '1.00 MB') 'unit conversion'
    $state.Adapter=''; $state.Bits=$false; Reset-Traffic
    Read-Traffic
    $state.Interfaces | Format-Table Name,Auto,Rx,Tx
    for ($i=1;$i -le 4;$i++) {
        Start-Sleep -Seconds 1; Read-Traffic
        Write-Output "$($state.Label)  down $(Format-Amount $state.Down -Rate)  up $(Format-Amount $state.Up -Rate)"
    }
    Assert-Traffic ($state.Ready -and ($state.TotalD+$state.TotalU) -gt 0) 'live samples'
    if (!$Preview) {return}
}
$xaml=@"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="NetFloat · 实时网速" WindowStyle="None" ResizeMode="NoResize" AllowsTransparency="True" Background="Transparent"
    ShowInTaskbar="False" ShowActivated="False" Topmost="True" Width="250" Height="42" FontFamily="Segoe UI, Microsoft YaHei UI"
    Foreground="#F2F6FF" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display" WindowStartupLocation="Manual">
  <Window.Resources>
    <Style TargetType="Path"><Setter Property="StrokeThickness" Value="2"/><Setter Property="StrokeStartLineCap" Value="Round"/><Setter Property="StrokeEndLineCap" Value="Round"/><Setter Property="StrokeLineJoin" Value="Round"/></Style>
    <Style x:Key="Hint" TargetType="TextBlock"><Setter Property="FontSize" Value="12"/><Setter Property="Foreground" Value="#A6B4C9"/></Style>
    <Style x:Key="Speed" TargetType="TextBlock"><Setter Property="FontSize" Value="15"/><Setter Property="VerticalAlignment" Value="Center"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  </Window.Resources>
  <Border Name="Surface" BorderBrush="#475467" BorderThickness="1" CornerRadius="14">
    <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#192431" Offset="0"/><GradientStop Color="#0E141F" Offset="1"/></LinearGradientBrush></Border.Background>
    <Grid>
      <Grid Name="Mini" Background="Transparent" ToolTip="单击展开  ·  拖动移位  ·  右键设置">
        <Grid.ColumnDefinitions><ColumnDefinition Width="111"/><ColumnDefinition Width="1"/><ColumnDefinition Width="111"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <StackPanel Orientation="Horizontal" Margin="12,0,0,0">
          <Path Stroke="#51E4C5" Data="M6,0 L6,13 M1,8 L6,13 11,8" VerticalAlignment="Center"/>
          <TextBlock Name="SmallD" Style="{StaticResource Speed}" Margin="7,0,0,0"/>
        </StackPanel>
        <Border Grid.Column="1" Height="16" Background="#354052"/>
        <StackPanel Grid.Column="2" Orientation="Horizontal" Margin="11,0,0,0">
          <Path Stroke="#B3A0FF" Data="M6,13 L6,0 M1,5 L6,0 11,5" VerticalAlignment="Center"/>
          <TextBlock Name="SmallU" Style="{StaticResource Speed}" Margin="7,0,0,0"/>
        </StackPanel>
        <Path Grid.Column="3" Stroke="#A6B4C9" VerticalAlignment="Center" HorizontalAlignment="Left" Data="M0,6 L5,1 10,6" StrokeThickness="1.5"/>
      </Grid>
      <Grid Name="Detail" Visibility="Collapsed" Margin="17,12,17,12" Background="Transparent">
        <Grid.RowDefinitions><RowDefinition Height="25"/><RowDefinition Height="68"/><RowDefinition Height="75"/><RowDefinition Height="26"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <StackPanel Orientation="Horizontal">
          <Ellipse Name="Live" Height="7" Width="7" Fill="#51E4C5"/>
          <TextBlock Name="AdapterName" FontSize="14" MaxWidth="186" TextTrimming="CharacterEllipsis" FontWeight="SemiBold" VerticalAlignment="Center" Margin="8,0,0,0"/>
        </StackPanel>
        <Border Name="Options" Width="29" HorizontalAlignment="Right" Margin="0,0,30,0" Background="Transparent" Cursor="Hand" ToolTip="设置">
          <Path Data="M1,2 L1.1,2 M7,2 L7.1,2 M13,2 L13.1,2" StrokeThickness="3" Stroke="#B6C3D6" VerticalAlignment="Center" HorizontalAlignment="Center"/>
        </Border>
        <Border Name="Fold" Width="24" HorizontalAlignment="Right" Background="Transparent" Cursor="Hand" ToolTip="收起">
          <Path Stroke="#B6C3D6" Data="M0,1 L5,6 10,1" StrokeThickness="1.5" VerticalAlignment="Center" HorizontalAlignment="Center"/>
        </Border>
        <UniformGrid Grid.Row="1" Columns="2" Margin="0,10,0,0">
          <StackPanel>
            <TextBlock Text="↓  下载" FontSize="13" Foreground="#51E4C5"/>
            <TextBlock Name="BigD" FontWeight="SemiBold" FontSize="25"/>
          </StackPanel>
          <StackPanel Margin="10,0,0,0">
            <TextBlock Text="↑  上传" FontSize="13" Foreground="#B3A0FF"/>
            <TextBlock Name="BigU" FontWeight="SemiBold" FontSize="25"/>
          </StackPanel>
        </UniformGrid>
        <Canvas Grid.Row="2" Width="264" Height="70" ClipToBounds="True">
          <Path Data="M0,2 L264,2 M0,35 L264,35 M0,68 L264,68" Stroke="#2B394A" StrokeThickness="1" StrokeDashArray="3 4"/>
          <Polygon Name="Area"><Polygon.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#4651E4C5" Offset="0"/><GradientStop Color="#0351E4C5" Offset="1"/></LinearGradientBrush></Polygon.Fill></Polygon>
          <Polyline Name="LineD" Stroke="#51E4C5" StrokeThickness="1.8" StrokeLineJoin="Round"/>
          <Polyline Name="LineU" Stroke="#B3A0FF" StrokeThickness="1.8" StrokeLineJoin="Round"/>
        </Canvas>
        <Grid Grid.Row="3">
          <TextBlock Name="Range" Style="{StaticResource Hint}"/>
          <TextBlock Text="现在" HorizontalAlignment="Right" Style="{StaticResource Hint}"/>
        </Grid>
        <Border Grid.Row="4" BorderBrush="#334053" BorderThickness="0,1,0,0" Padding="0,10,0,0">
          <Grid>
            <TextBlock Name="Elapsed" Style="{StaticResource Hint}"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
              <TextBlock Name="SumD" Foreground="#51E4C5" FontWeight="SemiBold"/>
              <TextBlock Name="SumU" Foreground="#B3A0FF" Margin="14,0,0,0" FontWeight="SemiBold"/>
            </StackPanel>
          </Grid>
        </Border>
      </Grid>
    </Grid>
  </Border>
</Window>
"@
$window=[Windows.Markup.XamlReader]::Parse($xaml)
$ui=@{}
foreach ($item in [regex]::Matches($xaml,'Name="(\w+)"')) {
    $key=$item.Groups[1].Value; $ui[$key]=$window.FindName($key)
}
function Set-RateText($Block,[double]$Speed,[int]$UnitSize) {
    $Block.Inlines.Clear()
    if (!$state.Ready) { $Block.Text=if ($state.Connected) {'···'} else {'离线'}; return }
    $value,$unit=(Format-Amount $Speed -Rate).Split(' ')
    $Block.Inlines.Add([Windows.Documents.Run]::new($value))
    $part=[Windows.Documents.Run]::new(' '+$unit)
    $part.FontSize=$UnitSize; $part.FontWeight='Normal'; $part.Foreground='#C1CDDD'
    $Block.Inlines.Add($part)
}
function Show-Reading {
    if (!$state.Expanded) {
        Set-RateText $ui.SmallD $state.Down 11
        Set-RateText $ui.SmallU $state.Up 11
        return
    }
    $ui.AdapterName.Text=$state.Label
    $ui.Live.Fill=if ($state.Connected) {'#51E4C5'} else {'#F6B76C'}
    Set-RateText $ui.BigD $state.Down 13
    Set-RateText $ui.BigU $state.Up 13
    $ui.SumD.Text='↓ '+(Format-Amount $state.TotalD)
    $ui.SumU.Text='↑ '+(Format-Amount $state.TotalU)
    $duration=[TimeSpan]::FromSeconds([Math]::Max(0.0,($state.Last-$state.Start)))
    $ui.Elapsed.Text='本次 '+('{0:00}:{1:00}:{2:00}' -f [math]::Floor($duration.TotalHours),$duration.Minutes,$duration.Seconds)
    $ui.Range.Text='最近 '+[Math]::Max(1,$state.History.Count)+' 秒'
    $max=1.0
    foreach ($pair in $state.History) { $max=[math]::Max($max,[math]::Max([double]$pair[0],[double]$pair[1])) }
    $d=[Windows.Media.PointCollection]::new(); $u=[Windows.Media.PointCollection]::new()
    $i=60-$state.History.Count
    foreach ($pair in $state.History) {
        $x=1+262*$i/59
        $d.Add([Windows.Point]::new($x,(68-64*$pair[0]/$max)))
        $u.Add([Windows.Point]::new($x,(68-64*$pair[1]/$max)))
        $i++
    }
    $ui.LineD.Points=$d; $ui.LineU.Points=$u
    $area=$d.Clone()
    if ($d.Count) { $area.Add([Windows.Point]::new(263,69)); $area.Add([Windows.Point]::new($d[0].X,69)) }
    $ui.Area.Points=$area
}
function Limit-Position {
    $area=[Windows.SystemParameters]::WorkArea
    $window.Left=[Math]::Max($area.Left,[Math]::Min($window.Left,($area.Right-$window.Width)))
    $window.Top=[Math]::Max($area.Top,[Math]::Min($window.Top,($area.Bottom-$window.Height)))
}
function Switch-Mode {
    $state.Expanded=!$state.Expanded
    $right=$window.Left+$window.Width; $bottom=$window.Top+$window.Height
    if ($state.Expanded) {
        $window.Width=302; $window.Height=258; $ui.Mini.Visibility='Collapsed'; $ui.Detail.Visibility='Visible'
    } else {
        $window.Width=250; $window.Height=42; $ui.Detail.Visibility='Collapsed'; $ui.Mini.Visibility='Visible'
    }
    $window.Left=$right-$window.Width; $window.Top=$bottom-$window.Height
    Limit-Position; Show-Reading
}
$workArea=[Windows.SystemParameters]::WorkArea
$window.Left=$workArea.Right-$window.Width-16
$window.Top=$workArea.Bottom-$window.Height-16
function New-Option($text,[scriptblock]$action) {
    $item=[Windows.Controls.MenuItem]::new()
    $item.Header=$text
    if ($action) {$item.Add_Click($action)}
    return $item
}
function Set-Source([string]$Id,[string]$Name) {
    if ($state.Adapter -eq $Id) {return}
    $state.Adapter=$Id; $state.Alias=$Name
    Reset-Traffic; Read-Traffic; Show-Reading
}
function New-TrafficMenu {
    $menu=[Windows.Controls.ContextMenu]::new()
    $menu.FontFamily='Microsoft YaHei UI'; $menu.FontSize=13
    $toggle=if ($state.Expanded) {'收起详情'} else {'展开详情'}
    [void]$menu.Items.Add((New-Option $toggle {Switch-Mode}))
    $net=New-Option '选择网卡' $null
    $a=New-Option '自动 · 物理网卡' {Set-Source '' ''}
    $a.IsChecked=(!$state.Adapter)
    [void]$net.Items.Add($a)
    foreach ($nic in $state.Interfaces) {
        $n=New-Option ($nic.Name.Replace('_','__')) {param($sender,$eventArgs) Set-Source $sender.Tag.Id $sender.Tag.Name}
        $n.Tag=$nic; $n.IsChecked=($state.Adapter -eq $nic.Id)
        [void]$net.Items.Add($n)
    }
    [void]$menu.Items.Add($net)
    $units=New-Option '以比特显示速率 (Mbps)' {$state.Bits=!$state.Bits; Show-Reading}
    $units.IsChecked=$state.Bits
    [void]$menu.Items.Add($units)
    $top=New-Option '窗口置顶' {$window.Topmost=!$window.Topmost}
    $top.IsChecked=$window.Topmost
    [void]$menu.Items.Add($top)
    [void]$menu.Items.Add([Windows.Controls.Separator]::new())
    [void]$menu.Items.Add((New-Option '清零本次统计' {Reset-Traffic; Read-Traffic; Show-Reading}))
    [void]$menu.Items.Add((New-Option '退出' {$window.Close()}))
    return $menu
}
function Open-Options {
    $menu=New-TrafficMenu
    $menu.PlacementTarget=$window
    $menu.Placement='MousePoint'; $menu.IsOpen=$true
}
$ui.Options.Add_MouseLeftButtonDown({param($s,$e) $e.Handled=$true; Open-Options})
$ui.Fold.Add_MouseLeftButtonDown({param($s,$e) $e.Handled=$true; Switch-Mode})
$window.Add_MouseRightButtonUp({Open-Options})
$window.Add_MouseLeftButtonDown({
    param($s,$e)
    $state.Origin=$e.GetPosition($window)
    [void]$window.CaptureMouse()
})
$window.Add_MouseMove({
    param($s,$e)
    if ($null -eq $state.Origin -or $e.LeftButton -ne 'Pressed') {return}
    $p=$e.GetPosition($window)
    if ([Math]::Abs($p.X-$state.Origin.X)+[Math]::Abs($p.Y-$state.Origin.Y) -gt 4) {
        $state.Origin=$null; $window.ReleaseMouseCapture()
        try {$window.DragMove()} catch [InvalidOperationException] {}
        Limit-Position
    }
})
$window.Add_MouseLeftButtonUp({
    if ($null -ne $state.Origin) {
        $state.Origin=$null; $window.ReleaseMouseCapture()
        Switch-Mode
    }
})
$window.Add_KeyDown({param($s,$e) if ($e.Key -eq 'Escape' -and $state.Expanded) {Switch-Mode}})
if ($Preview) {
    function Export-View([string]$name) {
        $root=$ui.Surface
        $size=[Windows.Size]::new($window.Width,$window.Height)
        $root.Measure($size); $root.Arrange([Windows.Rect]::new($size)); $root.UpdateLayout()
        $bmp=[Windows.Media.Imaging.RenderTargetBitmap]::new(($window.Width*2),($window.Height*2),192,192,[Windows.Media.PixelFormats]::Pbgra32)
        $bmp.Render($root)
        $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
        $stream=[IO.File]::Create((Join-Path $Preview $name))
        try {$encoder.Save($stream)} finally {$stream.Dispose()}
    }
    if (!$Check) {
        Reset-Traffic; $state.Start=0; $state.Last=0
        $rx=0L; $tx=0L
        for ($i=1;$i -le 60;$i++) {
            $rx+=[long](2000000+1200000*[math]::Sin($i*0.3)+600000*[math]::Cos($i*1.1))
            $tx+=[long](500000+200000*[math]::Cos($i*0.7)+100000*[math]::Sin($i*1.4))
            Update-Traffic @(@{Name='WLAN';Id='TEST';Auto=$true;Rx=$rx;Tx=$tx}) $i
        }
    }
    Show-Reading; Export-View 'mini.png'; Switch-Mode; Export-View 'detail.png'
    $menu=New-TrafficMenu
    if ($menu.Items.Count -ne 7) {throw 'Menu test failed'}
    $state.Bits=$true; $state.Down=124000000; $state.Up=1234000; Switch-Mode; Export-View 'bits.png'
    $unitClick=[Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent)
    $menu.Items[2].RaiseEvent($unitClick)
    if ($state.Bits) { throw 'Unit toggle failed' }
    if ($Check) {
        $target=$menu.Items[1].Items[1]
        $target.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        if ($state.Adapter -ne $target.Tag.Id) {throw 'Switch interface failed'}
        $menu.Items[1].Items[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        if ($state.Adapter) {throw 'Automatic selection failed'}
    }
    Write-Output 'PASS  WPF layout, menu, mode change'
    $window.Close(); return
}
$created=$false
$signal=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::AutoReset,'Local\NetFloat.User.Meter.v1',[ref]$created)
if (!$created) { [void]$signal.Set(); $signal.Dispose(); $window.Close(); return }
$timer=[Windows.Threading.DispatcherTimer]::new()
$timer.Interval=[TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    if ($signal.WaitOne(0)) {
        $window.Topmost=$true; $window.Left=$workArea.Right-$window.Width-16; $window.Top=$workArea.Bottom-$window.Height-16
        [void]$window.Activate()
    }
    Read-Traffic; Show-Reading
})
try {
    Reset-Traffic; Read-Traffic; Show-Reading
    $timer.Start()
    [void]$window.ShowDialog()
} finally { $timer.Stop(); $signal.Dispose() }
