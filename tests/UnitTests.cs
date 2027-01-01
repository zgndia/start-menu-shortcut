using System;
using System.IO;

namespace StartMenuShortcut.Tests
{
    internal static class UnitTestRunner
    {
        private static int passedCount;
        private static int failedCount;

        private static int Main()
        {
            Run("HasArg handles null, empty, exact, case-insensitive, and prefix inputs", TestHasArg);
            Run("SanitizeFileName strips invalid characters and trims whitespace", TestSanitizeFileName);
            Run("QuoteArg handles null, empty, spaces, tabs, quotes, and backslashes", TestQuoteArg);
            Run("GetDescription reads notepad metadata, falls back, and truncates to MaxDescriptionLength", TestGetDescription);
            Run("GetInstallDir and GetInstallExePath resolve under LocalApplicationData", TestInstallPaths);
            Run("CreateShellLink writes a valid binary .lnk header", TestCreateShellLink);

            Console.WriteLine("Summary: " + passedCount + " passed, " + failedCount + " failed.");
            return failedCount == 0 ? 0 : 1;
        }

        private static void Run(string name, Action test)
        {
            try
            {
                test();
                passedCount++;
                Console.WriteLine("  [PASS] " + name);
            }
            catch (Exception ex)
            {
                failedCount++;
                Console.Error.WriteLine("  [FAIL] " + name + ": " + ex.Message);
            }
        }

        private static void AssertTrue(bool condition, string message)
        {
            if (!condition)
            {
                throw new InvalidOperationException(message);
            }
        }

        private static void AssertEqual(string expected, string actual, string label)
        {
            if (!string.Equals(expected, actual, StringComparison.Ordinal))
            {
                throw new InvalidOperationException(
                    label + " mismatch. Expected: [" + (expected ?? "<null>") + "], Actual: [" + (actual ?? "<null>") + "]");
            }
        }

        private static void TestHasArg()
        {
            AssertTrue(!Program.HasArg(null, "--quiet"), "null args should return false");
            AssertTrue(!Program.HasArg(new string[0], "--quiet"), "empty args should return false");
            AssertTrue(Program.HasArg(new string[] { "--user", "app.exe", "--quiet" }, "--quiet"), "exact match should return true");
            AssertTrue(Program.HasArg(new string[] { "--QUIET" }, "--quiet"), "case-insensitive match should return true");
            AssertTrue(!Program.HasArg(new string[] { "--force" }, "--quiet"), "missing flag should return false");
            AssertTrue(!Program.HasArg(new string[] { "--quietly" }, "--quiet"), "prefix mismatch should return false");
        }

        private static void TestSanitizeFileName()
        {
            AssertEqual("notepad", Program.SanitizeFileName("notepad"), "normal name");
            AssertEqual("My Tool & App's (1)", Program.SanitizeFileName("My Tool & App's (1)"), "special valid chars");
            AssertEqual("ab_c", Program.SanitizeFileName("a<b:>_\"/\\|?*c"), "invalid chars stripped");
            AssertEqual("trimmed", Program.SanitizeFileName("  trimmed  "), "whitespace trimmed");
            AssertEqual("", Program.SanitizeFileName(null), "null input");
            AssertEqual("", Program.SanitizeFileName(""), "empty input");
            AssertEqual("", Program.SanitizeFileName("   \t  "), "whitespace only");
            AssertEqual("", Program.SanitizeFileName("<>:\"/\\|?*"), "all invalid chars");
        }

        private static void TestQuoteArg()
        {
            AssertEqual("\"\"", Program.QuoteArg(null), "null arg");
            AssertEqual("\"\"", Program.QuoteArg(""), "empty arg");
            AssertEqual(@"C:\Tools\app.exe", Program.QuoteArg(@"C:\Tools\app.exe"), "simple path unquoted");
            AssertEqual("\"C:\\My Tools\\app.exe\"", Program.QuoteArg(@"C:\My Tools\app.exe"), "path with spaces");
            AssertEqual("\"a\tb\"", Program.QuoteArg("a\tb"), "tab character quoted");
            AssertEqual("\"say \\\"hi\\\"\"", Program.QuoteArg("say \"hi\""), "embedded quotes escaped");
            AssertEqual("\"C:\\Dir With Space\\\\\"", Program.QuoteArg(@"C:\Dir With Space\"), "trailing backslash doubled");
            AssertEqual("\"a\\\\\\\"b\"", Program.QuoteArg("a\\\"b"), "backslash before embedded quote");
        }

        private static void TestGetDescription()
        {
            string notepad = @"C:\Windows\System32\notepad.exe";
            string notepadDesc = Program.GetDescription(notepad, "FallbackName");
            AssertTrue(!string.IsNullOrWhiteSpace(notepadDesc), "notepad description should be non-empty");
            AssertTrue(notepadDesc.Length <= Program.MaxDescriptionLength, "notepad description should not exceed MaxDescriptionLength");

            string missingDesc = Program.GetDescription(@"C:\NonExistent\MissingApp.exe", "FallbackMissing");
            AssertEqual("FallbackMissing", missingDesc, "missing exe fallback");

            string tempDir = Path.Combine(Path.GetTempPath(), "StartMenuShortcutDescTest_" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(tempDir);
            try
            {
                string dummyExe = Path.Combine(tempDir, "dummy.exe");
                File.WriteAllText(dummyExe, "not a real PE");
                AssertEqual("FallbackDummy", Program.GetDescription(dummyExe, "FallbackDummy"), "no-version-info fallback");

                string longFallback = new string('A', Program.MaxDescriptionLength + 40);
                string truncated = Program.GetDescription(dummyExe, longFallback);
                AssertTrue(truncated.Length == Program.MaxDescriptionLength, "long fallback should truncate to MaxDescriptionLength");
                AssertEqual(new string('A', Program.MaxDescriptionLength), truncated, "truncated fallback value");
            }
            finally
            {
                if (Directory.Exists(tempDir))
                {
                    Directory.Delete(tempDir, true);
                }
            }
        }

        private static void TestInstallPaths()
        {
            string expectedDir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Programs",
                "StartMenuShortcut");
            string expectedExe = Path.Combine(expectedDir, "StartMenuShortcut.exe");

            AssertEqual(expectedDir, Program.GetInstallDir(), "GetInstallDir");
            AssertEqual(expectedExe, Program.GetInstallExePath(), "GetInstallExePath");
        }

        private static void TestCreateShellLink()
        {
            string tempDir = Path.Combine(Path.GetTempPath(), "StartMenuShortcutLnkTest_" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(tempDir);
            try
            {
                string lnkPath = Path.Combine(tempDir, "sample.lnk");
                string target = @"C:\Windows\System32\notepad.exe";
                Program.CreateShellLink(lnkPath, target, @"C:\Windows\System32", target, 0, "Unit test shortcut");

                AssertTrue(File.Exists(lnkPath), ".lnk file should be created");
                byte[] bytes = File.ReadAllBytes(lnkPath);
                AssertTrue(bytes.Length > 76, ".lnk file should be larger than 76-byte header");
                AssertTrue(bytes[0] == 0x4C && bytes[1] == 0x00 && bytes[2] == 0x00 && bytes[3] == 0x00,
                    ".lnk file should begin with Shell Link header magic 0x0000004C");
            }
            finally
            {
                if (Directory.Exists(tempDir))
                {
                    Directory.Delete(tempDir, true);
                }
            }
        }
    }
}
