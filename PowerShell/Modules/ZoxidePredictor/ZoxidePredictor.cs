// TerminalConfig 专用 zoxide 预测器：输入 z / z + 空格时给出目录候选。
// 上游 CompletionPredictor 会跳过命令名与空参数，这里补齐这一段。
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Management.Automation.Subsystem;
using System.Management.Automation.Subsystem.Prediction;

namespace TerminalConfig.Prediction
{
    public sealed class ZoxidePredictor : ICommandPredictor, IDisposable
    {
        private static readonly Dictionary<string, string> EmptyFunctions = new Dictionary<string, string>();

        private readonly string _dbPath;
        private readonly string _zoxidePath;
        private readonly object _sync = new object();
        private readonly System.Threading.Timer _timer;
        private List<string> _dirs = new List<string>();
        private DateTime _dbStamp = DateTime.MinValue;
        private bool _disposed;

        public Guid Id { get; } = new Guid("2f0a6c1e-7b3d-4a58-9c41-8d2e5b7f0a13");
        public string Name { get { return "Zoxide"; } }
        public string Description { get { return "zoxide directory prediction for z"; } }
        public Dictionary<string, string> FunctionsToDefine { get { return EmptyFunctions; } }

        public ZoxidePredictor()
        {
            _dbPath = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "zoxide", "db.zo");
            _zoxidePath = FindZoxide();
            Refresh(true);
            _timer = new System.Threading.Timer(delegate { Refresh(false); }, null, 2000, 2000);
        }

        public SuggestionPackage GetSuggestion(PredictionClient client, PredictionContext context, CancellationToken cancellationToken)
        {
            if (context == null || context.InputAst == null) return default;

            string line = context.InputAst.Extent.Text;
            if (line == null || line.IndexOf('\n') >= 0) return default;
            if (context.CursorPosition != null && context.CursorPosition.Offset != line.Length) return default;

            string argument;
            if (!TryGetArgument(line, out argument)) return default;

            Refresh(false);

            List<string> dirs;
            lock (_sync) { dirs = new List<string>(_dirs); }

            List<PredictiveSuggestion> results = new List<PredictiveSuggestion>();
            foreach (string dir in dirs)
            {
                if (!Matches(dir, argument)) continue;
                string suggestion = "z " + Quote(dir);
                if (string.Equals(suggestion, line, StringComparison.OrdinalIgnoreCase)) continue;
                results.Add(new PredictiveSuggestion(suggestion, dir));
                if (results.Count >= 30) break;
            }
            return results.Count == 0 ? default : new SuggestionPackage(results);
        }

        // 便于本地验证：返回与 GetSuggestion 相同的候选行。
        public IReadOnlyList<string> GetSuggestionsForLine(string line)
        {
            List<string> results = new List<string>();
            string argument;
            if (!TryGetArgument(line, out argument)) return results;
            Refresh(false);
            List<string> dirs;
            lock (_sync) { dirs = new List<string>(_dirs); }
            foreach (string dir in dirs)
            {
                if (!Matches(dir, argument)) continue;
                string suggestion = "z " + Quote(dir);
                if (string.Equals(suggestion, line, StringComparison.OrdinalIgnoreCase)) continue;
                results.Add(suggestion);
                if (results.Count >= 30) break;
            }
            return results;
        }

        private static bool TryGetArgument(string line, out string argument)
        {
            argument = null;
            if (line == null) return false;
            string text = line.TrimEnd();
            if (string.Equals(text, "z", StringComparison.OrdinalIgnoreCase)) { argument = string.Empty; return true; }
            if (text.Length > 2 && text.StartsWith("z ", StringComparison.OrdinalIgnoreCase))
            {
                string rest = text.Substring(2).Trim();
                if (rest.Length > 0 && rest.IndexOf(' ') >= 0) return false;
                argument = rest;
                return true;
            }
            return false;
        }

        private static bool Matches(string path, string argument)
        {
            if (argument.Length == 0) return true;
            bool pathLike = argument.IndexOf('\\') >= 0 || argument.IndexOf('/') >= 0;
            if (pathLike)
            {
                return path.IndexOf(argument, StringComparison.OrdinalIgnoreCase) >= 0;
            }

            int index = path.LastIndexOfAny(new char[] { '\\', '/' });
            string name = index >= 0 ? path.Substring(index + 1) : path;
            return name.IndexOf(argument, StringComparison.OrdinalIgnoreCase) >= 0;
        }

        private static string Quote(string path)
        {
            if (path.IndexOf(' ') < 0 && path.IndexOf('\'') < 0) return path;
            return "'" + path.Replace("'", "''") + "'";
        }

        private void Refresh(bool force)
        {
            DateTime stamp;
            try { stamp = File.GetLastWriteTimeUtc(_dbPath); }
            catch { return; }

            lock (_sync)
            {
                if (!force && stamp == _dbStamp) return;
                _dbStamp = stamp;
            }

            List<string> dirs = QueryDatabase();
            if (dirs == null) return;
            lock (_sync) { _dirs = dirs; }
        }

        private static string FindZoxide()
        {
            const string fileName = "zoxide.exe";
            string path = Environment.GetEnvironmentVariable("PATH");
            if (!string.IsNullOrEmpty(path))
            {
                foreach (string dir in path.Split(new char[] { ';' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    try
                    {
                        string full = Path.Combine(dir.Trim(), fileName);
                        if (File.Exists(full)) return full;
                    }
                    catch { }
                }
            }

            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string links = Path.Combine(local, "Microsoft", "WinGet", "Links", fileName);
            if (File.Exists(links)) return links;

            try
            {
                string packages = Path.Combine(local, "Microsoft", "WinGet", "Packages");
                if (Directory.Exists(packages))
                {
                    foreach (string candidate in Directory.GetFiles(packages, fileName, SearchOption.AllDirectories))
                    {
                        return candidate;
                    }
                }
            }
            catch { }

            return fileName;
        }

        private List<string> QueryDatabase()
        {
            try
            {
                ProcessStartInfo info = new ProcessStartInfo(_zoxidePath, "query -l")
                {
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    StandardOutputEncoding = Encoding.UTF8
                };
                using (Process process = Process.Start(info))
                {
                    if (process == null) return null;
                    string output = process.StandardOutput.ReadToEnd();
                    process.WaitForExit(1000);
                    List<string> dirs = new List<string>();
                    foreach (string raw in output.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
                    {
                        string dir = raw.Trim();
                        if (dir.Length > 0) dirs.Add(dir);
                    }
                    return dirs;
                }
            }
            catch
            {
                return null;
            }
        }

        public bool CanAcceptFeedback(PredictionClient client, PredictorFeedbackKind feedback) { return false; }
        public void OnSuggestionDisplayed(PredictionClient client, uint session, int countOrIndex) { }
        public void OnSuggestionAccepted(PredictionClient client, uint session, string acceptedSuggestion) { }
        public void OnCommandLineAccepted(PredictionClient client, IReadOnlyList<string> history) { }
        public void OnCommandLineExecuted(PredictionClient client, string commandLine, bool success) { }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;
            _timer.Dispose();
        }
    }
}
