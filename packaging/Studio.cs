using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;

internal class Studio : Application {
    static EventWaitHandle signal;
    static Mutex singleton;
    static Process engine;
    static string bridge;
    Window window;
    StackPanel content, side;
    TextBlock footer;
    Button keyboardNav, mouseNav;
    Dictionary<string, Dictionary<string,string>> state;
    string page = "mouse";
    bool busy;
    static Brush Color(string hex) { return (Brush)new BrushConverter().ConvertFromString("#" + hex); }
    static Dictionary<string, Dictionary<string,string>> Parse(string text) {
        var result = new Dictionary<string, Dictionary<string,string>>(StringComparer.OrdinalIgnoreCase);
        Dictionary<string,string> section = null;
        foreach (string raw in text.TrimStart('\uFEFF').Split('\n')) {
            string line = raw.Trim();
            if (line.StartsWith("[") && line.EndsWith("]")) {
                string name = line.Substring(1,line.Length-2);
                if (!result.TryGetValue(name,out section)) {
                    section = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
                    result[name] = section;
                }
            } else if (section != null) {
                int i = line.IndexOf('=');
                if (i > 0) section[line.Substring(0,i)] = line.Substring(i+1);
            }
        }
        return result;
    }
    static string Value(Dictionary<string,Dictionary<string,string>> data,string section,string key,string fallback) {
        Dictionary<string,string> s;
        string v;
        return data.TryGetValue(section,out s) && s.TryGetValue(key,out v) ? v : fallback;
    }
    static Dictionary<string,Dictionary<string,string>> Request(string op, Dictionary<string,string> fields) {
        Directory.CreateDirectory(bridge);
        string id = Guid.NewGuid().ToString("N");
        string path = Path.Combine(bridge,id);
        var text = new StringBuilder("[Request]\r\nOperation=" + op + "\r\nExpires=" + DateTime.UtcNow.AddSeconds(25).ToString("yyyyMMddHHmmss") + "\r\n");
        if (fields != null) foreach (var p in fields) {
            if (p.Value.IndexOfAny(new char[]{'\r','\n'}) >= 0) throw new Exception("잘못된 입력입니다.");
            text.Append(p.Key).Append('=').Append(p.Value).Append("\r\n");
        }
        File.WriteAllText(path+".tmp",text.ToString(),Encoding.Unicode);
        File.Move(path+".tmp",path+".req");
        for (int i=0;i<250;i++) {
            if (File.Exists(path+".res")) {
                try {
                    var response = Parse(File.ReadAllText(path+".res",Encoding.Unicode));
                    if (Value(response,"Result","Status","") != "ok")
                        throw new Exception(Value(response,"Result","Error","요청을 처리하지 못했습니다."));
                    return response;
                } finally { try { File.Delete(path+".res"); } catch {} }
            }
            Thread.Sleep(100);
        }
        throw new Exception("백그라운드 엔진의 응답이 없습니다. 앱을 다시 실행하세요.");
    }
    static Dictionary<string,string> Fields(params string[] pairs) {
        var d = new Dictionary<string,string>();
        for (int i=0;i<pairs.Length;i+=2) d[pairs[i]]=pairs[i+1];
        return d;
    }
    [STAThread]
    static void Main(string[] args) {
        if (args.Length == 2 && args[0] == "--self-test") {
          try {
            var test = new Studio();
            test.InitializeWindow();
            test.state = Parse("[Result]\nVertical=1\nHorizontal=0\nSpeed=100\nWheelActive=1\nMappingMode=off\nProfile=test\n[Profile:test]\nName=Test\n[Keys]\n1E=A\n30=B\n[Rules]\n1E=30\n");
            test.Render();
            if (test.content.Children.Count < 4) throw new Exception("Mouse page failed");
            test.page = "keyboard";
            test.Render();
            if (test.content.Children.Count < 5) throw new Exception("Keyboard page failed");
            test.window.Close();
            File.WriteAllText(args[1],"passed");
          } catch (Exception e) {
            File.WriteAllText(args[1],e.ToString());
            Environment.ExitCode=1;
          }
            return;
        }
        if (args.Length != 1) return;
        int pid;
        if (!Int32.TryParse(args[0],out pid)) return;
        bool created;
        singleton = new Mutex(true,@"Local\KeyHarbor.Studio."+Environment.UserName,out created);
        if (!created) {
            try { using (var e=EventWaitHandle.OpenExisting(@"Local\KeyHarbor.Studio.Show."+Environment.UserName)) e.Set(); } catch {}
            return;
        }
        signal = new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\KeyHarbor.Studio.Show."+Environment.UserName);
        try { engine = Process.GetProcessById(pid); } catch { return; }
        bridge = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),@"KeyHarbor\AgentBridge");
        var app = new Studio();
        app.InitializeWindow();
        engine.EnableRaisingEvents = true;
        engine.Exited += delegate { app.Dispatcher.BeginInvoke(new Action(delegate { app.Shutdown(); })); };
        if (engine.HasExited) return;
        ThreadPool.RegisterWaitForSingleObject(signal,delegate {
            app.Dispatcher.BeginInvoke(new Action(delegate {
                if (app.window.WindowState == WindowState.Minimized) app.window.WindowState=WindowState.Normal;
                app.window.Show(); app.window.Activate();
            }));
        },null,Timeout.Infinite,false);
        app.Run(app.window);
        signal.Dispose(); singleton.Dispose();
    }
    static Style buttonStyle;
    static void Styles() {
        string xaml = @"<Style xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'
          xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml' TargetType='{x:Type Button}'>
          <Setter Property='Foreground' Value='#22324A'/><Setter Property='Background' Value='#E8EDF5'/>
          <Setter Property='BorderThickness' Value='0'/><Setter Property='Padding' Value='16,10'/>
          <Setter Property='Cursor' Value='Hand'/><Setter Property='FontSize' Value='14'/>
          <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type Button}'>
            <Border x:Name='surface' Background='{TemplateBinding Background}' CornerRadius='10' Padding='{TemplateBinding Padding}'>
             <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/>
            </Border>
            <ControlTemplate.Triggers>
             <Trigger Property='IsMouseOver' Value='True'><Setter TargetName='surface' Property='Opacity' Value='0.80'/></Trigger>
             <Trigger Property='IsPressed' Value='True'><Setter TargetName='surface' Property='Opacity' Value='0.65'/></Trigger>
             <Trigger Property='IsEnabled' Value='False'><Setter TargetName='surface' Property='Opacity' Value='0.45'/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate></Setter.Value></Setter></Style>";
        buttonStyle = (Style)XamlReader.Parse(xaml);
    }
    TextBlock Text(string text,int size,string color,bool bold) {
        var t = new TextBlock { Text=text, FontSize=size, Foreground=Color(color), TextWrapping=TextWrapping.Wrap };
        if (bold) t.FontWeight=FontWeights.SemiBold;
        return t;
    }
    Button Button(string label, string bg, string fg, Action action) {
        var b = new Button { Content=label, Style=buttonStyle, Background=Color(bg), Foreground=Color(fg), Margin=new Thickness(0,4,8,4) };
        b.Click += delegate { if (!busy) action(); };
        return b;
    }
    void InitializeWindow() {
        Styles();
        window = new Window { Title="Key Harbor", Width=980, Height=740, MinWidth=760, MinHeight=580,
          Background=Color("F5F6FA"), FontFamily=new FontFamily("Segoe UI"), WindowStartupLocation=WindowStartupLocation.CenterScreen };
        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width=new GridLength(205) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width=new GridLength(1,GridUnitType.Star) });
        var rail = new Border { Background=Color("18243A"), Padding=new Thickness(18,25,18,20) };
        side=new StackPanel(); rail.Child=side;
        side.Children.Add(Text("Key Harbor",24,"FFFFFF",true));
        var sub=Text("설정 스튜디오",13,"A7B7CF",false); sub.Margin=new Thickness(0,2,0,32); side.Children.Add(sub);
        mouseNav=Button("마우스","31415C","FFFFFF",delegate { page="mouse"; Render(); });
        keyboardNav=Button("키보드","31415C","FFFFFF",delegate { page="keyboard"; Render(); });
        side.Children.Add(mouseNav); side.Children.Add(keyboardNav);
        var exit=Button("완전 종료","31415C","DDE6F5",delegate {
            if (MessageBox.Show(window,"키 매핑과 마우스 반전을 모두 종료할까요?","Key Harbor",MessageBoxButton.YesNo)==MessageBoxResult.Yes)
                Act("ui_exit",null,true);
        });
        exit.Margin=new Thickness(0,30,0,0); side.Children.Add(exit);
        grid.Children.Add(rail);
        var main=new Grid(); Grid.SetColumn(main,1);
        main.RowDefinitions.Add(new RowDefinition { Height=new GridLength(1,GridUnitType.Star) });
        main.RowDefinitions.Add(new RowDefinition { Height=GridLength.Auto });
        var scroll=new ScrollViewer { VerticalScrollBarVisibility=ScrollBarVisibility.Auto };
        content=new StackPanel { Margin=new Thickness(32,26,32,20) };
        scroll.Content=content; main.Children.Add(scroll);
        footer=Text("연결 중…",13,"53637A",false); footer.Margin=new Thickness(32,8,24,15);
        Grid.SetRow(footer,1); main.Children.Add(footer); grid.Children.Add(main);
        window.Content=grid;
        window.Loaded += delegate { Act("ui_state",null,false); };
    }
    void Act(string op,Dictionary<string,string> fields,bool exit) {
        if (busy) return;
        busy=true; footer.Text="적용 중…";
        Task.Factory.StartNew(delegate {
            if (op != "ui_state") Request(op,fields);
            if (exit) return (Dictionary<string,Dictionary<string,string>>)null;
            return Request("ui_state",null);
        }).ContinueWith(t => Dispatcher.BeginInvoke(new Action(delegate {
            busy=false;
            if (t.IsFaulted) { footer.Text=t.Exception.GetBaseException().Message; return; }
            if (exit) { Shutdown(); return; }
            state=t.Result; Render(); footer.Text="백그라운드 엔진 연결됨 · 설정 동기화 완료";
        })));
    }
    Border Card(StackPanel panel) {
        var b=new Border { Background=Color("FFFFFF"), CornerRadius=new CornerRadius(16), Padding=new Thickness(20), Margin=new Thickness(0,0,0,14), Child=panel };
        content.Children.Add(b); return b;
    }
    StackPanel CardPanel(string title,string description) {
        var p=new StackPanel();
        p.Children.Add(Text(title,18,"22324A",true));
        var d=Text(description,13,"62718A",false); d.Margin=new Thickness(0,4,0,12); p.Children.Add(d);
        Card(p); return p;
    }
    void Render() {
        if (state==null) return;
        content.Children.Clear();
        mouseNav.Background=Color(page=="mouse" ? "168578":"31415C");
        keyboardNav.Background=Color(page=="keyboard" ? "168578":"31415C");
        string mode=Value(state,"Result","MappingMode","off");
        var title=Text(page=="mouse" ? "마우스" : "키보드 매핑",30,"18243A",true);
        content.Children.Add(title);
        var description=Text(page=="mouse" ? "스크롤 방향과 속도를 조정합니다." : "프로필과 키 동작을 관리합니다.",15,"62718A",false);
        description.Margin=new Thickness(0,4,0,22); content.Children.Add(description);
        if (page=="mouse") RenderMouse(); else RenderKeyboard(mode);
    }
    void RenderMouse() {
        bool vertical=Value(state,"Result","Vertical","0")=="1";
        bool horizontal=Value(state,"Result","Horizontal","0")=="1";
        int speed=100; Int32.TryParse(Value(state,"Result","Speed","100"),out speed);
        var p=CardPanel("스크롤 방향","변경 사항은 저장하면 즉시 적용됩니다.");
        var v=new CheckBox { Content="세로 스크롤 반전", IsChecked=vertical, FontSize=16, Margin=new Thickness(0,8,0,10) };
        var h=new CheckBox { Content="가로 스크롤 반전", IsChecked=horizontal, FontSize=16, Margin=new Thickness(0,8,0,8) };
        p.Children.Add(v); p.Children.Add(h);
        var s=CardPanel("스크롤 속도","기본 속도는 100%입니다.");
        var label=Text(speed+"%",22,"168578",true); s.Children.Add(label);
        var slider=new Slider { Minimum=25, Maximum=200, TickFrequency=25, IsSnapToTickEnabled=true, Value=speed, Margin=new Thickness(0,12,0,8) };
        slider.ValueChanged += delegate { label.Text=((int)slider.Value)+"%"; }; s.Children.Add(slider);
        var row=new WrapPanel();
        row.Children.Add(Button("기본값","E8EDF5","22324A",delegate { v.IsChecked=false; h.IsChecked=false; slider.Value=100; }));
        row.Children.Add(Button("설정 저장","168578","FFFFFF",delegate {
            Act("ui_mouse",Fields("Vertical",v.IsChecked==true?"1":"0","Horizontal",h.IsChecked==true?"1":"0","Speed",((int)slider.Value).ToString()),false);
        })); s.Children.Add(row);
        string active=Value(state,"Result","WheelActive","0")=="1" ? "마우스 엔진 활성 · 창을 닫아도 계속 적용됩니다." : "마우스 엔진이 비활성 상태입니다. 앱을 다시 실행하세요.";
        var status=Text(active,13,"168578",true); status.Margin=new Thickness(0,2,0,0); content.Children.Add(status);
    }
    class Item {
        public string Id, Name;
        public override string ToString() { return Name; }
        public Item(string id,string name) { Id=id; Name=name; }
    }
    void RenderKeyboard(string mode) {
        var p=CardPanel("프로필","사용할 프로필과 매핑 상태를 선택합니다.");
        var profiles=new ComboBox { MinWidth=220, FontSize=15, Margin=new Thickness(0,4,0,8) };
        string current=Value(state,"Result","Profile","");
        foreach (var section in state.Keys) if (section.StartsWith("Profile:",StringComparison.OrdinalIgnoreCase)) {
            string id=section.Substring(8);
            var item=new Item(id,Value(state,section,"Name",id));
            profiles.Items.Add(item); if (id==current) profiles.SelectedItem=item;
        }
        profiles.SelectionChanged += delegate {
            var item=profiles.SelectedItem as Item;
            if (item!=null && item.Id!=current) Act("select",Fields("Profile",item.Id),false);
        };
        p.Children.Add(profiles);
        var name=new TextBox { Text=Value(state,"Profile:"+current,"Name",""), FontSize=14, Padding=new Thickness(8), Margin=new Thickness(0,4,0,8) };
        var user=new TextBox { Text=Value(state,"Profile:"+current,"User","로컬 사용자"), FontSize=14, Padding=new Thickness(8), Margin=new Thickness(0,4,0,8) };
        p.Children.Add(Text("프로필 이름",13,"53637A",true)); p.Children.Add(name);
        p.Children.Add(Text("사용자 이름",13,"53637A",true)); p.Children.Add(user);
        var profileActions=new WrapPanel();
        profileActions.Children.Add(Button("이름 저장","E8EDF5","22324A",delegate {
            if (!String.IsNullOrWhiteSpace(name.Text) && !String.IsNullOrWhiteSpace(user.Text))
                Act("rename",Fields("Profile",current,"Name",name.Text,"User",user.Text),false);
        }));
        profileActions.Children.Add(Button("새 프로필 만들기","E8EDF5","22324A",delegate {
            if (!String.IsNullOrWhiteSpace(name.Text) && !String.IsNullOrWhiteSpace(user.Text))
                Act("create",Fields("Name",name.Text,"User",user.Text),false);
        }));
        p.Children.Add(profileActions);
        var row=new WrapPanel();
        row.Children.Add(Button(mode=="off"?"전역 매핑 시작":"매핑 중지","168578","FFFFFF",delegate {
            if (mode=="off") Act("start",Fields("Scope","global","Persist","false"),false);
            else Act("stop",null,false);
        })); p.Children.Add(row);
        p.Children.Add(Text(mode=="off"?"매핑 꺼짐":"매핑 활성: "+mode,13,"53637A",false));
        var edit=CardPanel("키 동작","입력 키와 출력 키를 골라 규칙을 저장합니다. 편집하면 매핑이 일시 중지됩니다.");
        var keys=new List<Item>();
        if (state.ContainsKey("Keys")) foreach (var kv in state["Keys"]) keys.Add(new Item(kv.Key,kv.Value+"  ·  "+kv.Key));
        var source=new ComboBox { FontSize=14, Margin=new Thickness(0,4,0,8) };
        var target=new ComboBox { FontSize=14, Margin=new Thickness(0,4,0,8) };
        foreach (var item in keys) { source.Items.Add(item); target.Items.Add(item); }
        target.Items.Add(new Item("BLOCK","비활성")); target.Items.Add(new Item("HANGUL","한/영")); target.Items.Add(new Item("START","시작 대체"));
        if (state.ContainsKey("Rules")) foreach (var rule in state["Rules"]) {
            if (rule.Key.Contains("+")) source.Items.Add(new Item(rule.Key,rule.Key+" · 조합"));
            if (rule.Value.Contains("+")) target.Items.Add(new Item(rule.Value,rule.Value+" · 조합"));
        }
        source.SelectedIndex=0; target.SelectedIndex=0;
        edit.Children.Add(Text("입력 키",13,"53637A",true)); edit.Children.Add(source);
        edit.Children.Add(Text("출력 동작",13,"53637A",true)); edit.Children.Add(target);
        var buttons=new WrapPanel();
        buttons.Children.Add(Button("규칙 저장","168578","FFFFFF",delegate {
            var a=source.SelectedItem as Item; var b=target.SelectedItem as Item;
            if (a!=null && b!=null) Act("set",Fields("Source",a.Id,"Action",b.Id),false);
        }));
        buttons.Children.Add(Button("규칙 삭제","E8EDF5","22324A",delegate {
            var a=source.SelectedItem as Item; if (a!=null) Act("remove",Fields("Source",a.Id),false);
        }));
        edit.Children.Add(buttons);
        var list=CardPanel("저장된 규칙","프로필의 기본 키 규칙입니다.");
        if (state.ContainsKey("Rules")) foreach (var rule in state["Rules"])
            list.Children.Add(Text(rule.Key+"   →   "+rule.Value,14,"334762",false));
    }
}
