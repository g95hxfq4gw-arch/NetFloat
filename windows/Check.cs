using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
namespace NetFloat {
    static class Check {
        static int checks;
        static void Expect(bool ok,string name) {
            if(!ok) throw new Exception(name);
            Console.WriteLine("PASS  "+name); checks++;
        }
        static List<Adapter> Data(long rx,long tx) {
            return new List<Adapter> {
                new Adapter {Id="WiFi",Name="WiFi",Auto=true,Rx=rx,Tx=tx},
                new Adapter {Id="Tunnel",Name="Tunnel",Auto=false,Rx=rx*2,Tx=tx*2}
            };
        }
        [STAThread] public static void Main(string[] args) {
            var m=new Meter();
            m.Update(Data(1000,2000),1);
            Expect(m.Count==1 && m.Down==0 && !m.Ready,"initial baseline excludes tunnel");
            m.Update(Data(4000,3500),2.5);
            Expect(m.DR==2000 && m.UR==1000 && m.Down==3000,"elapsed seconds, both directions");
            m.Update(Data(100,100),3.5);
            Expect(m.Down==3000 && m.Up==1500,"counter reset");
            m.Update(new List<Adapter>(),4.5);
            m.Update(Data(30000,20000),5.5);
            Expect(m.Down==3000 && !m.Ready,"reconnect without spike");
            m.Update(Data(33000,24000),20);
            Expect(m.Down==6000 && !m.Ready && m.D.Count==1,"pause preserves volume");
            m.Reset(); m.Selected="Tunnel"; m.Update(Data(100,500),21); m.Update(Data(200,600),22);
            Expect(m.Down==200 && m.Up==200 && m.Label=="Tunnel","single adapter");
            for(int i=23;i<100;i++) m.Update(Data(i*100,i*100),i);
            Expect(m.D.Count==60 && m.U.Count==60,"history bound");
            m.Bits=true; Expect(String.Join(" ",m.Format(125000,true))=="1.00 Mbps" && m.Amount(1000000)=="1.00 MB","decimal unit conversion");
            if (args.Contains("--offline")) { Console.WriteLine("{0} checks OK",checks); return; }
            m=new Meter(); m.Tick();
            foreach(var a in m.All) Console.WriteLine("{0}: auto={1} rx={2} tx={3}",a.Name,a.Auto,a.Rx,a.Tx);
            for (int i=0;i<4;i++) { Thread.Sleep(1000); m.Tick(); Console.WriteLine("live {0} down {1} up {2}",m.Label,m.DR,m.UR); }
            Expect(m.Count>0 && m.Ready && m.Down+m.Up>0,"live adapter traffic");
            Console.WriteLine("{0} checks OK",checks);

        }
    }
}
