using System;
using System.IO;
using System.Reflection;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
[assembly: AssemblyTitle("NetFloat")]
[assembly: AssemblyProduct("NetFloat")]
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: AssemblyFileVersion("1.1.0.0")]

namespace NetFloat {
    sealed class Desktop {
        Window window;
        Meter m=new Meter();
        bool expanded;
        Point? origin;
        DispatcherTimer timer=new DispatcherTimer();
        EventWaitHandle bringBack;
        T Get<T>(string key) where T:class {return (T)window.FindName(key);}
        TextBlock Text(string name) {return Get<TextBlock>(name);}
        void Place() {
            Rect a=SystemParameters.WorkArea;
            window.Left=a.Right-window.Width-16; window.Top=a.Bottom-window.Height-16;
        }
        void Limit() {
            Rect a=SystemParameters.WorkArea;
            window.Left=Math.Max(a.Left,Math.Min(window.Left,a.Right-window.Width));
            window.Top=Math.Max(a.Top,Math.Min(window.Top,a.Bottom-window.Height));
        }
        void Toggle() {
            expanded=!expanded;
            double r=window.Left+window.Width, b=window.Top+window.Height;
            window.Width=expanded?302:250; window.Height=expanded?258:42;
            Get<Grid>("Mini").Visibility=expanded?Visibility.Collapsed:Visibility.Visible;
            Get<Grid>("Detail").Visibility=expanded?Visibility.Visible:Visibility.Collapsed;
            window.Left=r-window.Width; window.Top=b-window.Height;
            Limit(); Refresh();
        }
        void Rate(string key,double speed) {
            var t=Text(key); t.Inlines.Clear();
            if(!m.Ready) { t.Text=m.Count>0?"···":"离线";return; }
            var s=m.Format(speed,true);
            t.Inlines.Add(new Run(s[0]));
            t.Inlines.Add(new Run(" "+s[1]) { FontSize=expanded?13:11, FontWeight=FontWeights.Normal,
                Foreground=new SolidColorBrush(Color.FromRgb(193,205,221)) });
        }
        void Refresh() {
            if(!expanded) {Rate("SmallD",m.DR); Rate("SmallU",m.UR);return;}
            Text("AdapterName").Text=m.Label;
            Get<Ellipse>("Live").Fill=m.Count>0?Brushes.Turquoise:Brushes.Orange;
            Rate("BigD",m.DR); Rate("BigU",m.UR);
            Text("SumD").Text="↓ "+m.Amount(m.Down); Text("SumU").Text="↑ "+m.Amount(m.Up);
            TimeSpan span=TimeSpan.FromSeconds(Math.Max(0,m.Last-m.Start));
            Text("Elapsed").Text=String.Format("本次 {0:00}:{1:00}:{2:00}",(long)span.TotalHours,span.Minutes,span.Seconds);
            Text("Range").Text="最近 "+m.D.Count+" 秒";
            double peak=Math.Max(1,Math.Max(m.D.DefaultIfEmpty().Max(),m.U.DefaultIfEmpty().Max()));
            var d=new PointCollection(); var u=new PointCollection();
            for (int i=0;i<m.D.Count;i++) {
                double x=1+262.0*(60-m.D.Count+i)/59;
                d.Add(new Point(x,68-64*m.D[i]/peak)); u.Add(new Point(x,68-64*m.U[i]/peak));
            }
            Get<Polyline>("LineD").Points=d; Get<Polyline>("LineU").Points=u;
            var area=d.Clone();
            if (d.Count>0) {area.Add(new Point(263,69));area.Add(new Point(d[0].X,69));}
            Get<Polygon>("Area").Points=area;
        }
        void Sample() {m.Tick();Refresh();}
        void Select(string id,string name) {
            if(m.Selected==id) return;
            m.Selected=id; m.LastName=name; m.Reset(); Sample();
        }
        MenuItem Item(string text,Action click,bool check=false) {
            var n=new MenuItem {Header=text,IsChecked=check};
            if(click!=null) n.Click+=delegate {click();};
            return n;
        }
        ContextMenu BuildMenu() {
            var menu=new ContextMenu { FontFamily=new FontFamily("Microsoft YaHei UI"), FontSize=13 };
            menu.Items.Add(Item(expanded?"收起详情":"展开详情",Toggle));
            var devices=Item("选择网卡",null);
            devices.Items.Add(Item("自动 · 物理网卡",()=>Select("",""),m.Selected==""));
            foreach(var nic in m.All) {
                Adapter a=nic;
                devices.Items.Add(Item(a.Name.Replace("_","__"),()=>Select(a.Id,a.Name),m.Selected==a.Id));
            }
            menu.Items.Add(devices);
            menu.Items.Add(Item("以比特显示速率 (Mbps)",()=>{m.Bits=!m.Bits; Refresh();},m.Bits));
            menu.Items.Add(Item("窗口置顶",()=>window.Topmost=!window.Topmost,window.Topmost));
            menu.Items.Add(new Separator());
            menu.Items.Add(Item("清零本次统计",()=>{m.Reset();Sample();}));
            menu.Items.Add(Item("读数说明",()=>MessageBox.Show(window,
                "↓ 下载是收到的数据，↑ 上传是发出的数据。每秒刷新一次，空闲时接近零很正常。\n\n1 MB/s = 8 Mbps。曲线显示最近约一分钟的变化，纵轴按峰值自动缩放。下方是本次累计量，切换网卡会重新统计。\n\n自动模式统计常见物理网卡，包含局域网流量。选择 Tailscale 只查看隧道数据，不会更改出口。\n\n单击切换详情，拖动移位，右键退出。重复启动可找回窗口。",
                "NetFloat 1.1  ·  读数说明",MessageBoxButton.OK,MessageBoxImage.Information)));
            menu.Items.Add(Item("退出",()=>window.Close()));
            return menu;
        }
        void OpenMenu() {
            ContextMenu menu=BuildMenu();
            menu.PlacementTarget=window; menu.Placement=PlacementMode.MousePoint; menu.IsOpen=true;
        }
        Desktop() {
            using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("Main.xaml")) {
                window=(Window)XamlReader.Load(stream);
            }
            Place();
            Get<Border>("Options").MouseLeftButtonDown+=(s,e)=>{e.Handled=true;OpenMenu();};
            Get<Border>("Fold").MouseLeftButtonDown+=(s,e)=>{e.Handled=true;Toggle();};
            window.MouseRightButtonUp+=(s,e)=>OpenMenu();
            window.MouseLeftButtonDown+=(s,e)=>{origin=e.GetPosition(window);window.CaptureMouse();};
            window.MouseMove+=(s,e)=>{
                if(!origin.HasValue || e.LeftButton!=MouseButtonState.Pressed) return;
                if((e.GetPosition(window)-origin.Value).Length>4) {
                    origin=null;window.ReleaseMouseCapture();
                    try{window.DragMove();}catch(InvalidOperationException){}
                    Limit();
                }
            };
            window.MouseLeftButtonUp+=(s,e)=>{
                if(origin.HasValue) {origin=null;window.ReleaseMouseCapture();Toggle();}
            };
            window.KeyDown+=(s,e)=>{if(e.Key==Key.Escape && expanded)Toggle();};
            timer.Interval=TimeSpan.FromSeconds(1);
            timer.Tick+=delegate {
                if(bringBack.WaitOne(0)) {window.Topmost=true;Place();window.Activate();}
                Sample();
            };
        }
        [STAThread] static int Main(string[] args) {
            try {
                bool created;
                using(var ev=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\NetFloat.Desktop.V11",out created)) {
                    if(!created) {ev.Set();return 0;}
                    var app=new Application();
                    var d=new Desktop(); d.bringBack=ev;
                    d.m.Reset();d.Sample();
                    if (args.Length==1 && args[0]=="--check") {
                        d.Toggle(); d.BuildMenu(); d.Toggle(); d.window.Close(); return 0;
                    }
                    d.timer.Start();app.Run(d.window);d.timer.Stop();
                }
                return 0;
            } catch(Exception ex) {
                if(args.Length==0) MessageBox.Show(ex.GetBaseException().Message,"NetFloat 启动失败"); else Console.Error.WriteLine(ex);
                return 1;
            }
        }
    }
}
