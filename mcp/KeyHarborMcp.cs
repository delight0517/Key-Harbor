using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

// MCP stdio transport. Only the fixed operations below can reach the app.
internal static class KeyHarborMcp {
    static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
    static readonly Dictionary<string,string> Keys = MakeKeys();
    static readonly string Bridge = Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA") ?? Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"KeyHarbor\AgentBridge");
    static Dictionary<string,string> MakeKeys() {
        var k = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        string[] rows = {
            "Escape=01|1=02|2=03|3=04|4=05|5=06|6=07|7=08|8=09|9=0A|0=0B|Minus=0C|Equals=0D|Backspace=0E|Tab=0F",
            "Q=10|W=11|E=12|R=13|T=14|Y=15|U=16|I=17|O=18|P=19|LeftBracket=1A|RightBracket=1B|Enter=1C",
            "A=1E|S=1F|D=20|F=21|G=22|H=23|J=24|K=25|L=26|Semicolon=27|Quote=28|Grave=29|Backslash=2B",
            "Z=2C|X=2D|C=2E|V=2F|B=30|N=31|M=32|Comma=33|Period=34|Slash=35|Space=39|CapsLock=3A",
            "LeftCtrl=1D|RightCtrl=11D|LeftShift=2A|RightShift=36|LeftAlt=38|RightAlt=138|LeftWin=15B|RightWin=15C",
            "F1=3B|F2=3C|F3=3D|F4=3E|F5=3F|F6=40|F7=41|F8=42|F9=43|F10=44|F11=57|F12=58",
            "Home=147|Up=148|PageUp=149|Left=14B|Right=14D|End=14F|Down=150|PageDown=151|Insert=152|Delete=153",
            "NumLock=45|NumDivide=135|NumMultiply=37|NumSubtract=4A|NumAdd=4E|NumEnter=11C|Num7=47|Num8=48|Num9=49|Num4=4B|Num5=4C|Num6=4D|Num1=4F|Num2=50|Num3=51|Num0=52|NumDecimal=53"
        };
        foreach (string pair in String.Join("|",rows).Split('|')) { var p=pair.Split('='); k[p[0]]=p[1]; }
        k["Ctrl"]="1D"; k["Control"]="1D"; k["Alt"]="38"; k["Shift"]="2A"; k["Win"]="15B"; k["Esc"]="01";
        return k;
    }
    static string Key(string name) {
        string code;
        if (Keys.TryGetValue(name.Trim().Replace(" ",""),out code)) return code;
        if (Regex.IsMatch(name, @"^SC:[0-9A-Fa-f]{2,3}$")) return name.Substring(3).ToUpperInvariant();
        throw new Exception("Unknown key: " + name);
    }
    static string Source(string text) {
        var parts=text.Split('+').Select(Key).ToList();
        if (parts.Count>4 || parts.Distinct().Count()!=parts.Count) throw new Exception("Invalid chord");
        string[] mods={"1D","11D","2A","36","38","138","15B","15C"};
        if (parts.Count>1) {
            var non=parts.Where(x=>!mods.Contains(x)).ToList();
            if (non.Count>1) throw new Exception("Chord may contain one non-modifier");
            if (non.Count==1) return String.Join("+",mods.Where(parts.Contains).Concat(non));
        }
        return String.Join("+",parts);
    }
    static string Action(string text) {
        switch(text.Trim().ToLowerInvariant()) {
            case "disable": case "block": return "BLOCK";
            case "hangul": return "HANGUL";
            case "start": return "START";
            default: return Key(text);
        }
    }
    static Dictionary<string,object> Obj(params object[] pairs) {
        var d=new Dictionary<string,object>(); for(int i=0;i<pairs.Length;i+=2) d[(string)pairs[i]]=pairs[i+1]; return d;
    }
    static Dictionary<string,object> Schema(string[] required, params object[] fields) {
        var props=new Dictionary<string,object>();
        for(int i=0;i<fields.Length;i+=3) props[(string)fields[i]]=Obj("type",fields[i+1],"description",fields[i+2]);
        return Obj("type","object","properties",props,"required",required,"additionalProperties",false);
    }
    static object[] Tools() {
        const string s="string", b="boolean";
        var tools=new List<object>();
        Action<string,string,object> add=(n,d,sc)=>tools.Add(Obj("name",n,"description",d,"inputSchema",sc));
        add("status","Read current profile, mapping mode and mouse settings.",Schema(new string[0]));
        add("profiles_list","List local profiles.",Schema(new string[0]));
        add("profile_create","Create and select an empty profile. Stops active mapping.",Schema(new[]{"name"},"name",s,"Profile name","user",s,"User display name"));
        add("profile_select","Select a profile and stop active mapping.",Schema(new[]{"profile"},"profile",s,"Profile ID"));
        add("profile_rename","Rename a profile. Stops active mapping.",Schema(new[]{"name","user"},"profile",s,"Profile ID, defaults to current","name",s,"Profile name","user",s,"User display name"));
        add("devices_list","List available and attached keyboards by index without exposing hardware identifiers. Indices are valid for this app session.",Schema(new string[0],"profile",s,"Profile ID, defaults to current"));
        add("device_attach","Attach an available keyboard to a profile. Stops active mapping.",Schema(new[]{"device"},"profile",s,"Profile ID","device",s,"Available index from devices_list"));
        add("device_detach","Detach a keyboard from a profile. Stops active mapping.",Schema(new[]{"device"},"profile",s,"Profile ID","device",s,"Attached index from devices_list"));
        add("profile_get","Read keyboard and layer rules.",Schema(new string[0],"profile",s,"Profile ID, defaults to current","device",s,"Attached device index, omit for virtual rules"));
        add("mapping_set","Set a keyboard rule. Keys use names such as LeftCtrl, RightAlt, A, or SC:1D. Action may be disable, hangul, start, or a key. Stops active mapping.",Schema(new[]{"source","action"},"profile",s,"Profile ID, defaults to current","device",s,"Attached device index, omit for virtual rules","source",s,"Key or chord such as Ctrl+Alt+A","action",s,"Output key or special action"));
        add("mapping_remove","Remove a keyboard rule, restoring the original key. Stops active mapping.",Schema(new[]{"source"},"profile",s,"Profile ID, defaults to current","device",s,"Attached device index, omit for virtual rules","source",s,"Key or chord"));
        add("layer_set","Set a virtual layer rule. Stops active mapping.",Schema(new[]{"source","action"},"profile",s,"Profile ID, defaults to current","source",s,"Single key","action",s,"Output key or special action"));
        add("layer_remove","Remove a layer rule. Stops active mapping.",Schema(new[]{"source"},"profile",s,"Profile ID","source",s,"Single key"));
        add("layer_trigger","Set the held key for the layer. Use an empty source to clear it. Stops active mapping.",Schema(new[]{"source"},"profile",s,"Profile ID","source",s,"Single key or empty string"));
        add("mouse_set","Set vertical and/or horizontal mouse wheel reversal immediately.",Schema(new string[0],"vertical",b,"Reverse vertical wheel","horizontal",b,"Reverse horizontal wheel"));
        add("mapping_start","Start selected profile mapping. Global scope applies virtual rules to ALL keyboards. Device scope requires Interception. Call only when requested.",Schema(new[]{"scope"},"scope",s,"global or device","persist",b,"Start global mapping when the app opens"));
        add("mapping_stop","Stop keyboard mapping and disable its automatic startup. Mouse reversal remains unchanged.",Schema(new string[0]));
        return tools.ToArray();
    }
    static Dictionary<string,string> Send(string op, Dictionary<string,object> args) {
        Directory.CreateDirectory(Bridge);
        string heartbeat=Path.Combine(Bridge,"heartbeat");
        if (!File.Exists(heartbeat) || DateTime.UtcNow-File.GetLastWriteTimeUtc(heartbeat)>TimeSpan.FromSeconds(8)) {
            string exe=Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"..","KeyHarbor.exe"));
            if (!File.Exists(exe)) throw new Exception("Install or start Key Harbor with MCP support first.");
            Process.Start(new ProcessStartInfo(exe) { UseShellExecute=true });
        }
        string stem=Path.Combine(Bridge,Guid.NewGuid().ToString("N"));
        var fields=new Dictionary<string,string>(); fields["Operation"]=op;
        fields["Expires"]=DateTime.UtcNow.AddSeconds(20).ToString("yyyyMMddHHmmss",CultureInfo.InvariantCulture);
        foreach(var pair in args) {
            string field=Char.ToUpperInvariant(pair.Key[0])+pair.Key.Substring(1);
            string val=Convert.ToString(pair.Value,CultureInfo.InvariantCulture);
            if (val.Length>160 || val.IndexOfAny(new[]{'\r','\n','\0'})>=0) throw new Exception("Invalid argument value");
            if (pair.Key=="source" && val.Length>0) val=Source(val);
            if (pair.Key=="action") val=Action(val);
            if (pair.Key=="scope") field="Scope";
            if (pair.Key=="profile") field="Profile";
            if (pair.Key=="vertical" || pair.Key=="horizontal" || pair.Key=="persist") val=val.ToLowerInvariant();
            fields[field]=val;
        }
        var content=new StringBuilder("[Request]\r\n");
        foreach(var pair in fields) content.Append(pair.Key).Append('=').Append(pair.Value).Append("\r\n");
        File.WriteAllText(stem+".tmp",content.ToString(),Encoding.Unicode);
        File.Move(stem+".tmp",stem+".req");
        string response=stem+".res";
        var until=DateTime.UtcNow.AddSeconds(22);
        while(!File.Exists(response) && DateTime.UtcNow<until) Thread.Sleep(100);
        if (!File.Exists(response)) { try { File.Delete(stem+".req"); } catch {} throw new Exception("Key Harbor did not respond. Check that the MCP-enabled app is installed and running."); }
        try {
            var result=new Dictionary<string,string>(); string section="";
            foreach(string line in File.ReadAllLines(response)) {
                if(line.StartsWith("[") && line.EndsWith("]")) { section=line.Substring(1,line.Length-2); continue; }
                int eq=line.IndexOf('='); if(eq>0) result[section+"."+line.Substring(0,eq)]=line.Substring(eq+1);
            }
            if (!result.ContainsKey("Result.Status") || result["Result.Status"]!="ok")
                throw new Exception(result.ContainsKey("Result.Error") ? result["Result.Error"] : "Invalid app response");
            return result;
        } finally { try { File.Delete(response); } catch {} }
    }
    static object Handle(string method, Dictionary<string,object> p) {
        if(method=="initialize") {
            string version=p.ContainsKey("protocolVersion") ? Convert.ToString(p["protocolVersion"]) : "2024-11-05";
            if(!new[]{"2024-11-05","2025-03-26","2025-06-18","2025-11-25"}.Contains(version)) version="2025-06-18";
            return Obj("protocolVersion",version,"capabilities",Obj("tools",Obj()),"serverInfo",Obj("name","key-harbor","version","0.4.0"));
        }
        if(method=="ping") return Obj();
        if(method=="tools/list") return Obj("tools",Tools());
        if(method=="tools/call") {
            try {
                string name=Convert.ToString(p["name"]);
                var ops=new Dictionary<string,string>{{"status","status"},{"profiles_list","profiles"},{"profile_create","create"},{"profile_select","select"},{"profile_rename","rename"},{"profile_get","get"},{"devices_list","devices"},{"device_attach","attach"},{"device_detach","detach"},{"mapping_set","set"},{"mapping_remove","remove"},{"layer_set","layer"},{"layer_remove","layer_remove"},{"layer_trigger","trigger"},{"mouse_set","mouse"},{"mapping_start","start"},{"mapping_stop","stop"}};
                if(!ops.ContainsKey(name)) throw new Exception("Unknown tool");
                var a=p.ContainsKey("arguments") ? p["arguments"] as Dictionary<string,object> : null;
                a=a ?? new Dictionary<string,object>();
                var tool=Tools().Cast<Dictionary<string,object>>().First(t=>(string)t["name"]==name);
                var schema=(Dictionary<string,object>)tool["inputSchema"];
                var props=(Dictionary<string,object>)schema["properties"];
                foreach(string required in (string[])schema["required"])
                    if(!a.ContainsKey(required)) throw new Exception("Missing argument: "+required);
                foreach(var arg in a) {
                    if(!props.ContainsKey(arg.Key)) throw new Exception("Unknown argument: "+arg.Key);
                    var type=(string)((Dictionary<string,object>)props[arg.Key])["type"];
                    if((type=="string" && !(arg.Value is string)) || (type=="boolean" && !(arg.Value is bool))) throw new Exception("Invalid argument: "+arg.Key);
                }
                var result=Send(ops[name],a);
                return Obj("content",new[]{Obj("type","text","text",Json.Serialize(result))},"isError",false);
            } catch(Exception e) { return Obj("content",new[]{Obj("type","text","text",e.Message)},"isError",true); }
        }
        throw new NotSupportedException();
    }
    static void Main() {
        Console.InputEncoding=new UTF8Encoding(false); Console.OutputEncoding=new UTF8Encoding(false);
        string line;
        while((line=Console.ReadLine())!=null) {
            object id=null;
            try {
                var req=Json.Deserialize<Dictionary<string,object>>(line);
                if(!req.ContainsKey("id")) continue;
                id=req["id"];
                var p=req.ContainsKey("params") ? req["params"] as Dictionary<string,object> : null;
                object result=Handle(Convert.ToString(req["method"]),p ?? new Dictionary<string,object>());
                Console.WriteLine(Json.Serialize(Obj("jsonrpc","2.0","id",id,"result",result)));
            } catch(Exception e) {
                Console.WriteLine(Json.Serialize(Obj("jsonrpc","2.0","id",id,"error",Obj("code",e is NotSupportedException ? -32601 : -32600,"message",e.Message))));
            }
        }
    }
}
