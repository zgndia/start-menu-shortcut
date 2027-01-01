using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Security.Principal;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Start Menu Shortcut")]
[assembly: AssemblyDescription("Windows right-click context menu tool to create Start Menu shortcuts for .exe files.")]
[assembly: AssemblyProduct("Start Menu Shortcut")]
[assembly: AssemblyCompany("zgndia")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

namespace StartMenuShortcut
{
    internal static class Program
    {
        private const string AppTitle = "Start Menu Shortcut";
        private const string AppVersion = "1.0.0";
        private const string ShellKeyPath = @"Software\Classes\exefile\shell";
        private const string UninstallKeyPath = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\StartMenuShortcut";
        private const string CurrentUserVerbKey = "StartMenuShortcut.CurrentUser";
        private const string AllUsersVerbKey = "StartMenuShortcut.AllUsers";
        private const string CurrentUserLabel = "Create Start Menu shortcut (Current User)";
        private const string AllUsersLabel = "Create Start Menu shortcut (All Users)";
        private const string InstallFolderName = "StartMenuShortcut";
        private const string InstallExeName = "StartMenuShortcut.exe";
        private const uint SHCNE_ASSOCCHANGED = 0x08000000;
        private const uint SHCNF_IDLIST = 0x0000;
        private const int ERROR_CANCELLED = 1223;
        internal const int MaxDescriptionLength = 259;

        internal static string GetInstallDir()
        {
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return Path.Combine(localAppData, "Programs", InstallFolderName);
        }

        internal static string GetInstallExePath()
        {
            return Path.Combine(GetInstallDir(), InstallExeName);
        }

        [STAThread]
        private static int Main(string[] args)
        {
            EnableDpiAwareness();
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            try
            {
                if (args == null || args.Length == 0)
                {
                    return RunInteractiveToggle();
                }

                bool install = false;
                bool uninstall = false;
                bool userScope = false;
                bool allUsersScope = false;
                bool force = false;
                bool quiet = false;
                string targetExe = null;
                string outDir = null;

                for (int i = 0; i < args.Length; i++)
                {
                    string arg = args[i];
                    if (string.Equals(arg, "--install", StringComparison.OrdinalIgnoreCase))
                    {
                        install = true;
                    }
                    else if (string.Equals(arg, "--uninstall", StringComparison.OrdinalIgnoreCase))
                    {
                        uninstall = true;
                    }
                    else if (string.Equals(arg, "--user", StringComparison.OrdinalIgnoreCase))
                    {
                        userScope = true;
                        if (i + 1 < args.Length)
                        {
                            targetExe = args[++i];
                        }
                    }
                    else if (string.Equals(arg, "--all-users", StringComparison.OrdinalIgnoreCase))
                    {
                        allUsersScope = true;
                        if (i + 1 < args.Length)
                        {
                            targetExe = args[++i];
                        }
                    }
                    else if (string.Equals(arg, "--force", StringComparison.OrdinalIgnoreCase))
                    {
                        force = true;
                    }
                    else if (string.Equals(arg, "--quiet", StringComparison.OrdinalIgnoreCase))
                    {
                        quiet = true;
                    }
                    else if (string.Equals(arg, "--out-dir", StringComparison.OrdinalIgnoreCase))
                    {
                        if (i + 1 >= args.Length)
                        {
                            return Fail("Missing directory path after --out-dir.", quiet, 1);
                        }
                        outDir = args[++i];
                    }
                    else
                    {
                        return Fail(string.Format("Unknown argument: {0}", arg), quiet, 1);
                    }
                }

                int modeCount = 0;
                if (install) modeCount++;
                if (uninstall) modeCount++;
                if (userScope) modeCount++;
                if (allUsersScope) modeCount++;

                if (modeCount != 1)
                {
                    return Fail("Specify exactly one of: --install, --uninstall, --user <exe>, or --all-users <exe>.", quiet, 1);
                }

                if (install)
                {
                    return Install(quiet);
                }

                if (uninstall)
                {
                    return Uninstall(quiet);
                }

                return CreateShortcutCommand(targetExe, allUsersScope, outDir, force, quiet);
            }
            catch (Exception ex)
            {
                bool quietFallback = HasArg(args, "--quiet");
                return Fail(ex.Message, quietFallback, 1);
            }
        }

        internal static bool HasArg(string[] args, string flag)
        {
            if (args == null)
            {
                return false;
            }
            for (int i = 0; i < args.Length; i++)
            {
                if (string.Equals(args[i], flag, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }
            return false;
        }

        private static int RunInteractiveToggle()
        {
            if (IsInstalled())
            {
                DialogResult result = MessageBox.Show(
                    "Start Menu Shortcut is currently installed.\r\n\r\nDo you want to uninstall the .exe right-click options?",
                    AppTitle,
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question);
                if (result == DialogResult.Yes)
                {
                    return Uninstall(false);
                }
                return 0;
            }
            else
            {
                DialogResult result = MessageBox.Show(
                    "Install right-click context menu options for .exe files?\r\n\r\n" +
                    "  - " + CurrentUserLabel + "\r\n" +
                    "  - " + AllUsersLabel,
                    AppTitle,
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question);
                if (result == DialogResult.Yes)
                {
                    return Install(false);
                }
                return 0;
            }
        }

        private static bool IsInstalled()
        {
            using (RegistryKey shellKey = Registry.CurrentUser.OpenSubKey(ShellKeyPath, false))
            {
                if (shellKey == null)
                {
                    return false;
                }
                using (RegistryKey currentUserKey = shellKey.OpenSubKey(CurrentUserVerbKey, false))
                using (RegistryKey allUsersKey = shellKey.OpenSubKey(AllUsersVerbKey, false))
                {
                    return currentUserKey != null && allUsersKey != null;
                }
            }
        }

        private static int Install(bool quiet)
        {
            string installDir = GetInstallDir();
            string installExePath = GetInstallExePath();
            string currentExePath = Path.GetFullPath(Assembly.GetExecutingAssembly().Location);
            string targetExePath = Path.GetFullPath(installExePath);

            Directory.CreateDirectory(installDir);

            if (!string.Equals(currentExePath, targetExePath, StringComparison.OrdinalIgnoreCase))
            {
                File.Copy(currentExePath, targetExePath, true);
            }

            string currentUserKeyPath = ShellKeyPath + "\\" + CurrentUserVerbKey;
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(currentUserKeyPath))
            {
                if (key == null)
                {
                    throw new InvalidOperationException("Failed to create registry key: HKCU\\" + currentUserKeyPath);
                }
                key.SetValue("", CurrentUserLabel, RegistryValueKind.String);
                using (RegistryKey cmdKey = key.CreateSubKey("command"))
                {
                    if (cmdKey == null)
                    {
                        throw new InvalidOperationException("Failed to create command subkey for " + CurrentUserVerbKey);
                    }
                    cmdKey.SetValue("", string.Format("\"{0}\" --user \"%1\"", targetExePath), RegistryValueKind.String);
                }
            }

            string allUsersKeyPath = ShellKeyPath + "\\" + AllUsersVerbKey;
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(allUsersKeyPath))
            {
                if (key == null)
                {
                    throw new InvalidOperationException("Failed to create registry key: HKCU\\" + allUsersKeyPath);
                }
                key.SetValue("", AllUsersLabel, RegistryValueKind.String);
                key.SetValue("HasLUAShield", "", RegistryValueKind.String);
                using (RegistryKey cmdKey = key.CreateSubKey("command"))
                {
                    if (cmdKey == null)
                    {
                        throw new InvalidOperationException("Failed to create command subkey for " + AllUsersVerbKey);
                    }
                    cmdKey.SetValue("", string.Format("\"{0}\" --all-users \"%1\"", targetExePath), RegistryValueKind.String);
                }
            }

            using (RegistryKey uninstallKey = Registry.CurrentUser.CreateSubKey(UninstallKeyPath))
            {
                if (uninstallKey == null)
                {
                    throw new InvalidOperationException("Failed to create registry key: HKCU\\" + UninstallKeyPath);
                }
                uninstallKey.SetValue("DisplayName", AppTitle, RegistryValueKind.String);
                uninstallKey.SetValue("DisplayVersion", AppVersion, RegistryValueKind.String);
                uninstallKey.SetValue("Publisher", "zgndia", RegistryValueKind.String);
                uninstallKey.SetValue("InstallLocation", installDir, RegistryValueKind.String);
                uninstallKey.SetValue("DisplayIcon", targetExePath, RegistryValueKind.String);
                uninstallKey.SetValue("UninstallString", string.Format("\"{0}\" --uninstall", targetExePath), RegistryValueKind.String);
                uninstallKey.SetValue("QuietUninstallString", string.Format("\"{0}\" --uninstall --quiet", targetExePath), RegistryValueKind.String);
                uninstallKey.SetValue("URLInfoAbout", "https://github.com/zgndia/start-menu-shortcut", RegistryValueKind.String);
                uninstallKey.SetValue("NoModify", 1, RegistryValueKind.DWord);
                uninstallKey.SetValue("NoRepair", 1, RegistryValueKind.DWord);
            }

            NotifyShellAssocChanged();

            if (!quiet)
            {
                MessageBox.Show(
                    "Installed Start Menu Shortcut context menu options.\r\n\r\n" +
                    "Right-click any .exe file to see:\r\n" +
                    "  - " + CurrentUserLabel + "\r\n" +
                    "  - " + AllUsersLabel + "\r\n\r\n" +
                    "Installed to:\r\n" + targetExePath,
                    AppTitle,
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Information);
            }

            return 0;
        }

        private static int Uninstall(bool quiet)
        {
            using (RegistryKey shellKey = Registry.CurrentUser.OpenSubKey(ShellKeyPath, true))
            {
                if (shellKey != null)
                {
                    shellKey.DeleteSubKeyTree(CurrentUserVerbKey, false);
                    shellKey.DeleteSubKeyTree(AllUsersVerbKey, false);
                }
            }

            Registry.CurrentUser.DeleteSubKeyTree(UninstallKeyPath, false);

            NotifyShellAssocChanged();

            string installDir = Path.GetFullPath(GetInstallDir());
            string currentExePath = Path.GetFullPath(Assembly.GetExecutingAssembly().Location);
            string installDirWithSep = installDir.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
            bool runningFromInstallDir = currentExePath.StartsWith(installDirWithSep, StringComparison.OrdinalIgnoreCase);

            if (Directory.Exists(installDir) && !runningFromInstallDir)
            {
                Directory.Delete(installDir, true);
            }

            if (!quiet)
            {
                MessageBox.Show(
                    "Uninstalled Start Menu Shortcut context menu options.",
                    AppTitle,
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Information);
            }

            if (Directory.Exists(installDir) && runningFromInstallDir)
            {
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = "cmd.exe";
                psi.Arguments = string.Format("/c ping 127.0.0.1 -n 2 >nul & rmdir /s /q \"{0}\"", installDir);
                psi.CreateNoWindow = true;
                psi.UseShellExecute = false;
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                Process.Start(psi);
            }

            return 0;
        }

        private static int CreateShortcutCommand(string targetExe, bool allUsers, string outDir, bool force, bool quiet)
        {
            if (string.IsNullOrWhiteSpace(targetExe))
            {
                return Fail("Missing target .exe path.", quiet, 1);
            }

            string exePath = Path.GetFullPath(targetExe);
            if (!File.Exists(exePath))
            {
                return Fail("Target file does not exist:\r\n" + exePath, quiet, 1);
            }

            if (!string.Equals(Path.GetExtension(exePath), ".exe", StringComparison.OrdinalIgnoreCase))
            {
                return Fail("Target file must end with .exe:\r\n" + exePath, quiet, 1);
            }

            string destDir;
            if (!string.IsNullOrWhiteSpace(outDir))
            {
                destDir = Path.GetFullPath(outDir);
            }
            else if (allUsers)
            {
                destDir = Environment.GetFolderPath(Environment.SpecialFolder.CommonPrograms);
            }
            else
            {
                destDir = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            }

            string rawName = Path.GetFileNameWithoutExtension(exePath);
            string shortcutName = SanitizeFileName(rawName);
            if (string.IsNullOrEmpty(shortcutName))
            {
                return Fail("Could not determine a valid shortcut name from:\r\n" + exePath, quiet, 1);
            }

            string lnkPath = Path.Combine(destDir, shortcutName + ".lnk");

            // Check overwrite before elevating so the user is not prompted twice.
            if (File.Exists(lnkPath) && !force)
            {
                if (quiet)
                {
                    Console.Error.WriteLine("Shortcut already exists (use --force to overwrite): " + lnkPath);
                    return 2;
                }

                DialogResult overwrite = MessageBox.Show(
                    "A shortcut already exists at:\r\n" + lnkPath + "\r\n\r\nDo you want to overwrite it?",
                    AppTitle,
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question);
                if (overwrite != DialogResult.Yes)
                {
                    return 0;
                }
                force = true;
            }

            if (allUsers && string.IsNullOrWhiteSpace(outDir) && !IsAdministrator())
            {
                List<string> childArgs = new List<string>();
                childArgs.Add("--all-users");
                childArgs.Add(QuoteArg(exePath));
                if (force)
                {
                    childArgs.Add("--force");
                }
                if (quiet)
                {
                    childArgs.Add("--quiet");
                }

                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = Assembly.GetExecutingAssembly().Location;
                psi.Arguments = string.Join(" ", childArgs.ToArray());
                psi.UseShellExecute = true;
                psi.Verb = "runas";

                try
                {
                    using (Process proc = Process.Start(psi))
                    {
                        if (proc == null)
                        {
                            return Fail("Failed to launch elevated process.", quiet, 1);
                        }
                        proc.WaitForExit();
                        return proc.ExitCode;
                    }
                }
                catch (Win32Exception ex)
                {
                    if (ex.NativeErrorCode == ERROR_CANCELLED)
                    {
                        return 0;
                    }
                    throw;
                }
            }

            Directory.CreateDirectory(destDir);

            string workingDir = Path.GetDirectoryName(exePath);
            if (workingDir == null)
            {
                workingDir = "";
            }

            string description = GetDescription(exePath, shortcutName);
            CreateShellLink(lnkPath, exePath, workingDir, exePath, 0, description);

            if (!quiet)
            {
                string scope = allUsers ? "All Users" : "Current User";
                MessageBox.Show(
                    string.Format(
                        "Shortcut created for {0}.\r\n\r\nShortcut:\r\n{1}\r\n\r\nTarget:\r\n{2}",
                        scope,
                        lnkPath,
                        exePath),
                    AppTitle,
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Information);
            }

            return 0;
        }

        internal static string GetDescription(string exePath, string fallback)
        {
            string desc = null;
            try
            {
                FileVersionInfo info = FileVersionInfo.GetVersionInfo(exePath);
                if (info != null && info.FileDescription != null)
                {
                    string trimmed = info.FileDescription.Trim();
                    if (trimmed.Length > 0)
                    {
                        desc = trimmed;
                    }
                }
            }
            catch
            {
                // Ignore version info errors and fall back to the shortcut name.
            }

            if (string.IsNullOrEmpty(desc))
            {
                desc = fallback;
            }

            if (desc.Length > MaxDescriptionLength)
            {
                desc = desc.Substring(0, MaxDescriptionLength);
            }

            return desc;
        }

        internal static string SanitizeFileName(string name)
        {
            if (string.IsNullOrEmpty(name))
            {
                return "";
            }

            char[] invalid = Path.GetInvalidFileNameChars();
            StringBuilder sb = new StringBuilder(name.Length);
            for (int i = 0; i < name.Length; i++)
            {
                char ch = name[i];
                bool isInvalid = false;
                for (int j = 0; j < invalid.Length; j++)
                {
                    if (ch == invalid[j])
                    {
                        isInvalid = true;
                        break;
                    }
                }
                if (!isInvalid)
                {
                    sb.Append(ch);
                }
            }
            return sb.ToString().Trim();
        }

        internal static void CreateShellLink(string lnkPath, string targetPath, string workingDir, string iconPath, int iconIndex, string description)
        {
            IShellLinkW link = (IShellLinkW)new ShellLink();
            try
            {
                link.SetPath(targetPath);
                link.SetWorkingDirectory(workingDir);
                link.SetIconLocation(iconPath, iconIndex);
                link.SetDescription(description);

                IPersistFile persistFile = (IPersistFile)link;
                persistFile.Save(lnkPath, true);
            }
            finally
            {
                Marshal.FinalReleaseComObject(link);
            }
        }

        internal static string QuoteArg(string arg)
        {
            if (arg == null)
            {
                return "\"\"";
            }

            bool needsQuotes = arg.Length == 0 || arg.IndexOfAny(new char[] { ' ', '\t', '\n', '\v', '"' }) >= 0;
            if (!needsQuotes)
            {
                return arg;
            }

            StringBuilder sb = new StringBuilder();
            sb.Append('"');
            int backslashes = 0;
            for (int i = 0; i < arg.Length; i++)
            {
                char c = arg[i];
                if (c == '\\')
                {
                    backslashes++;
                }
                else if (c == '"')
                {
                    sb.Append('\\', backslashes * 2 + 1);
                    sb.Append('"');
                    backslashes = 0;
                }
                else
                {
                    if (backslashes > 0)
                    {
                        sb.Append('\\', backslashes);
                        backslashes = 0;
                    }
                    sb.Append(c);
                }
            }
            if (backslashes > 0)
            {
                sb.Append('\\', backslashes * 2);
            }
            sb.Append('"');
            return sb.ToString();
        }

        internal static bool IsAdministrator()
        {
            using (WindowsIdentity identity = WindowsIdentity.GetCurrent())
            {
                WindowsPrincipal principal = new WindowsPrincipal(identity);
                return principal.IsInRole(WindowsBuiltInRole.Administrator);
            }
        }

        private static int Fail(string message, bool quiet, int exitCode)
        {
            if (quiet)
            {
                Console.Error.WriteLine(message);
            }
            else
            {
                MessageBox.Show(message, AppTitle, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            return exitCode;
        }

        private static void NotifyShellAssocChanged()
        {
            SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, IntPtr.Zero, IntPtr.Zero);
        }

        private static void EnableDpiAwareness()
        {
            try
            {
                // DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4
                SetProcessDpiAwarenessContext((IntPtr)(-4));
                return;
            }
            catch
            {
                // Fallback below for older Windows versions.
            }

            try
            {
                SetProcessDPIAware();
            }
            catch
            {
                // Ignore if unavailable.
            }
        }

        [DllImport("shell32.dll")]
        private static extern void SHChangeNotify(uint wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

        [DllImport("user32.dll")]
        private static extern bool SetProcessDpiAwarenessContext(IntPtr value);

        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        [ComImport]
        [Guid("00021401-0000-0000-C000-000000000046")]
        private class ShellLink
        {
        }

        [ComImport]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        [Guid("000214F9-0000-0000-C000-000000000046")]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile, int cch, out IntPtr pfd, int fFlags);
            void GetIDList(out IntPtr ppidl);
            void SetIDList(IntPtr pidl);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszName, int cch);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string pszName);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszDir, int cch);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string pszDir);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszArgs, int cch);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string pszArgs);
            void GetHotkey(out short pwHotkey);
            void SetHotkey(short wHotkey);
            void GetShowCmd(out int piShowCmd);
            void SetShowCmd(int iShowCmd);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszIconPath, int cch, out int piIcon);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string pszIconPath, int iIcon);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string pszPathRel, int dwReserved);
            void Resolve(IntPtr hwnd, int fFlags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string pszFile);
        }
    }
}
