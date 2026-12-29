using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

namespace AIUsageWidgetInstaller
{
    static class Program
    {
        public const string AppName = "AI 余额悬浮窗";
        public const string AppVersion = "1.0.0";
        public const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\AIUsageWidget";
        public const string ResourceName = "AIUsageWidget.payload.zip";

        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            using (var form = new SetupForm())
            {
                Application.Run(form);
            }
        }

        public static void StopRunningWidget()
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
            System.Threading.Thread.Sleep(500);
        }

        public static List<string> ExtractPayload(string targetDir)
        {
            Directory.CreateDirectory(targetDir);
            var preserved = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
            {
                "ai-config.json",
                "ai-state.json",
                "ai-last-cache.json",
                "ai-widget.log",
                "startup-error.log",
                "ai-history.jsonl",
                "ai-request-events.jsonl"
            };

            var installedFiles = new List<string>();
            var asm = Assembly.GetExecutingAssembly();
            using (Stream stream = asm.GetManifestResourceStream(ResourceName))
            {
                if (stream == null)
                    throw new InvalidOperationException("安装包内部资源缺失：" + ResourceName);

                using (var archive = new ZipArchive(stream, ZipArchiveMode.Read))
                {
                    foreach (ZipArchiveEntry entry in archive.Entries)
                    {
                        string rel = entry.FullName.Replace('/', '\\').TrimStart('\\');
                        if (string.IsNullOrEmpty(rel) || rel.EndsWith("\\")) continue;

                        if (preserved.Contains(rel) || rel.StartsWith("history\\", StringComparison.OrdinalIgnoreCase))
                        {
                            continue;
                        }

                        string destPath = Path.GetFullPath(Path.Combine(targetDir, rel));
                        string rootPrefix = Path.GetFullPath(targetDir).TrimEnd('\\') + "\\";
                        if (!destPath.StartsWith(rootPrefix, StringComparison.OrdinalIgnoreCase))
                            throw new InvalidOperationException("非法安装路径：" + rel);

                        string parent = Path.GetDirectoryName(destPath);
                        if (!string.IsNullOrEmpty(parent)) Directory.CreateDirectory(parent);

                        using (Stream src = entry.Open())
                        using (FileStream dst = File.Create(destPath))
                        {
                            src.CopyTo(dst);
                        }
                        installedFiles.Add(rel);
                    }
                }
            }

            WriteInstallManifest(targetDir, installedFiles);
            return installedFiles;
        }

        static void WriteInstallManifest(string targetDir, List<string> files)
        {
            var sb = new StringBuilder();
            sb.AppendLine("{");
            sb.AppendFormat("  \"version\": \"{0}\",\r\n", AppVersion);
            sb.AppendFormat("  \"installedAt\": \"{0}\",\r\n", DateTimeOffset.Now.ToString("o"));
            sb.AppendFormat("  \"installDir\": \"{0}\",\r\n", EscapeJson(targetDir));
            sb.AppendLine("  \"layout\": \"root-exe-with-app-dir\",");
            sb.AppendLine("  \"files\": [");
            for (int i = 0; i < files.Count; i++)
            {
                string comma = (i == files.Count - 1) ? "" : ",";
                sb.AppendFormat("    \"{0}\"{1}\r\n", EscapeJson(files[i]), comma);
            }
            sb.AppendLine("  ]");
            sb.AppendLine("}");
            File.WriteAllText(Path.Combine(targetDir, "ai-install.json"), sb.ToString(), new UTF8Encoding(false));
        }

        static string EscapeJson(string s)
        {
            return (s ?? "").Replace("\\", "\\\\").Replace("\"", "\\\"");
        }

        public static void CreateShortcut(string lnkPath, string targetExe, string workDir, string iconPath, string desc)
        {
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            object shell = Activator.CreateInstance(shellType);
            object shortcut = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
            Type scType = shortcut.GetType();
            scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, shortcut, new object[] { targetExe });
            scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, shortcut, new object[] { workDir });
            scType.InvokeMember("Description", BindingFlags.SetProperty, null, shortcut, new object[] { desc });
            if (File.Exists(iconPath))
            {
                scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, shortcut, new object[] { iconPath + ",0" });
            }
            scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, shortcut, null);
            Marshal.FinalReleaseComObject(shortcut);
            Marshal.FinalReleaseComObject(shell);
        }

        public static void RegisterUninstall(string targetDir)
        {
            string exe = Path.Combine(targetDir, "AIUsageWidget.exe");
            string uninstall = Path.Combine(targetDir, "Uninstall.exe");
            string icon = Path.Combine(targetDir, "app", "app.ico");
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(UninstallKey))
            {
                if (key == null) return;
                key.SetValue("DisplayName", AppName);
                key.SetValue("DisplayVersion", AppVersion);
                key.SetValue("Publisher", "AI Balance Widget");
                key.SetValue("InstallLocation", targetDir);
                key.SetValue("DisplayIcon", File.Exists(icon) ? icon : exe);
                key.SetValue("UninstallString", "\"" + uninstall + "\"");
                key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                key.SetValue("URLInfoAbout", "https://github.com/taojeremy0819-wq/ai-balance-widget");
            }
        }
    }

    sealed class SetupForm : Form
    {
        readonly TextBox _txtDir;
        readonly CheckBox _chkDesktop;
        readonly CheckBox _chkStartMenu;
        readonly CheckBox _chkLaunch;
        readonly Button _btnInstall;
        readonly Button _btnBrowse;
        readonly Label _lblStatus;

        public SetupForm()
        {
            Text = Program.AppName + " v" + Program.AppVersion + " · 安装向导";
            ClientSize = new Size(500, 292);
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Font = new Font("Microsoft YaHei UI", 9f);
            BackColor = Color.FromArgb(24, 24, 27);
            ForeColor = Color.FromArgb(244, 244, 245);

            var lblTitle = new Label
            {
                Text = "AI 余额悬浮窗",
                Font = new Font("Microsoft YaHei UI", 14f, FontStyle.Bold),
                Bounds = new Rectangle(24, 18, 452, 30),
                ForeColor = Color.FromArgb(244, 244, 245)
            };

            var lblSub = new Label
            {
                Text = "版本 " + Program.AppVersion + " · 无需管理员权限 · 升级时自动保留个人配置与账号",
                Font = new Font("Microsoft YaHei UI", 8.25f),
                Bounds = new Rectangle(24, 52, 452, 20),
                ForeColor = Color.FromArgb(161, 161, 170)
            };

            var lblDir = new Label
            {
                Text = "安装目录",
                Font = new Font("Microsoft YaHei UI", 8.5f),
                Bounds = new Rectangle(24, 84, 452, 20),
                ForeColor = Color.FromArgb(212, 212, 216)
            };

            string defaultDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs", "AIUsageWidget");

            _txtDir = new TextBox
            {
                Text = defaultDir,
                Bounds = new Rectangle(24, 108, 368, 26),
                BorderStyle = BorderStyle.FixedSingle,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };

            _btnBrowse = new Button
            {
                Text = "浏览…",
                Bounds = new Rectangle(400, 106, 76, 28),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };
            _btnBrowse.FlatAppearance.BorderColor = Color.FromArgb(63, 63, 70);
            _btnBrowse.Click += OnBrowse;

            _chkDesktop = new CheckBox
            {
                Text = "创建桌面快捷方式",
                Bounds = new Rectangle(24, 148, 200, 24),
                Checked = true,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            _chkStartMenu = new CheckBox
            {
                Text = "创建开始菜单快捷方式",
                Bounds = new Rectangle(24, 176, 220, 24),
                Checked = true,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            _chkLaunch = new CheckBox
            {
                Text = "安装完成后立即启动",
                Bounds = new Rectangle(24, 204, 220, 24),
                Checked = true,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            _lblStatus = new Label
            {
                Text = "",
                Font = new Font("Microsoft YaHei UI", 8f),
                Bounds = new Rectangle(24, 244, 260, 28),
                TextAlign = ContentAlignment.MiddleLeft,
                ForeColor = Color.FromArgb(161, 161, 170)
            };

            _btnInstall = new Button
            {
                Text = "立即安装",
                Bounds = new Rectangle(288, 242, 98, 32),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(37, 99, 235),
                ForeColor = Color.White
            };
            _btnInstall.FlatAppearance.BorderSize = 0;
            _btnInstall.Click += OnInstall;

            var btnCancel = new Button
            {
                Text = "取消",
                Bounds = new Rectangle(394, 242, 82, 32),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };
            btnCancel.FlatAppearance.BorderColor = Color.FromArgb(63, 63, 70);
            btnCancel.Click += (s, e) => Close();

            Controls.AddRange(new Control[]
            {
                lblTitle, lblSub, lblDir, _txtDir, _btnBrowse,
                _chkDesktop, _chkStartMenu, _chkLaunch, _lblStatus, _btnInstall, btnCancel
            });
            AcceptButton = _btnInstall;
            CancelButton = btnCancel;
        }

        void OnBrowse(object sender, EventArgs e)
        {
            using (var dlg = new FolderBrowserDialog())
            {
                dlg.Description = "选择 AI 余额悬浮窗的安装目录";
                dlg.SelectedPath = _txtDir.Text;
                if (dlg.ShowDialog(this) == DialogResult.OK && !string.IsNullOrWhiteSpace(dlg.SelectedPath))
                {
                    _txtDir.Text = dlg.SelectedPath;
                }
            }
        }

        void OnInstall(object sender, EventArgs e)
        {
            string targetDir = (_txtDir.Text ?? "").Trim();
            if (string.IsNullOrEmpty(targetDir))
            {
                MessageBox.Show(this, "请填写有效的安装目录。", Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            _btnInstall.Enabled = false;
            _btnBrowse.Enabled = false;
            _txtDir.Enabled = false;
            _lblStatus.Text = "正在安装，请稍候…";
            Refresh();

            try
            {
                Program.StopRunningWidget();
                Program.ExtractPayload(targetDir);

                string exePath = Path.Combine(targetDir, "AIUsageWidget.exe");
                string iconPath = Path.Combine(targetDir, "app", "app.ico");

                if (_chkDesktop.Checked)
                {
                    string lnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Program.AppName + ".lnk");
                    Program.CreateShortcut(lnk, exePath, targetDir, iconPath, Program.AppName);
                }
                if (_chkStartMenu.Checked)
                {
                    string lnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), Program.AppName + ".lnk");
                    Program.CreateShortcut(lnk, exePath, targetDir, iconPath, Program.AppName);
                }

                Program.RegisterUninstall(targetDir);
                _lblStatus.ForeColor = Color.FromArgb(74, 222, 128);
                _lblStatus.Text = "安装完成！";

                if (_chkLaunch.Checked && File.Exists(exePath))
                {
                    Process.Start(new ProcessStartInfo
                    {
                        FileName = exePath,
                        WorkingDirectory = targetDir,
                        UseShellExecute = true
                    });
                }

                MessageBox.Show(this, "AI 余额悬浮窗已安装到：\n" + targetDir, Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                Close();
            }
            catch (Exception ex)
            {
                _btnInstall.Enabled = true;
                _btnBrowse.Enabled = true;
                _txtDir.Enabled = true;
                _lblStatus.ForeColor = Color.FromArgb(248, 113, 113);
                _lblStatus.Text = "安装失败";
                MessageBox.Show(this, "安装失败：" + ex.Message, Program.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}
