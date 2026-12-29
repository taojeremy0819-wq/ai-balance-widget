using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;
using System.Windows.Forms;

namespace AIUsageWidgetLauncher
{
    static class Program
    {
        static bool IsZh
        {
            get
            {
                try { return CultureInfo.CurrentUICulture.Name.StartsWith("zh", StringComparison.OrdinalIgnoreCase); }
                catch { return false; }
            }
        }

        [STAThread]
        static void Main(string[] args)
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;
            string scriptPath = Path.Combine(baseDir, "app", "Start-WorkBuddyEdition.ps1");
            if (!File.Exists(scriptPath))
            {
                string fallback = Path.Combine(baseDir, "Start-WorkBuddyEdition.ps1");
                if (File.Exists(fallback)) scriptPath = fallback;
            }
            if (!File.Exists(scriptPath))
            {
                ShowError(baseDir, IsZh
                    ? "未找到启动脚本：app\\Start-WorkBuddyEdition.ps1"
                    : "Startup script not found: app\\Start-WorkBuddyEdition.ps1");
                return;
            }

            string psExe = FindPowerShell();
            if (string.IsNullOrEmpty(psExe))
            {
                ShowError(baseDir, IsZh
                    ? "未找到 PowerShell（pwsh.exe 或 powershell.exe）。"
                    : "PowerShell (pwsh.exe or powershell.exe) not found.");
                return;
            }

            var sb = new StringBuilder();
            sb.Append("-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File ");
            sb.Append(QuoteArg(scriptPath));
            if (args != null)
            {
                foreach (string a in args)
                {
                    if (!string.IsNullOrEmpty(a))
                    {
                        sb.Append(' ');
                        sb.Append(QuoteArg(a));
                    }
                }
            }

            try
            {
                var psi = new ProcessStartInfo
                {
                    FileName = psExe,
                    Arguments = sb.ToString(),
                    WorkingDirectory = baseDir,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    WindowStyle = ProcessWindowStyle.Hidden
                };
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                ShowError(baseDir, (IsZh ? "启动失败：" : "Failed to launch: ") + ex.Message);
            }
        }

        static string FindPowerShell()
        {
            string pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
            string pwsh7 = Path.Combine(pf, "PowerShell", "7", "pwsh.exe");
            if (File.Exists(pwsh7)) return pwsh7;

            string winDir = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            string winPs = Path.Combine(winDir, "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
            if (File.Exists(winPs)) return winPs;

            return "powershell.exe";
        }

        static string QuoteArg(string value)
        {
            if (value == null) return "\"\"";
            if (value.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) return value;
            return "\"" + value.Replace("\\", "\\\\").Replace("\"", "\\\"") + "\"";
        }

        static void ShowError(string baseDir, string msg)
        {
            try
            {
                string logPath = Path.Combine(baseDir, "startup-error.log");
                File.WriteAllText(logPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + Environment.NewLine + msg, new UTF8Encoding(false));
            }
            catch { }
            MessageBox.Show(msg, IsZh ? "AI 余额悬浮窗" : "AI Balance Widget", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
