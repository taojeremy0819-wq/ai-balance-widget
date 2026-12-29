using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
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
        public const string AppVersion = "1.1.0";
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
                    throw new InvalidOperationException("Missing embedded installer payload: " + ResourceName);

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
                            throw new InvalidOperationException("Invalid archive path: " + rel);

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

        public static void RegisterUninstall(string targetDir, bool isZh)
        {
            string exe = Path.Combine(targetDir, "AIUsageWidget.exe");
            string uninstall = Path.Combine(targetDir, "Uninstall.exe");
            string icon = Path.Combine(targetDir, "app", "app.ico");
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(UninstallKey))
            {
                if (key == null) return;
                key.SetValue("DisplayName", isZh ? "AI 余额悬浮窗" : "AI Balance Widget");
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
        bool _isZh;
        readonly Label _lblTitle;
        readonly Label _lblSub;
        readonly Label _lblDir;
        readonly TextBox _txtDir;
        readonly Button _btnBrowse;
        readonly Button _btnLang;
        readonly CheckBox _chkDesktop;
        readonly CheckBox _chkStartMenu;
        readonly CheckBox _chkLaunch;
        readonly Label _lblStatus;
        readonly Button _btnInstall;
        readonly Button _btnCancel;

        public SetupForm()
        {
            try { _isZh = CultureInfo.CurrentUICulture.Name.StartsWith("zh", StringComparison.OrdinalIgnoreCase); }
            catch { _isZh = false; }

            ClientSize = new Size(510, 296);
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            BackColor = Color.FromArgb(24, 24, 27);
            ForeColor = Color.FromArgb(244, 244, 245);

            _lblTitle = new Label
            {
                Bounds = new Rectangle(24, 18, 370, 30),
                ForeColor = Color.FromArgb(244, 244, 245)
            };

            _btnLang = new Button
            {
                Bounds = new Rectangle(408, 18, 78, 28),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(228, 228, 231)
            };
            _btnLang.FlatAppearance.BorderColor = Color.FromArgb(63, 63, 70);
            _btnLang.Click += (s, e) => { _isZh = !_isZh; ApplyLanguage(); };

            _lblSub = new Label
            {
                Bounds = new Rectangle(24, 52, 462, 20),
                ForeColor = Color.FromArgb(161, 161, 170)
            };

            _lblDir = new Label
            {
                Bounds = new Rectangle(24, 84, 462, 20),
                ForeColor = Color.FromArgb(212, 212, 216)
            };

            string defaultDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs", "AIUsageWidget");

            _txtDir = new TextBox
            {
                Text = defaultDir,
                Bounds = new Rectangle(24, 108, 372, 26),
                BorderStyle = BorderStyle.FixedSingle,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };

            _btnBrowse = new Button
            {
                Bounds = new Rectangle(404, 106, 82, 28),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };
            _btnBrowse.FlatAppearance.BorderColor = Color.FromArgb(63, 63, 70);
            _btnBrowse.Click += OnBrowse;

            _chkDesktop = new CheckBox
            {
                Bounds = new Rectangle(24, 150, 280, 24),
                Checked = true,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            _chkStartMenu = new CheckBox
            {
                Bounds = new Rectangle(24, 178, 280, 24),
                Checked = true,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            _chkLaunch = new CheckBox
            {
                Bounds = new Rectangle(24, 206, 280, 24),
                Checked = true,
                ForeColor = Color.FromArgb(228, 228, 231)
            };

            _lblStatus = new Label
            {
                Text = "",
                Bounds = new Rectangle(24, 248, 260, 28),
                TextAlign = ContentAlignment.MiddleLeft,
                ForeColor = Color.FromArgb(161, 161, 170)
            };

            _btnInstall = new Button
            {
                Bounds = new Rectangle(294, 246, 102, 32),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(37, 99, 235),
                ForeColor = Color.White
            };
            _btnInstall.FlatAppearance.BorderSize = 0;
            _btnInstall.Click += OnInstall;

            _btnCancel = new Button
            {
                Bounds = new Rectangle(404, 246, 82, 32),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(39, 39, 42),
                ForeColor = Color.FromArgb(244, 244, 245)
            };
            _btnCancel.FlatAppearance.BorderColor = Color.FromArgb(63, 63, 70);
            _btnCancel.Click += (s, e) => Close();

            Controls.AddRange(new Control[]
            {
                _lblTitle, _btnLang, _lblSub, _lblDir, _txtDir, _btnBrowse,
                _chkDesktop, _chkStartMenu, _chkLaunch, _lblStatus, _btnInstall, _btnCancel
            });
            AcceptButton = _btnInstall;
            CancelButton = _btnCancel;

            ApplyLanguage();
        }

        string AppName { get { return _isZh ? "AI 余额悬浮窗" : "AI Balance Widget"; } }

        void ApplyLanguage()
        {
            string family = _isZh ? "Microsoft YaHei UI" : "Segoe UI";
            Font = new Font(family, 9f);
            _lblTitle.Font = new Font(family, 14f, FontStyle.Bold);
            _lblSub.Font = new Font(family, 8.25f);
            _lblDir.Font = new Font(family, 8.5f);
            _lblStatus.Font = new Font(family, 8f);
            _btnLang.Font = new Font("Segoe UI", 8.5f);

            Text = _isZh
                ? AppName + " v" + Program.AppVersion + " · 安装向导"
                : AppName + " v" + Program.AppVersion + " Setup";
            _lblTitle.Text = AppName;
            _btnLang.Text = _isZh ? "English" : "简体中文";
            _lblSub.Text = _isZh
                ? "版本 " + Program.AppVersion + " · 无需管理员权限 · 升级时自动保留配置与账号"
                : "Version " + Program.AppVersion + " · No admin required · Keeps existing settings & accounts";
            _lblDir.Text = _isZh ? "安装目录" : "Install directory";
            _btnBrowse.Text = _isZh ? "浏览…" : "Browse…";
            _chkDesktop.Text = _isZh ? "创建桌面快捷方式" : "Create desktop shortcut";
            _chkStartMenu.Text = _isZh ? "创建开始菜单快捷方式" : "Create Start Menu shortcut";
            _chkLaunch.Text = _isZh ? "安装完成后立即启动" : "Launch after installation";
            _btnInstall.Text = _isZh ? "立即安装" : "Install";
            _btnCancel.Text = _isZh ? "取消" : "Cancel";
        }

        void OnBrowse(object sender, EventArgs e)
        {
            using (var dlg = new FolderBrowserDialog())
            {
                dlg.Description = _isZh
                    ? "选择 AI 余额悬浮窗的安装目录"
                    : "Choose installation folder for AI Balance Widget";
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
                MessageBox.Show(this,
                    _isZh ? "请填写有效的安装目录。" : "Please enter a valid installation directory.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            _btnInstall.Enabled = false;
            _btnBrowse.Enabled = false;
            _btnLang.Enabled = false;
            _txtDir.Enabled = false;
            _lblStatus.Text = _isZh ? "正在安装，请稍候…" : "Installing, please wait…";
            Refresh();

            try
            {
                Program.StopRunningWidget();
                Program.ExtractPayload(targetDir);

                string exePath = Path.Combine(targetDir, "AIUsageWidget.exe");
                string iconPath = Path.Combine(targetDir, "app", "app.ico");

                if (_chkDesktop.Checked)
                {
                    string lnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), AppName + ".lnk");
                    Program.CreateShortcut(lnk, exePath, targetDir, iconPath, AppName);
                }
                if (_chkStartMenu.Checked)
                {
                    string lnk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), AppName + ".lnk");
                    Program.CreateShortcut(lnk, exePath, targetDir, iconPath, AppName);
                }

                Program.RegisterUninstall(targetDir, _isZh);
                _lblStatus.ForeColor = Color.FromArgb(74, 222, 128);
                _lblStatus.Text = _isZh ? "安装完成！" : "Installation complete!";

                if (_chkLaunch.Checked && File.Exists(exePath))
                {
                    Process.Start(new ProcessStartInfo
                    {
                        FileName = exePath,
                        WorkingDirectory = targetDir,
                        UseShellExecute = true
                    });
                }

                MessageBox.Show(this,
                    (_isZh ? "AI 余额悬浮窗已安装到：\n" : "AI Balance Widget has been installed to:\n") + targetDir,
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                Close();
            }
            catch (Exception ex)
            {
                _btnInstall.Enabled = true;
                _btnBrowse.Enabled = true;
                _btnLang.Enabled = true;
                _txtDir.Enabled = true;
                _lblStatus.ForeColor = Color.FromArgb(248, 113, 113);
                _lblStatus.Text = _isZh ? "安装失败" : "Installation failed";
                MessageBox.Show(this,
                    (_isZh ? "安装失败：" : "Installation failed: ") + ex.Message,
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}
