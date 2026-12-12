using System;
using System.Linq;
using System.Collections.Generic;
using System.Net.NetworkInformation;
using System.Diagnostics;
using System.Globalization;

namespace NetFloat {
    sealed class Adapter {
        public string Id, Name;
        public long Rx, Tx;
        public bool Auto;
        public static List<Adapter> Scan() {
            var result = new List<Adapter>();
            foreach (var n in NetworkInterface.GetAllNetworkInterfaces()) {
                if (n.OperationalStatus != OperationalStatus.Up || n.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                try {
                    var info = n.GetIPProperties();
                    if (info.UnicastAddresses.Count == 0) continue;
                    string desc = (n.Name + " " + n.Description).ToLowerInvariant();
                    string[] virtualNames = {"virtual", "vethernet", "hyper-v", "vmware", "tailscale", "wireguard",
                        "netbird", "tap-windows", "wintun", "vpn", "zerotier", "tunnel", "wi-fi direct", "虚拟"};
                    bool physical = !virtualNames.Any(v => desc.Contains(v));
                    int type = (int)n.NetworkInterfaceType;
                    bool use = physical && (type == 6 || type == 71 || type == 243 || type == 244 ||
                        type == 62 || type == 117 || (type == 23 && info.GatewayAddresses.Count > 0));
                    var counters = n.GetIPStatistics();
                    result.Add(new Adapter { Id=n.Id, Name=n.Name, Auto=use, Rx=counters.BytesReceived, Tx=counters.BytesSent });
                } catch (NetworkInformationException) { }
            }
            return result.OrderByDescending(a=>a.Auto).ThenBy(a=>a.Name).ToList();
        }
    }

    sealed class Meter {
        public string Selected="", LastName="";
        public bool Bits, Error, Ready;
        public List<Adapter> All = new List<Adapter>();
        public string Label="正在连接";
        public int Count;
        public long Down, Up;
        public double DR, UR;
        public readonly List<double> D = new List<double>(), U = new List<double>();
        Dictionary<string,Adapter> prev = new Dictionary<string,Adapter>();
        public double Start, Last;
        readonly Stopwatch timer = Stopwatch.StartNew();
        public double Now {get {return timer.Elapsed.TotalSeconds;}}
        public void Reset() {
            Start=Now; Last=Start; prev.Clear(); D.Clear(); U.Clear();
            Down=Up=0; DR=UR=0; Ready=false;
        }
        public void Tick() {
            try { var a=Adapter.Scan(); Error=false; Update(a,Now); }
            catch (NetworkInformationException) { Error=true; Update(new List<Adapter>(),Now); }
        }
        public void Update(List<Adapter> list, double stamp) {
            All=list;
            var active=list.Where(a=>Selected.Length==0 ? a.Auto : a.Id==Selected).ToList();
            Count=active.Count;
            if (Count>0 && Selected!="") LastName=active[0].Name;
            Label=Count==0 ? (Error ? "读取失败" : Selected=="" ? "未连接物理网卡" : LastName+" · 离线") :
                Count==1 ? active[0].Name : "物理网卡 × "+Count;
            double elapsed=stamp-Last;
            long dr=0, ur=0;
            Ready=false;
            foreach (var a in active) {
                Adapter old;
                if (prev.TryGetValue(a.Id,out old) && elapsed>0) {
                    dr+=Math.Max(0L,a.Rx-old.Rx);
                    ur+=Math.Max(0L,a.Tx-old.Tx);
                    Ready=true;
                }
            }
            Down+=dr; Up+=ur;
            if(elapsed>5) { D.Clear(); U.Clear(); Ready=false; }
            DR=Ready? dr/elapsed : 0; UR=Ready? ur/elapsed : 0;
            D.Add(DR); U.Add(UR);
            if (D.Count>60) { D.RemoveAt(0); U.RemoveAt(0); }
            Last=stamp;
            prev=active.ToDictionary(x=>x.Id);
        }
        public string[] Format(double bytes, bool rate) {
            bool bit=rate && Bits;
            double v=bytes*(bit?8:1);
            string[] units=bit ? new[]{"bps","Kbps","Mbps","Gbps","Tbps","Pbps"} :
                new[]{"B","KB","MB","GB","TB","PB"};
            int i=0;
            while (v>=999.5 && i<units.Length-1) { v/=1000; i++; }
            string f=(v>=99.95 || i==0) ? "0" : (v>=9.995 ? "0.0":"0.00");
            return new[]{v.ToString(f,CultureInfo.InvariantCulture), units[i]+((rate&&!bit)?"/s":"")};
        }
        public string Amount(long bytes) {return String.Join(" ", Format(bytes,false));}
    }
}
