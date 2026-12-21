using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

internal static class Launcher {
    [STAThread]
    static int Main() {
        try {
            string root = AppDomain.CurrentDomain.BaseDirectory;
            string app = Path.Combine(root, "app");
            string engine = Path.Combine(app, "AutoHotkey64.exe");
            string script = Path.Combine(app, "Mapper.ahk");
            if (!File.Exists(engine) || !File.Exists(script))
                throw new FileNotFoundException("Key Harbor application files are missing.");
            var start = new ProcessStartInfo(engine, "\"" + script + "\"");
            start.WorkingDirectory = app;
            start.UseShellExecute = false;
            using (Process child = Process.Start(start)) {
                child.WaitForExit();
                return child.ExitCode;
            }
        } catch (Exception ex) {
            MessageBox.Show(ex.Message, "Key Harbor", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
