using System;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Management;
using System.Windows.Forms;
using Microsoft.Win32;

namespace AIUsageWidgetUninstaller
{
    static class Program
    {
        const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\AIUsageWidget";
        static readonly string[] ShortcutNames = { "AI 余额悬浮窗.lnk", "AI Balance Widget.lnk" };

        public static bool IsZh
        {
            get
            {
                try { return CultureInfo.CurrentUICulture.Name.StartsWith("zh", StringComparison.OrdinalIgnoreCase); }
                catch { return false; }
            }
        }

        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string installDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            using (var form = new UninstallForm(installDir))
            {
                Application.Run(form);
            }
        }

        public static void PerformUninstall(string installDir, bool purgeData)
        {
            StopRunningWidget();
            foreach (string name in ShortcutNames)
            {
                TryDeleteFile(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), name));
                TryDeleteFile(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), name));
                TryDeleteFile(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), name));
            }

            try
            {
                Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false);
            }
            catch { }

            if (purgeData)
            {
                string accountStore = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AIUsageWidget");
                TryDeleteDir(accountStore);
            }

            try
            {
                string appDir = Path.Combine(installDir, "app");
                TryDeleteDir(appDir);
                TryDeleteFile(Path.Combine(installDir, "AIUsageWidget.exe"));
                TryDeleteFile(Path.Combine(installDir, "README.md"));
                TryDeleteFile(Path.Combine(installDir, "README.zh-CN.md"));
                TryDeleteFile(Path.Combine(installDir, "README_WORKBUDDY.md"));
                TryDeleteFile(Path.Combine(installDir, "THIRD_PARTY_NOTICES.md"));
                TryDeleteFile(Path.Combine(installDir, "LICENSE"));
                TryDeleteFile(Path.Combine(installDir, "ai-install.json"));

                if (purgeData)
                {
                    TryDeleteDir(Path.Combine(installDir, "history"));
                    foreach (string name in new[] { "ai-config.json", "ai-state.json", "ai-last-cache.json", "ai-widget.log", "startup-error.log", "ai-history.jsonl", "ai-request-events.jsonl" })
                    {
                        TryDeleteFile(Path.Combine(installDir, name));
                    }
                }
            }
            catch { }

            string selfCleanup = purgeData
                ? string.Format("/c ping -n 2 127.0.0.1 >nul & rmdir /s /q \"{0}\"", installDir)
                : string.Format("/c ping -n 2 127.0.0.1 >nul & del /f /q \"{0}\" & rmdir \"{1}\"", Path.Combine(installDir, "Uninstall.exe"), installDir);

            try
            {
                Process.Start(new ProcessStartInfo
                {
                    FileName = "cmd.exe",
                    Arguments = selfCleanup,
                    CreateNoWindow = true,
                    UseShellExecute = false,
                    WindowStyle = ProcessWindowStyle.Hidden
                });
            }
            catch { }
        }

        static void StopRunningWidget()
        {
            int selfPid = Process.GetCurrentProcess().Id;
            try
            {
                using (var searcher = new ManagementObjectSearcher("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name = 'pwsh.exe' OR Name = 'powershell.exe'"))
                {
                    foreach (ManagementObject obj in searcher.Get())
                    {
                        int pid = Convert.ToInt32(obj["ProcessId"]);
                        if (pid == selfPid) continue;
                        string cmd = obj["CommandLine"] as string ?? "";
                        if (cmd.IndexOf("Start-WorkBuddyEdition", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            cmd.IndexOf("AiUsageWidget.ps1", StringComparison.OrdinalIgnoreCase) >= 0)
                        {
                            try { Process.GetProcessById(pid).Kill(); } catch { }
                        }
                    }
                }
            }
            catch { }
            System.Threading.Thread.Sleep(400);
        }

        static void TryDeleteFile(string path)
        {
            try { if (File.Exists(path)) File.Delete(path); } catch { }
        }

        static void TryDeleteDir(string path)
        {
            try { if (Directory.Exists(path)) Directory.Delete(path, true); } catch { }
        }
    }

    sealed class UninstallForm : Form
    {
        readonly string _installDir;
        readonly CheckBox _chkPurge;

        public UninstallForm(string installDir)
        {
            bool zh = Program.IsZh;
            _installDir = installDir;
            Text = zh ? "卸载 AI 余额悬浮窗" : "Uninstall AI Balance Widget";
            ClientSize = new Size(460, 192);
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Font = new Font(zh ? "Microsoft YaHei UI" : "Segoe UI", 9f);
            BackColor = Color.FromArgb(24, 24, 27);
            ForeColor = Color.FromArgb(244, 244, 245);

            var lblTitle = new Label
            {
                Text = zh ? "确定要卸载 AI 余额悬浮窗吗？" : "Uninstall AI Balance Widget?",
                Font = new Font(zh ? "Microsoft YaHei UI" : "Segoe UI", 10.5f, FontStyle.Bold),
                Bounds = new Rectangle(20, 18, 420, 26),
                ForeColor = Color.FromArgb(244, 244, 245)
            };

            var lblPath = new Label
            {
                Text = (zh ? "安装目录：" : "Install directory: ") + _installDir,
                Bounds = new Rectangle(20, 50, 420, 34),
                ForeColor = Color.FromArgb(161, 161, 170),
                Font = new Font(zh ? "Microsoft YaHei UI" : "Segoe UI", 8.25f)
            };

            _chkPurge = new CheckBox
            {
                Text = zh
                    ? "同时删除个人配置、历史记录与本地加密账号"
                    : "Also remove settings, history, and saved local encrypted accounts",
                Bounds = new Rectangle(20, 92, 420, 28),
                Checked = false,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            var btnUninstall = new Button
            {
                Text = zh ? "确认卸载" : "Uninstall",
                Bounds = new Rectangle(246, 140, 96, 32),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(220, 38, 38),
                ForeColor = Color.White
            };
            btnUninstall.FlatAppearance.BorderSize = 0;
            btnUninstall.Click += OnUninstallClick;

            var btnCancel = new Button
            {
                Text = zh ? "取消" : "Cancel",
                Bounds = new Rectangle(352, 140, 88, 32),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };
            btnCancel.FlatAppearance.BorderColor = Color.FromArgb(63, 63, 70);
            btnCancel.Click += (s, e) => Close();

            Controls.AddRange(new Control[] { lblTitle, lblPath, _chkPurge, btnUninstall, btnCancel });
            CancelButton = btnCancel;
        }

        void OnUninstallClick(object sender, EventArgs e)
        {
            bool zh = Program.IsZh;
            Program.PerformUninstall(_installDir, _chkPurge.Checked);
            MessageBox.Show(
                zh ? "卸载完成。" : "Uninstall complete.",
                zh ? "AI 余额悬浮窗" : "AI Balance Widget",
                MessageBoxButtons.OK,
                MessageBoxIcon.Information);
            Close();
        }
    }
}
