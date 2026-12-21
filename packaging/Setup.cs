using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;

internal static class Setup {
    static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\KeyHarbor");
    static readonly string Menu = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Key Harbor.lnk");
    const string RegistryPath = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\KeyHarbor";
    const string Marker = ".keyharbor-install";
    static void Say(string message) { MessageBox.Show(message, "Key Harbor", MessageBoxButtons.OK, MessageBoxIcon.Information); }
    static bool Confirm(string message) { return MessageBox.Show(message, "Key Harbor", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes; }
    static bool Running() {
        foreach (var p in Process.GetProcessesByName("KeyHarbor")) {
            try {
                if (String.Equals(p.MainModule.FileName, Path.Combine(Root, "KeyHarbor.exe"), StringComparison.OrdinalIgnoreCase)) return true;
            } catch { } finally { p.Dispose(); }
        }
        return false;
    }
    static void Shortcut() {
        Type type = Type.GetTypeFromProgID("WScript.Shell");
        object shell = Activator.CreateInstance(type);
        object link = type.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { Menu });
        Type t = link.GetType();
        t.InvokeMember("TargetPath", BindingFlags.SetProperty, null, link, new object[] { Path.Combine(Root, "KeyHarbor.exe") });
        t.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, link, new object[] { Root });
        t.InvokeMember("Save", BindingFlags.InvokeMethod, null, link, null);
    }
    static void Register() {
        using (var key = Registry.CurrentUser.CreateSubKey(RegistryPath)) {
            key.SetValue("DisplayName", "Key Harbor");
            key.SetValue("DisplayVersion", "0.3.1");
            key.SetValue("InstallLocation", Root);
            key.SetValue("UninstallString", "\"" + Path.Combine(Root, "Uninstall.exe") + "\" --uninstall");
            key.SetValue("NoModify", 1, RegistryValueKind.DWord);
            key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
        }
    }
    static void Install(bool update) {
        if (!update && !Confirm("Key Harbor를 현재 사용자 계정에 설치할까요?")) return;
        if (update) for (int i = 0; i < 20 && Running(); i++) System.Threading.Thread.Sleep(250);
        if (Running()) throw new InvalidOperationException("Key Harbor를 종료한 후 다시 시도하세요.");
        if (Directory.Exists(Root) && !File.Exists(Path.Combine(Root, Marker)))
            throw new InvalidOperationException("기존 폴더를 확인할 수 없어 설치를 중단했습니다.");
        Directory.CreateDirectory(Path.GetDirectoryName(Root));
        string stage = Root + ".stage-" + Guid.NewGuid().ToString("N");
        string backup = Root + ".backup-" + Guid.NewGuid().ToString("N");
        bool moved = false;
        try {
            Directory.CreateDirectory(stage);
            using (Stream resource = Assembly.GetExecutingAssembly().GetManifestResourceStream("KeyHarborPayload.zip"))
            using (var zip = new ZipArchive(resource, ZipArchiveMode.Read)) {
                foreach (var entry in zip.Entries) {
                    string target = Path.GetFullPath(Path.Combine(stage, entry.FullName));
                    if (!target.StartsWith(stage + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException("Invalid package path.");
                    if (String.IsNullOrEmpty(entry.Name)) { Directory.CreateDirectory(target); continue; }
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    using (var input = entry.Open())
                    using (var output = File.Create(target)) input.CopyTo(output);
                }
            }
            File.Copy(Assembly.GetExecutingAssembly().Location, Path.Combine(stage, "Uninstall.exe"));
            File.WriteAllText(Path.Combine(stage, Marker), "Key Harbor");
            if (Directory.Exists(Root)) { Directory.Move(Root, backup); moved = true; }
            try { Directory.Move(stage, Root); }
            catch { if (moved) Directory.Move(backup, Root); throw; }
            Shortcut();
            Register();
            if (moved) Directory.Delete(backup, true);
        } finally {
            if (Directory.Exists(stage)) Directory.Delete(stage, true);
        }
        if (!update && Confirm("설치했습니다. 지금 실행할까요?"))
            Process.Start(Path.Combine(Root, "KeyHarbor.exe"));
    }
    static void Uninstall() {
        if (!Confirm("Key Harbor를 제거할까요? 사용자 설정은 보존됩니다.")) return;
        if (Running()) throw new InvalidOperationException("Key Harbor를 종료한 후 다시 시도하세요.");
        string copy = Path.Combine(Path.GetTempPath(), "KeyHarbor-remove-" + Guid.NewGuid().ToString("N") + ".exe");
        File.Copy(Assembly.GetExecutingAssembly().Location, copy);
        Process.Start(copy, "--remove " + Process.GetCurrentProcess().Id);
    }
    static void Remove(int parent) {
        try { using (var p = Process.GetProcessById(parent)) p.WaitForExit(15000); } catch (ArgumentException) { }
        if (Running()) throw new InvalidOperationException("Key Harbor is still running.");
        if (!File.Exists(Path.Combine(Root, Marker))) throw new InvalidOperationException("Installation marker missing.");
        Directory.Delete(Root, true);
        if (File.Exists(Menu)) File.Delete(Menu);
        Registry.CurrentUser.DeleteSubKeyTree(RegistryPath, false);
        Say("Key Harbor를 제거했습니다. 사용자 설정은 보존됩니다.");
    }
    [STAThread]
    static int Main(string[] args) {
        try {
            if (args.Length > 0 && args[0] == "--verify") {
                using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("KeyHarborPayload.zip"))
                using (var zip = new ZipArchive(stream, ZipArchiveMode.Read)) {
                    foreach (string required in new[] { "KeyHarbor.exe", "app/Mapper.ahk", "app/AutoHotkey64.exe" }) {
                        bool found = false;
                        foreach (var entry in zip.Entries)
                            if (entry.FullName.Replace('\\', '/') == required) found = true;
                        if (!found) return 2;
                    }
                }
                return 0;
            }
            if (args.Length >= 2 && args[0] == "--remove") Remove(Int32.Parse(args[1]));
            else if (args.Length > 0 && args[0] == "--uninstall") Uninstall();
            else Install(args.Length > 0 && args[0] == "--update");
            return 0;
        } catch (Exception ex) {
            MessageBox.Show(ex.Message, "Key Harbor", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
