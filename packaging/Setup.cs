using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;
using Microsoft.Win32;

internal static class Setup {
    static readonly string Root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\KeyHarbor");
    static readonly string Menu = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Key Harbor.lnk");
    const string RegistryPath = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\KeyHarbor";
    const string Marker = ".keyharbor-install";
    static bool IsOwnedDirectory(string path) {
        try {
            var dir = new DirectoryInfo(path);
            if (!dir.Exists || (dir.Attributes & FileAttributes.ReparsePoint) != 0) return false;
            string marker = Path.Combine(path, Marker);
            return File.Exists(marker) &&
                (File.GetAttributes(marker) & FileAttributes.ReparsePoint) == 0 &&
                File.ReadAllText(marker).Trim() == "Key Harbor";
        } catch { return false; }
    }
    static bool ContainsReparsePoint(DirectoryInfo dir) {
        foreach (var entry in dir.GetFileSystemInfos()) {
            if ((entry.Attributes & FileAttributes.ReparsePoint) != 0) return true;
            var child = entry as DirectoryInfo;
            if (child != null && ContainsReparsePoint(child)) return true;
        }
        return false;
    }
    static void DeleteOwnedDirectory(string path) {
        if (!IsOwnedDirectory(path) || ContainsReparsePoint(new DirectoryInfo(path)))
            throw new IOException("설치 폴더의 소유 표시 또는 링크를 확인할 수 없습니다.");
        Directory.Delete(path, true);
    }
    static void CleanupOldInstallations() {
        string parent = Path.GetDirectoryName(Root);
        foreach (string path in Directory.GetDirectories(parent, "KeyHarbor*")) {
            string name = Path.GetFileName(path);
            if (!Regex.IsMatch(name, @"^KeyHarbor(?:\.(?:backup|stage)-[0-9a-f]{32}|-\d+\.\d+\.\d+)$", RegexOptions.IgnoreCase)) continue;
            if (IsOwnedDirectory(path)) {
                try { DeleteOwnedDirectory(path); }
                catch (IOException e) { Log(e.Message + " " + path); }
                catch (UnauthorizedAccessException e) { Log(e.Message + " " + path); }
            }
        }
    }
    static void Say(string message) { MessageBox.Show(message, "Key Harbor", MessageBoxButtons.OK, MessageBoxIcon.Information); }
    static void Log(string message) {
        try { File.AppendAllText(Path.Combine(Path.GetTempPath(), "KeyHarborInstall.log"), DateTime.Now.ToString("s") + " " + message + Environment.NewLine); } catch { }
    }
    static bool Confirm(string message) { return MessageBox.Show(message, "Key Harbor", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes; }
    static bool InstallOptions(out bool desktop) {
        desktop = false;
        using (var form = new Form()) {
            form.Text = "Key Harbor 설치";
            form.ClientSize = new System.Drawing.Size(380, 145);
            form.FormBorderStyle = FormBorderStyle.FixedDialog;
            form.StartPosition = FormStartPosition.CenterScreen;
            form.MaximizeBox = false;
            form.MinimizeBox = false;
            var label = new Label { Text = "현재 사용자 계정에 Key Harbor를 설치합니다.", Left = 16, Top = 16, Width = 350 };
            var check = new CheckBox { Text = "바탕화면에 바로가기 생성", Left = 16, Top = 48, Width = 330, Checked = false };
            var install = new Button { Text = "설치", Left = 192, Top = 99, Width = 80, DialogResult = DialogResult.OK };
            var cancel = new Button { Text = "취소", Left = 282, Top = 99, Width = 80, DialogResult = DialogResult.Cancel };
            form.Controls.AddRange(new Control[] { label, check, install, cancel });
            form.AcceptButton = install;
            form.CancelButton = cancel;
            if (form.ShowDialog() != DialogResult.OK) return false;
            desktop = check.Checked;
            return true;
        }
    }
    static bool Running() {
        // The launcher exits after starting the mapping process.
        try {
            using (var mutex = System.Threading.Mutex.OpenExisting(@"Local\KeyHarbor.Main." + Environment.UserName))
                return true;
        } catch (System.Threading.WaitHandleCannotBeOpenedException) { }
        foreach (var p in Process.GetProcessesByName("KeyHarbor")) {
            try {
                if (String.Equals(p.MainModule.FileName, Path.Combine(Root, "KeyHarbor.exe"), StringComparison.OrdinalIgnoreCase)) return true;
            } catch { } finally { p.Dispose(); }
        }
        return false;
    }
    delegate bool WindowVisitor(IntPtr hwnd, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(WindowVisitor visitor, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr GetProp(IntPtr hwnd, string name);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr hwnd, uint message, IntPtr wparam, IntPtr lparam);
    static void RequestInstalledExit() {
        string expected = Path.Combine(Root, @"app\AutoHotkey64.exe");
        EnumWindows(delegate(IntPtr hwnd, IntPtr data) {
            if (GetProp(hwnd, "KeyHarbor.MainWindow") == IntPtr.Zero) return true;
            uint pid;
            GetWindowThreadProcessId(hwnd, out pid);
            try {
                using (var process = Process.GetProcessById((int)pid)) {
                    if (!String.Equals(process.MainModule.FileName, expected, StringComparison.OrdinalIgnoreCase)) return true;
                    bool modern = GetProp(hwnd, "KeyHarbor.Modern") != IntPtr.Zero;
                    PostMessage(hwnd, modern ? 0x8051u : 0x10u, modern ? new IntPtr((long)pid) : IntPtr.Zero, IntPtr.Zero);
                }
            } catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
            return true;
        }, IntPtr.Zero);
    }
    static string DesktopLink() {
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "Key Harbor.lnk");
    }
    static string ShortcutTarget(string path) {
        Type type = Type.GetTypeFromProgID("WScript.Shell");
        object shell = Activator.CreateInstance(type);
        object link = type.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { path });
        return (string)link.GetType().InvokeMember("TargetPath", BindingFlags.GetProperty, null, link, null);
    }
    static void WriteShortcut(string path) {
        Type type = Type.GetTypeFromProgID("WScript.Shell");
        object shell = Activator.CreateInstance(type);
        object link = type.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { path });
        Type t = link.GetType();
        t.InvokeMember("TargetPath", BindingFlags.SetProperty, null, link, new object[] { Path.Combine(Root, "KeyHarbor.exe") });
        t.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, link, new object[] { Root });
        t.InvokeMember("IconLocation", BindingFlags.SetProperty, null, link, new object[] { Path.Combine(Root, "KeyHarbor.exe") + ",0" });
        t.InvokeMember("Save", BindingFlags.InvokeMethod, null, link, null);
    }
    static void Shortcut(bool createDesktop) {
        WriteShortcut(Menu);
        string desktop = DesktopLink();
        if (!createDesktop) {
            if (!File.Exists(desktop) || !String.Equals(ShortcutTarget(desktop), Path.Combine(Root, "KeyHarbor.exe"), StringComparison.OrdinalIgnoreCase)) return;
        }
        if (File.Exists(desktop) && !String.Equals(ShortcutTarget(desktop), Path.Combine(Root, "KeyHarbor.exe"), StringComparison.OrdinalIgnoreCase))
            throw new IOException("같은 이름의 다른 바로가기가 있어 덮어쓰지 않았습니다.");
        WriteShortcut(desktop);
        string target = Path.Combine(Root, "KeyHarbor.exe");
        if (!String.Equals(ShortcutTarget(desktop), target, StringComparison.OrdinalIgnoreCase))
            throw new IOException("바탕화면 바로가기를 확인할 수 없습니다.");
    }
    static void Register() {
        using (var key = Registry.CurrentUser.CreateSubKey(RegistryPath)) {
            key.SetValue("DisplayName", "Key Harbor");
            key.SetValue("DisplayVersion", "0.4.1");
            key.SetValue("InstallLocation", Root);
            key.SetValue("UninstallString", "\"" + Path.Combine(Root, "Uninstall.exe") + "\" --uninstall");
            key.SetValue("NoModify", 1, RegistryValueKind.DWord);
            key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
        }
    }
    static void Install(bool update, bool silent) {
        bool createDesktop = false;
        if (!update && !silent && !InstallOptions(out createDesktop)) return;
        if (update) for (int i = 0; i < 60 && Running(); i++) System.Threading.Thread.Sleep(250);
        if (Running()) throw new InvalidOperationException("Key Harbor를 종료한 후 다시 시도하세요.");
        if (Directory.Exists(Root) && !IsOwnedDirectory(Root))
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
            Shortcut(createDesktop);
            Register();
            CleanupOldInstallations();
        } finally {
            if (Directory.Exists(stage)) Directory.Delete(stage, true);
        }
        if (update || (!silent && Confirm("설치했습니다. 지금 실행할까요?")))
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
        if (File.Exists(DesktopLink()) && String.Equals(ShortcutTarget(DesktopLink()), Path.Combine(Root, "KeyHarbor.exe"), StringComparison.OrdinalIgnoreCase))
            File.Delete(DesktopLink());
        Registry.CurrentUser.DeleteSubKeyTree(RegistryPath, false);
        Say("Key Harbor를 제거했습니다. 사용자 설정은 보존됩니다.");
    }
    [STAThread]
    static int Main(string[] args) {
        try {
            if (args.Length > 0 && args[0] == "--verify") {
                using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("KeyHarborPayload.zip"))
                using (var zip = new ZipArchive(stream, ZipArchiveMode.Read)) {
                    foreach (string required in new[] { "KeyHarbor.exe", "app/Mapper.ahk", "app/AgentBridge.ahk", "app/StudioInteraction.ahk", "app/KeyHarborMcp.exe", "app/KeyHarborStudio.exe", "app/AutoHotkey64.exe",
                        "app/CheckUpdate.ps1", "app/Update.ps1", "app/UpdateConfig.ini", "app/COPYING-AutoHotkey-GPL-2.0.txt" }) {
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
            else {
                if (args.Length > 0 && args[0] == "--update-running") RequestInstalledExit();
                Install(args.Length > 0 && (args[0] == "--update" || args[0] == "--update-running"), args.Length > 0 && args[0] == "--install-silent");
            }
            return 0;
        } catch (Exception ex) {
            if (args.Length > 0 && args[0] == "--update-running") {
                Log(ex.ToString());
                return 1;
            }
            MessageBox.Show(ex.Message, "Key Harbor", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
