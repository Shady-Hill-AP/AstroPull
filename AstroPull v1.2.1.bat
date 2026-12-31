<# :
@echo off
title "Building AstroPull..."
echo Compiling native Windows executable...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-Expression ([System.IO.File]::ReadAllText('%~f0'))"
exit /b
#>

$AppDir = Join-Path -Path $PWD.Path -ChildPath "AstroPull"
if (-not (Test-Path -LiteralPath $AppDir)) { New-Item -ItemType Directory -Path $AppDir | Out-Null }

$CsPath  = Join-Path $AppDir "Program.cs"
$ExePath = Join-Path $AppDir "AstroPull.exe"

$CSharpCode = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Globalization;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace AstroPull
{
    public class RigProfile
    {
        public string ProfileName { get; set; }
        public bool IsSeestarMode { get; set; }
        public bool IsNinaMode { get; set; }
        public string NetworkPath { get; set; } public string DeviceMac { get; set; }
        public string Username { get; set; }
        public string EncryptedPassword { get; set; }
        public bool RememberCredentials { get; set; }
        public string DestPath { get; set; }
        public bool UseTelescopeFolder { get; set; }
        public string TelescopeName { get; set; }

        public string MasterDarkPath { get; set; }
        public string MasterFlatPath { get; set; }

        public bool DownloadSubs { get; set; }
        public bool DownloadStackedFits { get; set; }
        public bool DownloadJpgPreviews { get; set; }
        public bool IncludeExisting { get; set; }
        public bool FetchSessionLogsOnStop { get; set; }

        public bool UseObjectFolder { get; set; }
        public bool UseProjectTree { get; set; }
        public bool UseSirilLayout { get; set; }
        public bool GroupLightsByNight { get; set; }
        public bool MakeLights { get; set; }

        public bool LightsByFilter { get; set; }
        public bool LightsByExp { get; set; }
        public bool MakeFlats { get; set; }
        public bool FlatsByFilter { get; set; }
        public bool GroupFlatsByNight { get; set; }
        public List<bool> LayoutBeforeSeestar { get; set; } // options that Seestar mode turns off, to put back later
        public bool MakeDarks { get; set; }
        public bool DarksByExp { get; set; }
        public bool MakeBiases { get; set; }

        public RigProfile()
        {
            ProfileName = "";
            IsSeestarMode = false;
            NetworkPath = "";
            Username = "";
            EncryptedPassword = "";
            RememberCredentials = true;
            DestPath = "";
            UseTelescopeFolder = false;
            TelescopeName = "";
            MasterDarkPath = "";
            MasterFlatPath = "";

            DownloadSubs = true;
            DownloadStackedFits = false;
            DownloadJpgPreviews = false;
            IncludeExisting = false;
            FetchSessionLogsOnStop = false;

            UseObjectFolder = true;
            UseProjectTree = false;
            UseSirilLayout = false;
            GroupLightsByNight = false;
            MakeLights = true;
            LightsByFilter = true;
            LightsByExp = false;
            MakeFlats = false;
            FlatsByFilter = false;
            GroupFlatsByNight = false;
            MakeDarks = false;
            DarksByExp = false;
            MakeBiases = false;
        }
    }


    public class AppSettings
    {
        public int PollSeconds { get; set; }
        public bool AutoSaveAppLogOnStop { get; set; }
        public bool AutoStretchViewer { get; set; }
        public int StretchBoost { get; set; }
        public bool LiveStackMode { get; set; }
        public bool AutoCropStack { get; set; } public int SkyCheckLevel { get; set; } public List<string> DiscardedFrames { get; set; } public string AcceptedTerms { get; set; } public string NewsSeen { get; set; } public List<string> KeepLooseLights { get; set; } public bool HasCompletedGuidedTour { get; set; } public bool DarkMode { get; set; } public bool NightTrueColor { get; set; } public bool NightWholeScreen { get; set; } public string StarNetExePath { get; set; } public string AstroTidyExePath { get; set; } public string GraXpertExePath { get; set; }
        public int SelectedRigIndex { get; set; } public int LayoutVersion { get; set; }
        public List<RigProfile> Rigs { get; set; }

        public AppSettings()
        {
            PollSeconds = 8;
            AutoSaveAppLogOnStop = false;
            AutoStretchViewer = true;
            StretchBoost = 0;
            LiveStackMode = true;
            AutoCropStack = true; SkyCheckLevel = 2; KeepLooseLights = new List<string>(); HasCompletedGuidedTour = false; DarkMode = false; StarNetExePath = ""; GraXpertExePath = "";
            SelectedRigIndex = 0;
            Rigs = new List<RigProfile>();
        }
    }

    public class AstroMetadata
    {
        public string ObjectName { get; set; }
        public string Filter { get; set; }
        public string Exposure { get; set; }
        public string ImageType { get; set; }
    }

    public class LogFileReference
    {
        public string DisplayText { get; set; }
        public string FilePath { get; set; }
        public string RigName { get; set; }
        public int RigIndex { get; set; }
    }

    public class DiscoveredDevice
    {
        public string Host { get; set; } public string Address { get; set; } public string MacAddress { get; set; }
        public string SharePath { get; set; }
        public bool IsSeestar { get; set; }
        public string DeviceType { get { return IsSeestar ? "Seestar" : "ASIAIR"; } }
        public string RecentObject { get; set; }
        public string DisplayLabel { get { return string.Format("{0} ({1}) -> {2}{3}", DeviceType, Host, SharePath, string.IsNullOrEmpty(RecentObject) ? "" : " | Target: " + RecentObject); } }
    }

    public static class MacHelper { [DllImport("iphlpapi.dll", ExactSpelling = true)] private static extern int SendARP(int destIp, int srcIp, byte[] macAddr, ref uint physicalAddrLen); public static string GetMac(string hostOrIp) { try { IPAddress ip; if (!IPAddress.TryParse(hostOrIp, out ip)) { var addrs = Dns.GetHostAddresses(hostOrIp); foreach (var a in addrs) if (a.AddressFamily == AddressFamily.InterNetwork) { ip = a; break; } } if (ip == null) return ""; byte[] mac = new byte[6]; uint len = 6; if (SendARP(BitConverter.ToInt32(ip.GetAddressBytes(), 0), 0, mac, ref len) == 0 && len == 6) return BitConverter.ToString(mac, 0, 6); } catch { } return ""; } } public static class NetworkDeviceScanner
    {
        public static async Task<List<DiscoveredDevice>> ScanAsync(IEnumerable<string> excludeHosts)
        {
            var excluded = new HashSet<string>(excludeHosts ?? new string[0], StringComparer.OrdinalIgnoreCase);
            var knownNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var knownIps = new HashSet<string>();
            var knownMacs = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            // Learn every identity (name, IP address, hardware MAC) of the devices that are already set up
            await Task.WhenAll(new List<string>(excluded).ConvertAll(x => Task.Run(() => {
                IPAddress parsed;
                string mac = MacHelper.GetMac(x);
                var ips = new List<string>();
                try { foreach (var a in Dns.GetHostAddresses(x)) if (a.AddressFamily == AddressFamily.InterNetwork) ips.Add(a.ToString()); } catch { }
                lock (knownIps) {
                    if (!IPAddress.TryParse(x, out parsed)) knownNames.Add(x.Split('.')[0]);
                    foreach (string ip in ips) knownIps.Add(ip);
                    if (!string.IsNullOrEmpty(mac)) knownMacs.Add(mac);
                }
            })));
            var candidates = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "ASIAIR", "Seestar", "10.0.0.1", "192.168.42.1" };

            try {
                foreach (var ni in NetworkInterface.GetAllNetworkInterfaces()) {
                    if (ni.OperationalStatus != OperationalStatus.Up || ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                    var ipProps = ni.GetIPProperties();
                    foreach (var gw in ipProps.GatewayAddresses)
                        if (gw.Address.AddressFamily == AddressFamily.InterNetwork) candidates.Add(gw.Address.ToString());
                    foreach (var ua in ipProps.UnicastAddresses) {
                        if (ua.Address.AddressFamily != AddressFamily.InterNetwork) continue;
                        byte[] b = ua.Address.GetAddressBytes();
                        if (b[0] == 169 && b[1] == 254) continue;
                        string prefix = string.Format("{0}.{1}.{2}.", b[0], b[1], b[2]);
                        for (int i = 1; i <= 254; i++) candidates.Add(prefix + i);
                    }
                }
            } catch { }

            var openHosts = new List<string>();
            var tasks = new List<Task>();
            var sem = new System.Threading.SemaphoreSlim(128);
            foreach (string host in candidates) {
                if (excluded.Contains(host) || knownIps.Contains(host)) continue;
                string h = host;
                await sem.WaitAsync();
                tasks.Add(Task.Run(async () => {
                    try {
                        using (var tcp = new TcpClient()) {
                            var ct = tcp.ConnectAsync(h, 445);
                            if (await Task.WhenAny(ct, Task.Delay(900)) == ct && tcp.Connected)
                                lock (openHosts) { openHosts.Add(h); }
                        }
                    } catch { } finally { sem.Release(); }
                }));
            }
            await Task.WhenAll(tasks);

            var found = new List<DiscoveredDevice>();
            var seenNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (string h in openHosts) { string resolvedHost = h; try { var entry = await Task.Run(() => Dns.GetHostEntry(h)); if (entry != null && !string.IsNullOrWhiteSpace(entry.HostName)) resolvedHost = entry.HostName.Split('.')[0]; } catch { }
                 string preferredHost = (!resolvedHost.Equals(h, StringComparison.OrdinalIgnoreCase) && !resolvedHost.Contains(":")) ? resolvedHost : h; string root = @"\\" + preferredHost;
                

                bool isSeestarName = resolvedHost.IndexOf("seestar", StringComparison.OrdinalIgnoreCase) >= 0 || h.IndexOf("seestar", StringComparison.OrdinalIgnoreCase) >= 0;
                bool isAsiairName = resolvedHost.IndexOf("asiair", StringComparison.OrdinalIgnoreCase) >= 0 || h.IndexOf("asiair", StringComparison.OrdinalIgnoreCase) >= 0;
                string dedupKey = (isSeestarName || isAsiairName) ? resolvedHost : h;
                if (!seenNames.Add(dedupKey)) continue;
                if (knownNames.Contains(resolvedHost)) continue;
                string foundMac = await Task.Run(() => MacHelper.GetMac(h));
                if (!string.IsNullOrEmpty(foundMac) && knownMacs.Contains(foundMac)) continue;
                if (knownIps.Count > 0 && await Task.Run(() => { try { foreach (var a in Dns.GetHostAddresses(h)) if (knownIps.Contains(a.ToString())) return true; } catch { } return false; })) continue;

                await Task.Run(() => {
                    string err;
                    if (!SmbConnector.Connect(root, "guest", "", out err))
                        SmbConnector.Connect(root, "asiair", "", out err);
                });

                string matchedShare = null;
                bool isSeestar = isSeestarName;
                string[] probeShares = new[] { "EMMC Images", "MyWorks", "USB", "SD Card" };

                foreach (string s in probeShares) {
                    string p = root + "\\" + s;
                    if (await Task.Run(() => Directory.Exists(p))) {
                        if (s.Equals("MyWorks", StringComparison.OrdinalIgnoreCase) || await Task.Run(() => Directory.Exists(p + "\\MyWorks"))) {
                            isSeestar = true;
                            if (await Task.Run(() => Directory.Exists(p + "\\MyWorks"))) p = p + "\\MyWorks";
                        }
                        matchedShare = p;
                        break;
                    }
                }

                if (matchedShare != null || isSeestarName || isAsiairName) {
                    string finalPath = matchedShare ?? (root + (isSeestar ? "\\EMMC Images\\MyWorks" : "\\EMMC Images"));
                    string labelHost = resolvedHost.Equals(h, StringComparison.OrdinalIgnoreCase) ? h : string.Format("{0} ({1})", resolvedHost, h);
                    found.Add(new DiscoveredDevice { Host = labelHost, Address = h, MacAddress = foundMac, SharePath = finalPath, IsSeestar = isSeestar, RecentObject = (matchedShare == null ? "Login required" : "") });
                }
            }
            return found;
        }
    }

    public static class CredentialHelper
    {
        private static readonly byte[] Entropy = Encoding.UTF8.GetBytes("AstroLiveDownloader_DPAPI_v1");

        public static string Encrypt(string plainText)
        {
            if (string.IsNullOrEmpty(plainText)) return "";
            try
            {
                byte[] data = Encoding.UTF8.GetBytes(plainText);
                byte[] encrypted = ProtectedData.Protect(data, Entropy, DataProtectionScope.CurrentUser);
                return Convert.ToBase64String(encrypted);
            }
            catch { return ""; }
        }

        public static string Decrypt(string cipherText)
        {
            if (string.IsNullOrEmpty(cipherText)) return "";
            try
            {
                byte[] encrypted = Convert.FromBase64String(cipherText);
                byte[] data = ProtectedData.Unprotect(encrypted, Entropy, DataProtectionScope.CurrentUser);
                return Encoding.UTF8.GetString(data);
            }
            catch { return ""; }
        }
    }

    public static class SmbConnector
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct NETRESOURCE
        {
            public int dwScope;
            public int dwType;
            public int dwDisplayType;
            public int dwUsage;
            public string lpLocalName;
            public string lpRemoteName;
            public string lpComment;
            public string lpProvider;
        }

        [DllImport("mpr.dll", CharSet = CharSet.Unicode)]
        private static extern int WNetAddConnection2(ref NETRESOURCE netResource, string password, string username, int flags);

        [DllImport("mpr.dll", CharSet = CharSet.Unicode)]
        private static extern int WNetCancelConnection2(string name, int flags, bool force);

        public static string GetServerRoot(string uncPath)
        {
            if (string.IsNullOrWhiteSpace(uncPath)) return "";
            string trimmed = uncPath.Trim();
            if (!trimmed.StartsWith(@"\\")) return trimmed;
            string[] parts = trimmed.Substring(2).Split(new[] { '\\', '/' }, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length == 0) return trimmed;
            return @"\\" + parts[0];
        }

        public static bool Connect(string uncPath, string username, string password, out string errorMessage)
        {
            errorMessage = "";
            if (string.IsNullOrWhiteSpace(uncPath))
            {
                errorMessage = "Network path is empty.";
                return false;
            }

            string target = uncPath.Trim().TrimEnd('\\');
            string serverRoot = GetServerRoot(target);

            var nr = new NETRESOURCE { dwType = target.EndsWith("IPC$", StringComparison.OrdinalIgnoreCase) ? 0 : 1, lpRemoteName = target };
            string userArg = string.IsNullOrWhiteSpace(username) ? null : username.Trim();
            string passArg = string.IsNullOrEmpty(password) ? null : password;

            int result = WNetAddConnection2(ref nr, passArg, userArg, 0);
            if (result == 1219)
            {
                WNetCancelConnection2(target, 0, true);
                if (!string.Equals(serverRoot, target, StringComparison.OrdinalIgnoreCase))
                    WNetCancelConnection2(serverRoot, 0, true);
                result = WNetAddConnection2(ref nr, passArg, userArg, 0);
            }

            if (result != 0 && !string.Equals(serverRoot, target, StringComparison.OrdinalIgnoreCase))
            {
                var nrRoot = new NETRESOURCE { dwType = 1, lpRemoteName = serverRoot };
                int rootRes = WNetAddConnection2(ref nrRoot, passArg, userArg, 0);
                if (rootRes == 0) result = 0;
            }

            if (result == 0) return true;
            errorMessage = GetWin32ErrorMessage(result);
            return false;
        }

        [DllImport("netapi32.dll", CharSet = CharSet.Unicode)]
        private static extern int NetShareEnum(string server, int level, out IntPtr buf, int prefMaxLen, out int read, out int total, ref int resume);
        [DllImport("netapi32.dll")]
        private static extern int NetApiBufferFree(IntPtr buf);
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct SHARE_INFO_1 { public string Name; public uint Type; public string Remark; }

        // Lists the folders a Windows PC shares (hidden shares such as C$ are left out)
        public static List<string> ListShares(string host, out string error)
        {
            error = "";
            var list = new List<string>();
            IntPtr buf = IntPtr.Zero;
            try
            {
                int read, total, resume = 0;
                int rc = NetShareEnum(@"\\" + host, 1, out buf, -1, out read, out total, ref resume);
                if (rc != 0) { error = GetWin32ErrorMessage(rc); return list; }
                int size = Marshal.SizeOf(typeof(SHARE_INFO_1));
                for (int i = 0; i < read; i++)
                {
                    var si = (SHARE_INFO_1)Marshal.PtrToStructure(new IntPtr(buf.ToInt64() + (long)i * size), typeof(SHARE_INFO_1));
                    if ((si.Type & 0xFF) == 0 && !si.Name.EndsWith("$")) list.Add(si.Name);
                }
            }
            catch (Exception ex) { error = ex.Message; }
            finally { if (buf != IntPtr.Zero) NetApiBufferFree(buf); }
            return list;
        }

        private static string GetWin32ErrorMessage(int code)
        {
            switch (code)
            {
                case 5: return "Access denied (Error 5). Check username/password.";
                case 53: return "Network path not found (Error 53). Ensure device is powered on and on the same Wi-Fi/LAN.";
                case 67: return "Network name cannot be found (Error 67). Check the UNC share name.";
                case 86: return "Invalid network password (Error 86).";
                case 1219: return "Multiple connections conflict (Error 1219). Close open Explorer windows to this device and retry.";
                case 1326: return "Logon failure: unknown user name or bad password (Error 1326).";
                default: return string.Format("Windows Network Error Code {0}.", code);
            }
        }
    }
    // ==================== Night mode, sliders and shared windows ====================
    public static class Night
    {
        public static bool On;
        public static readonly Color Back = Color.FromArgb(14, 4, 4), Box = Color.FromArgb(21, 6, 6), Input = Color.FromArgb(30, 9, 9), Button = Color.FromArgb(46, 12, 12);
        public static readonly Color Line = Color.FromArgb(110, 28, 28), Text = Color.FromArgb(224, 56, 56), Dim = Color.FromArgb(150, 38, 38), Bright = Color.FromArgb(238, 66, 66), Hot = Color.FromArgb(76, 18, 18);

        [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] private static extern int SetWindowTheme(IntPtr h, string app, string id);
        [DllImport("uxtheme.dll", EntryPoint = "#135")] private static extern int SetPreferredAppMode(int mode);
        [DllImport("uxtheme.dll", EntryPoint = "#133")] private static extern bool AllowDarkModeForWindow(IntPtr h, bool allow);
        [DllImport("uxtheme.dll", EntryPoint = "#136")] private static extern void FlushMenuThemes();
        [DllImport("Magnification.dll")] private static extern bool MagInitialize();
        [DllImport("Magnification.dll")] private static extern bool MagSetFullscreenColorEffect(float[] effect);
        private static bool _magReady, _filterOn, _wantFilter;
        private static int _filterDepth;

        private static bool ModernWindows { get { try { return Environment.OSVersion.Platform == PlatformID.Win32NT && Environment.OSVersion.Version.Build >= 0; } catch { return false; } } }

        public static void TitleBar(Form f)
        {
            if (!ModernWindows) return;
            try
            {
                // Windows 11 can color the title bar. Its light style then draws the - [] X buttons in black instead of white.
                int cap = On ? 0x0010103C : unchecked((int)0xFFFFFFFF), txt = On ? 0x003838E0 : unchecked((int)0xFFFFFFFF), brd = On ? 0x001C1C6E : unchecked((int)0xFFFFFFFF);
                bool colored = DwmSetWindowAttribute(f.Handle, 35, ref cap, 4) == 0;
                DwmSetWindowAttribute(f.Handle, 36, ref txt, 4);
                DwmSetWindowAttribute(f.Handle, 34, ref brd, 4);
                int dark = On && !colored ? 1 : 0;
                DwmSetWindowAttribute(f.Handle, 20, ref dark, 4);
            }
            catch { }
        }

        public static void SystemParts()
        {
            if (!ModernWindows) return;
            try { SetPreferredAppMode(On ? 2 : 0); FlushMenuThemes(); } catch { }
        }

        public static void ScrollBars(Control c)
        {
            if (!ModernWindows) return;
            try { AllowDarkModeForWindow(c.Handle, On); } catch { }
            try { SetWindowTheme(c.Handle, On ? "DarkMode_Explorer" : null, null); } catch { }
        }

        // Turns the whole screen red, including other programs. Windows removes it when AstroPull closes.
        public static bool WholeScreen
        {
            get { return _wantFilter; }
            set { _wantFilter = value; UpdateFilter(); }
        }

        private static void UpdateFilter()
        {
            bool want = On && (_wantFilter || _filterDepth > 0);
            if (want == _filterOn || !ModernWindows) return;
            try
            {
                if (!_magReady) _magReady = MagInitialize();
                if (!_magReady) return;
                float[] red = { 0.35f,0,0,0,0,  0.55f,0,0,0,0,  0.10f,0,0,0,0,  0,0,0,1,0,  0,0,0,0,1 };
                float[] normal = { 1,0,0,0,0,  0,1,0,0,0,  0,0,1,0,0,  0,0,0,1,0,  0,0,0,0,1 };
                if (MagSetFullscreenColorEffect(want ? red : normal)) _filterOn = want;
            }
            catch { }
        }

        public static void Refresh() { UpdateFilter(); }

        // Windows' own file windows cannot be recolored by an app, so the screen turns red while one is open
        public static DialogResult File(CommonDialog d, IWin32Window owner = null)
        {
            _filterDepth++; UpdateFilter();
            try { return owner == null ? d.ShowDialog() : d.ShowDialog(owner); }
            finally { _filterDepth--; UpdateFilter(); }
        }

        public static Bitmap Tint(Bitmap src)
        {
            var dst = new Bitmap(src.Width, src.Height, PixelFormat.Format24bppRgb);
            var r = new Rectangle(0, 0, src.Width, src.Height);
            var a = src.LockBits(r, ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
            var b = dst.LockBits(r, ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
            try
            {
                int w = src.Width, sa = a.Stride, sb = b.Stride; long pa = a.Scan0.ToInt64(), pb = b.Scan0.ToInt64();
                Parallel.For(0, src.Height, () => new byte[w * 3], (y, st, line) =>
                {
                    Marshal.Copy(new IntPtr(pa + (long)y * sa), line, 0, w * 3);
                    for (int i = 0; i < w * 3; i += 3)
                    {
                        int l = (line[i] * 28 + line[i + 1] * 151 + line[i + 2] * 77) >> 8;
                        line[i] = 0; line[i + 1] = 0; line[i + 2] = (byte)l;
                    }
                    Marshal.Copy(line, 0, new IntPtr(pb + (long)y * sb), w * 3);
                    return line;
                }, line => { });
            }
            finally { src.UnlockBits(a); dst.UnlockBits(b); }
            return dst;
        }

        public static void Arrow(Graphics g, Rectangle r, Color c, bool up)
        {
            int cx = r.X + r.Width / 2, cy = r.Y + r.Height / 2, s = Math.Max(2, Math.Min(4, Math.Min(r.Width, r.Height) / 3));
            var p = up ? new[] { new Point(cx - s, cy + s / 2), new Point(cx + s, cy + s / 2), new Point(cx, cy - s / 2 - 1) }
                       : new[] { new Point(cx - s, cy - s / 2), new Point(cx + s, cy - s / 2), new Point(cx, cy + s / 2 + 1) };
            using (var b = new SolidBrush(c)) g.FillPolygon(b, p);
        }
    }

    public class NightTip : ToolTip
    {
        public NightTip()
        {
            InitialDelay = 500; ReshowDelay = 120; AutoPopDelay = 30000; ShowAlways = true;
            Draw += (s, e) =>
            {
                using (var b = new SolidBrush(Night.On ? Color.FromArgb(34, 9, 9) : SystemColors.Info)) e.Graphics.FillRectangle(b, e.Bounds);
                using (var p = new Pen(Night.On ? Night.Line : SystemColors.ControlDark)) e.Graphics.DrawRectangle(p, 0, 0, e.Bounds.Width - 1, e.Bounds.Height - 1);
                TextRenderer.DrawText(e.Graphics, e.ToolTipText, e.Font, e.Bounds, Night.On ? Night.Text : SystemColors.InfoText, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
            };
            OwnerDraw = true;
        }

        public void Set(Control c, string text) { if (c != null) SetToolTip(c, Wrap(text)); }

        public static string Wrap(string t)
        {
            var sb = new StringBuilder();
            foreach (string para in (t ?? "").Split('\n'))
            {
                if (sb.Length > 0) sb.Append('\n');
                int n = 0;
                foreach (string word in para.Split(' '))
                {
                    if (n > 0 && n + 1 + word.Length > 72) { sb.Append('\n'); n = 0; }
                    else if (n > 0) { sb.Append(' '); n++; }
                    sb.Append(word); n += word.Length;
                }
            }
            return sb.ToString();
        }
    }

    // Slider drawn by the app, because the Windows one always has light parts
    public class AstroSlider : Control
    {
        private int _min = 0, _max = 100, _val = 0; private bool _drag, _hover;
        public int? DefaultValue;
        public event EventHandler Scroll, ValueChanged;
        public TickStyle TickStyle { get; set; }
        public int Minimum { get { return _min; } set { _min = value; if (_val < value) _val = value; Invalidate(); } }
        public int Maximum { get { return _max; } set { _max = value; if (_val > value) _val = value; Invalidate(); } }
        public int Value
        {
            get { return _val; }
            set { value = Math.Max(_min, Math.Min(_max, value)); if (value == _val) return; _val = value; Invalidate(); if (ValueChanged != null) ValueChanged(this, EventArgs.Empty); }
        }

        public AstroSlider()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.Selectable | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
            Size = new Size(200, 26); TabStop = true; Cursor = Cursors.Hand;
        }

        private void User(int v) { v = Math.Max(_min, Math.Min(_max, v)); if (v == _val) return; Value = v; if (Scroll != null) Scroll(this, EventArgs.Empty); }
        private void FromMouse(int x) { User(_min + (int)Math.Round((x - 9) * (double)(_max - _min) / Math.Max(1, Width - 18))); }
        protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); if (e.Button != MouseButtons.Left) return; Focus(); _drag = true; FromMouse(e.X); }
        protected override void OnMouseMove(MouseEventArgs e) { base.OnMouseMove(e); if (_drag) FromMouse(e.X); }
        protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); _drag = false; Invalidate(); }
        protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); _hover = true; Invalidate(); }
        protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); _hover = false; Invalidate(); }
        protected override void OnMouseDoubleClick(MouseEventArgs e) { base.OnMouseDoubleClick(e); if (DefaultValue.HasValue) { _drag = false; User(DefaultValue.Value); } }
        protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); Invalidate(); }
        protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
        protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }
        protected override bool IsInputKey(Keys k) { return k == Keys.Left || k == Keys.Right || k == Keys.Up || k == Keys.Down || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            base.OnKeyDown(e);
            int big = Math.Max(1, (_max - _min) / 10);
            if (e.KeyCode == Keys.Left || e.KeyCode == Keys.Down) User(_val - 1);
            else if (e.KeyCode == Keys.Right || e.KeyCode == Keys.Up) User(_val + 1);
            else if (e.KeyCode == Keys.PageDown) User(_val - big);
            else if (e.KeyCode == Keys.PageUp) User(_val + big);
            else return;
            e.Handled = true;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Color back = Parent != null ? Parent.BackColor : BackColor;
            using (var b = new SolidBrush(back)) e.Graphics.FillRectangle(b, ClientRectangle);
            e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
            Color track = Night.On ? Color.FromArgb(58, 15, 15) : Color.FromArgb(205, 208, 214);
            Color fill = Night.On ? (Enabled ? Color.FromArgb(150, 36, 36) : Color.FromArgb(70, 20, 20)) : (Enabled ? Color.FromArgb(0, 120, 215) : Color.Silver);
            Color thumb = Night.On ? (Enabled ? (_hover || _drag ? Night.Bright : Color.FromArgb(200, 48, 48)) : Color.FromArgb(90, 26, 26)) : (Enabled ? (_hover || _drag ? Color.FromArgb(0, 90, 170) : Color.FromArgb(0, 120, 215)) : Color.Silver);
            int cy = Height / 2, x0 = 9, x1 = Width - 9;
            int from = _min < 0 && _max > 0 ? 0 : _min;
            Func<int, float> px = v => x0 + (x1 - x0) * (v - _min) / (float)Math.Max(1, _max - _min);
            float tx = px(_val), fx = px(from);
            using (var p = new Pen(track, 4f)) e.Graphics.DrawLine(p, x0, cy, x1, cy);
            using (var p = new Pen(fill, 4f)) if (Math.Abs(tx - fx) > 0.5f) e.Graphics.DrawLine(p, fx, cy, tx, cy);
            using (var b = new SolidBrush(thumb)) e.Graphics.FillEllipse(b, tx - 7, cy - 7, 14, 14);
            if (Focused) using (var p = new Pen(thumb, 1f)) e.Graphics.DrawEllipse(p, tx - 9, cy - 9, 18, 18);
        }
    }

    // Sits exactly on top of a dropdown (or a disabled text box) in night mode and draws it in red
    public class NightCover : Control
    {
        public readonly Control Target;
        private int _closedAt;
        private readonly bool _arrowOnly;
        private Rectangle Area { get { return _arrowOnly ? new Rectangle(Target.Right - 20, Target.Top, 20, Target.Height) : Target.Bounds; } }
        public void Place() { if (Bounds != Area) Bounds = Area; }
        public NightCover(Control target)
        {
            Target = target; TabStop = false;
            _arrowOnly = target is ComboBox && ((ComboBox)target).DropDownStyle == ComboBoxStyle.DropDown;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
            SetStyle(ControlStyles.Selectable, false);
            Anchor = target.Anchor; Font = target.Font; Place();
            EventHandler sync = (s, e) => { Place(); Invalidate(); };
            target.LocationChanged += sync; target.SizeChanged += sync; target.TextChanged += sync; target.GotFocus += sync; target.LostFocus += sync;
            target.EnabledChanged += (s, e) => { if (!(Target is ComboBox)) Visible = Night.On && !Target.Enabled; Invalidate(); };
            var cb = target as ComboBox;
            if (cb != null) { cb.SelectedIndexChanged += sync; cb.DropDownClosed += (s, e) => { _closedAt = Environment.TickCount; Invalidate(); }; }
        }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            var cb = Target as ComboBox;
            if (cb == null || !cb.Enabled || e.Button != MouseButtons.Left || unchecked(Environment.TickCount - _closedAt) < 200) return;
            cb.Focus(); cb.DroppedDown = true;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            var r = ClientRectangle; bool en = Target.Enabled; var cb = Target as ComboBox;
            using (var b = new SolidBrush(Night.Input)) e.Graphics.FillRectangle(b, r);
            int right = cb != null ? 19 : 2;
            string txt = cb != null ? (cb.SelectedIndex >= 0 ? cb.GetItemText(cb.SelectedItem) : "") : Target.Text;
            if (!_arrowOnly) TextRenderer.DrawText(e.Graphics, txt, Target.Font, new Rectangle(2, 0, Math.Max(1, r.Width - right - 2), r.Height), en ? Night.Text : Night.Dim, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
            if (cb != null)
            {
                var ar = new Rectangle(r.Width - 18, 1, 17, r.Height - 2);
                using (var b = new SolidBrush(Night.Button)) e.Graphics.FillRectangle(b, ar);
                Night.Arrow(e.Graphics, ar, en ? Night.Text : Night.Dim, false);
            }
            using (var p = new Pen(Target.Focused ? Night.Text : Night.Line)) e.Graphics.DrawRectangle(p, 0, 0, r.Width - 1, r.Height - 1);
        }
    }

    public class NightCheckedList : CheckedListBox
    {
        protected override void OnDrawItem(DrawItemEventArgs e)
        {
            if (!Night.On || e.Index < 0 || e.Index >= Items.Count) { base.OnDrawItem(e); return; }
            bool sel = (e.State & DrawItemState.Selected) != 0;
            using (var b = new SolidBrush(sel ? Night.Hot : Night.Input)) e.Graphics.FillRectangle(b, e.Bounds);
            var box = new Rectangle(e.Bounds.X + 2, e.Bounds.Y + (e.Bounds.Height - 13) / 2, 12, 12);
            using (var p = new Pen(Night.Text)) e.Graphics.DrawRectangle(p, box);
            if (GetItemChecked(e.Index)) using (var p = new Pen(Night.Bright, 2f)) { e.Graphics.DrawLine(p, box.X + 3, box.Y + 6, box.X + 5, box.Y + 9); e.Graphics.DrawLine(p, box.X + 5, box.Y + 9, box.X + 10, box.Y + 3); }
            TextRenderer.DrawText(e.Graphics, GetItemText(Items[e.Index]), Font, new Rectangle(e.Bounds.X + 18, e.Bounds.Y, e.Bounds.Width - 18, e.Bounds.Height), Night.Text, TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
        }
    }

    // Every AstroPull window uses this, so night mode and tooltips are applied before it is shown
    public class AstroForm : Form
    {
        protected override void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            if (MainForm.Instance != null) MainForm.Instance.PrepareWindow(this);
        }
    }

    public static class NightBox
    {
        public static DialogResult Show(string text) { return Show(null, text, "AstroPull", MessageBoxButtons.OK, MessageBoxIcon.None); }
        public static DialogResult Show(string text, string caption) { return Show(null, text, caption, MessageBoxButtons.OK, MessageBoxIcon.None); }
        public static DialogResult Show(IWin32Window o, string text, string caption) { return Show(o, text, caption, MessageBoxButtons.OK, MessageBoxIcon.None); }
        public static DialogResult Show(string text, string caption, MessageBoxButtons b, MessageBoxIcon i) { return Show(null, text, caption, b, i); }
        public static DialogResult Show(IWin32Window owner, string text, string caption, MessageBoxButtons buttons, MessageBoxIcon icon)
        {
            if (!Night.On) return owner == null ? MessageBox.Show(text, caption, buttons, icon) : MessageBox.Show(owner, text, caption, buttons, icon);
            using (var f = Build(text, caption, buttons)) return f.ShowDialog(owner ?? MainForm.Instance);
        }

        public static Form Build(string text, string caption, MessageBoxButtons buttons)
        {
            var f = new AstroForm { Text = caption, FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, MinimizeBox = false, ShowInTaskbar = false, StartPosition = FormStartPosition.CenterParent, Font = new Font("Segoe UI", 9.5f), TopMost = true };
            var lbl = new Label { Text = text, Location = new Point(20, 20), AutoSize = true, MaximumSize = new Size(520, 0), UseMnemonic = false };
            f.Controls.Add(lbl);
            Size sz = lbl.GetPreferredSize(new Size(520, 0));
            var names = buttons == MessageBoxButtons.YesNo ? new[] { "Yes", "No" } : buttons == MessageBoxButtons.YesNoCancel ? new[] { "Yes", "No", "Cancel" } : buttons == MessageBoxButtons.OKCancel ? new[] { "OK", "Cancel" } : new[] { "OK" };
            int w = Math.Max(300, Math.Max(sz.Width + 40, names.Length * 100 + 40));
            f.ClientSize = new Size(w, sz.Height + 84);
            for (int i = 0; i < names.Length; i++)
            {
                var b = new Button { Text = names[i], Size = new Size(88, 30), Location = new Point(w - 20 - (names.Length - i) * 96 + 8, sz.Height + 40), DialogResult = (DialogResult)Enum.Parse(typeof(DialogResult), names[i]) };
                f.Controls.Add(b);
                if (i == 0) f.AcceptButton = b;
                if (i == names.Length - 1) f.CancelButton = b;
            }
            return f;
        }
    }

    public class NinaSetupDialog : AstroForm
    {
        private readonly TextBox txtHost, txtUser, txtPass;
        private readonly ComboBox cmbFolder;
        private readonly Button btnFind, btnOk;
        private readonly Label lblResult;
        public string FolderPath { get; private set; }
        public string Username { get; private set; }
        public string Password { get { return txtPass.Text; } }

        public NinaSetupDialog()
        {
            Text = "Add a N.I.N.A. PC";
            Font = new Font("Segoe UI", 9.25f);
            ClientSize = new Size(560, 446);
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false; MinimizeBox = false;

            var steps = new Label
            {
                Location = new Point(18, 14), Size = new Size(526, 128),
                Text = "First, share N.I.N.A.'s image folder. You only do this once, on the mini PC:\n\n" +
                       "1. In N.I.N.A., open Options > Imaging and note the \"Image file path\" folder.\n" +
                       "2. In File Explorer, right-click that folder and choose Properties.\n" +
                       "3. On the Sharing tab, click Share..., then Share, then Done.\n\n" +
                       "Then fill this in here. Both PCs must be on the same network."
            };
            var l1 = new Label { Text = "Mini PC's name or IP address:", Location = new Point(18, 152), AutoSize = true };
            txtHost = new TextBox { Location = new Point(18, 173), Size = new Size(526, 25) };
            var l2 = new Label { Text = "Windows user name on the mini PC:", Location = new Point(18, 207), AutoSize = true };
            txtUser = new TextBox { Location = new Point(18, 228), Size = new Size(256, 25) };
            var l3 = new Label { Text = "Windows password (not the PIN):", Location = new Point(288, 207), AutoSize = true };
            txtPass = new TextBox { Location = new Point(288, 228), Size = new Size(256, 25), UseSystemPasswordChar = true };
            btnFind = new Button { Text = "Find Shared Folders", Location = new Point(18, 266), Size = new Size(170, 30) };
            lblResult = new Label { Location = new Point(198, 266), Size = new Size(346, 50), ForeColor = Color.DimGray };
            var l4 = new Label { Text = "N.I.N.A. image folder (choose from the list, or type the path):", Location = new Point(18, 322), AutoSize = true };
            cmbFolder = new ComboBox { Location = new Point(18, 343), Size = new Size(526, 25), DropDownStyle = ComboBoxStyle.DropDown };
            btnOk = new Button { Text = "Connect", Location = new Point(344, 394), Size = new Size(108, 32), BackColor = Color.FromArgb(0, 120, 215), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
            var btnCancel = new Button { Text = "Cancel", Location = new Point(460, 394), Size = new Size(84, 32), DialogResult = DialogResult.Cancel };

            btnFind.Click += async (s, e) =>
            {
                string host = Host();
                if (host == "") { lblResult.Text = "Enter the mini PC's name first."; return; }
                string user = txtUser.Text.Trim(), pass = txtPass.Text;
                Busy(true); lblResult.Text = "Looking for shared folders on " + host + "...";
                string err = "", usedUser = user;
                var shares = await Task.Run(() =>
                {
                    string e1;
                    if (user != "") usedUser = SignIn(@"\\" + host + @"\IPC$", host, user, pass, out e1) ?? user;
                    return SmbConnector.ListShares(host, out err);
                });
                Username = usedUser;
                Busy(false);
                cmbFolder.Items.Clear();
                foreach (string sh in shares) cmbFolder.Items.Add(@"\\" + host + @"\" + sh);
                if (shares.Count > 0) { cmbFolder.SelectedIndex = 0; lblResult.Text = "Found " + shares.Count + ". Choose N.I.N.A.'s image folder below."; }
                else lblResult.Text = err != "" ? "Could not connect: " + err : "Connected, but no folders are shared yet. Follow the steps above.";
            };
            btnOk.Click += async (s, e) =>
            {
                string path = cmbFolder.Text.Trim().TrimEnd('\\');
                if (path == "") { lblResult.Text = "Choose or type the image folder first."; return; }
                string user = txtUser.Text.Trim(), pass = txtPass.Text, err = "", used = user;
                Busy(true); lblResult.Text = "Connecting...";
                bool ok = await Task.Run(() =>
                {
                    if (Directory.Exists(path)) return true;
                    if (user == "" || !path.StartsWith(@"\\")) return false;
                    string host = SmbConnector.GetServerRoot(path).TrimStart('\\');
                    used = SignIn(path, host, user, pass, out err) ?? user;
                    return Directory.Exists(path);
                });
                Busy(false);
                if (!ok) { lblResult.Text = err != "" ? "Could not connect: " + err : "That folder could not be opened. Check the name, user name and password."; return; }
                if (used != user || string.IsNullOrEmpty(Username)) Username = used;
                FolderPath = path;
                DialogResult = DialogResult.OK;
            };
            CancelButton = btnCancel;
            Controls.AddRange(new Control[] { steps, l1, txtHost, l2, txtUser, l3, txtPass, btnFind, lblResult, l4, cmbFolder, btnOk, btnCancel });
        }

        private string Host() { return txtHost.Text.Trim().TrimStart('\\').Split('\\')[0]; }
        private void Busy(bool on) { btnFind.Enabled = btnOk.Enabled = !on; UseWaitCursor = on; }

        // Tries the user name as typed, then as an account that belongs to the mini PC. Returns the one that worked.
        private static string SignIn(string path, string host, string user, string pass, out string err)
        {
            if (SmbConnector.Connect(path, user, pass, out err)) return user;
            if (user.Contains("\\") || user.Contains("@")) return null;
            string local = host + "\\" + user, err2;
            if (SmbConnector.Connect(path, local, pass, out err2)) { err = ""; return local; }
            return null;
        }
    }

    public class LoginDialog : AstroForm
    {
        public string DevicePath { get { return txtPath.Text.Trim(); } }
        public string Username { get { return txtUser.Text.Trim(); } }
        public string Password { get { return txtPass.Text; } }
        public bool RememberCredentials { get { return chkRemember.Checked; } }

        private TextBox txtPath;
        private TextBox txtUser;
        private TextBox txtPass;
        private CheckBox chkRemember;
        private Button btnConnect;
        private Button btnCancel;

        public LoginDialog(string rigName, string path, string savedUser, string savedPass, bool remember)
        {
            Text = "Connect to " + rigName;
            ClientSize = new Size(410, 225);
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            Font = new Font("Segoe UI", 9.5f);

            var lblPath = new Label { Text = "Device Network Path:", Location = new Point(18, 15), AutoSize = true };
            txtPath = new TextBox { Text = path, Location = new Point(18, 36), Size = new Size(372, 25) };

            var lblUser = new Label { Text = "User name:", Location = new Point(18, 70), AutoSize = true };
            txtUser = new TextBox { Text = savedUser ?? "", Location = new Point(18, 91), Size = new Size(178, 25) };

            var lblPass = new Label { Text = "Password:", Location = new Point(212, 70), AutoSize = true };
            txtPass = new TextBox { Text = savedPass ?? "", Location = new Point(212, 91), Size = new Size(178, 25), UseSystemPasswordChar = true };

            chkRemember = new CheckBox
            {
                Text = "Save credentials && auto-connect when monitoring starts",
                Location = new Point(18, 128),
                Checked = remember,
                AutoSize = true
            };

            btnConnect = new Button
            {
                Text = "Connect Now",
                Location = new Point(190, 170),
                Size = new Size(110, 32),
                BackColor = Color.FromArgb(0, 120, 215),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat
            };

            btnCancel = new Button
            {
                Text = "Cancel",
                Location = new Point(308, 170),
                Size = new Size(82, 32),
                DialogResult = DialogResult.Cancel
            };

            btnConnect.Click += (s, e) =>
            {
                btnConnect.Enabled = false;
                btnConnect.Text = "Connecting...";
                Application.DoEvents();

                string err;
                bool ok = SmbConnector.Connect(txtPath.Text.Trim(), txtUser.Text.Trim(), txtPass.Text, out err);
                if (ok && Directory.Exists(txtPath.Text.Trim()))
                {
                    DialogResult = DialogResult.OK;
                    Close();
                }
                else
                {
                    btnConnect.Enabled = true;
                    btnConnect.Text = "Connect Now";
                    string msg = ok ? "Authenticated to server, but the subfolder path was not found." : err;
                    NightBox.Show(msg, "Connection Failed", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                }
            };

            AcceptButton = btnConnect;
            CancelButton = btnCancel;
            Controls.AddRange(new Control[] { lblPath, txtPath, lblUser, txtUser, lblPass, txtPass, chkRemember, btnConnect, btnCancel });
        }
    }

    public class AdjustLayer
    {
        public bool IsInvertLayer; public bool UseHist;
        public float[] Shadow, Midtone, Highlight;
        public bool HasCurve;
        public float[] LutK, LutR, LutG, LutB;
        public bool HasSat;
        public float[] HueSatGain;
        public float GlobalSat; public bool HasScnr; public int ScnrColor; public int ScnrMethod; public float ScnrAmount; public bool HasHubble; public int HubbleMode; public float HubbleGoldShift; public float HubbleOiiiBoost; public float HubbleAmount; }

    public class ImageAdjustParams
    {
        public List<AdjustLayer> Layers = new List<AdjustLayer>();
        public bool UseManualHist = false;
        public float[] Shadow = new float[] { 0f, 0f, 0f, 0f };
        public float[] Midtone = new float[] { 0.5f, 0.5f, 0.5f, 0.5f };
        public float[] Highlight = new float[] { 1f, 1f, 1f, 1f };
        public List<PointF>[] CurvePts = new List<PointF>[4];
        public const int LutSize = 4097;
        public float[] CurveLutK = new float[LutSize], CurveLutR = new float[LutSize], CurveLutG = new float[LutSize], CurveLutB = new float[LutSize];
        public float ViewBlack = 0f, ViewBright = 0f;
        public bool HasCustomCurve = false;
        public float[] HueSatGain = new float[] { 1f, 1f, 1f, 1f, 1f, 1f, 1f };
        public float GlobalSat = 1.0f; public bool HasScnr = false; public int ScnrColor = 1; public int ScnrMethod = 0; public float ScnrAmount = 1.0f; public bool HasHubble = false; public int HubbleMode = 0; public float HubbleGoldShift = 0.55f; public float HubbleOiiiBoost = 1.15f; public float HubbleAmount = 1.0f;

        public ImageAdjustParams() { ResetAll(); }
        public void ResetHist() { UseManualHist = false; for (int i = 0; i < 4; i++) { Shadow[i] = 0f; Midtone[i] = 0.5f; Highlight[i] = 1f; } }
        public void ResetCurves() { HasCustomCurve = false; for (int ch = 0; ch < 4; ch++) CurvePts[ch] = new List<PointF> { new PointF(0f, 0f), new PointF(1f, 1f) }; for (int i = 0; i < LutSize; i++) CurveLutK[i] = CurveLutR[i] = CurveLutG[i] = CurveLutB[i] = i / (LutSize - 1f); }
        // Reads a curve table with interpolation, so smooth areas do not break into bands
        public static float Lookup(float[] lut, float v)
        {
            if (!(v > 0f)) return lut[0];
            if (v >= 1f) return lut[lut.Length - 1];
            float f = v * (lut.Length - 1); int i = (int)f; f -= i;
            return lut[i] * (1f - f) + lut[i + 1] * f;
        }
        public void ResetSat() { GlobalSat = 1f; for (int i = 0; i < 7; i++) HueSatGain[i] = 1f; } public void ResetScnr() { HasScnr = false; ScnrColor = 1; ScnrMethod = 0; ScnrAmount = 1.0f; } public void ResetHubble() { HasHubble = false; HubbleMode = 0; HubbleGoldShift = 0.55f; HubbleOiiiBoost = 1.15f; HubbleAmount = 1.0f; }
        public void ResetAll() { Layers.Clear(); ResetHist(); ResetCurves(); ResetSat(); ResetScnr(); ResetHubble(); ResetScnr(); }
        public bool HasSatChange { get { if (Math.Abs(GlobalSat - 1f) > 0.005f) return true; for (int i = 0; i < 6; i++) if (Math.Abs(HueSatGain[i] - 1f) > 0.005f) return true; return false; } }
        public bool HasAnyActiveOrLayer { get { return Layers.Count > 0 || UseManualHist || HasCustomCurve || HasSatChange; } }

        public void CommitInvertLayer() { Layers.Add(new AdjustLayer { IsInvertLayer = true }); } public void CommitCurrentAsLayer()
        {
            if (!UseManualHist && !HasCustomCurve && !HasSatChange && !HasScnr && !HasHubble) return;
            Layers.Add(new AdjustLayer {
                UseHist = UseManualHist, Shadow = (float[])Shadow.Clone(), Midtone = (float[])Midtone.Clone(), Highlight = (float[])Highlight.Clone(),
                HasCurve = HasCustomCurve, LutK = (float[])CurveLutK.Clone(), LutR = (float[])CurveLutR.Clone(), LutG = (float[])CurveLutG.Clone(), LutB = (float[])CurveLutB.Clone(),
                HasSat = HasSatChange, HueSatGain = (float[])HueSatGain.Clone(), GlobalSat = GlobalSat, HasScnr = HasScnr, ScnrColor = ScnrColor, ScnrMethod = ScnrMethod, ScnrAmount = ScnrAmount, HasHubble = HasHubble, HubbleMode = HubbleMode, HubbleGoldShift = HubbleGoldShift, HubbleOiiiBoost = HubbleOiiiBoost, HubbleAmount = HubbleAmount
            });
            ResetHist(); ResetCurves(); ResetSat(); ResetScnr(); ResetHubble();
        }

        public void RebuildCurveLuts() {
            HasCustomCurve = false; float[][] luts = { CurveLutK, CurveLutR, CurveLutG, CurveLutB };
            for (int ch = 0; ch < 4; ch++) {
                var pts = CurvePts[ch];
                if (pts.Count > 2 || pts[0].X > 0.0005f || pts[pts.Count - 1].X < 0.9995f || Math.Abs(pts[0].Y) > 0.002f || Math.Abs(pts[pts.Count - 1].Y - 1f) > 0.002f) HasCustomCurve = true;
                for (int i = 0; i < LutSize; i++) luts[ch][i] = EvalSpline(pts, i / (LutSize - 1f));
            }
        }
        // Tangent that never overshoots, so a curve cannot create dark or bright rings around a point
        private static float Slope(float d0, float d1, float h0, float h1)
        {
            if (d0 * d1 <= 0f) return 0f;
            float w0 = 2f * h1 + h0, w1 = h1 + 2f * h0;
            return (w0 + w1) / (w0 / d0 + w1 / d1);
        }
        public static float EvalSpline(List<PointF> pts, float x) {
            int n = pts.Count; if (n == 0) return x; if (x <= pts[0].X) return pts[0].Y; if (x >= pts[n - 1].X) return pts[n - 1].Y;
            int i = 0; while (i < n - 2 && x > pts[i + 1].X) i++;
            float x0 = pts[i].X, y0 = pts[i].Y, x1 = pts[i + 1].X, y1 = pts[i + 1].Y, dx = Math.Max(1e-5f, x1 - x0), t = (x - x0) / dx;
            float dm = (y1 - y0) / dx;
            float m0 = dm, m1 = dm;
            if (i > 0) m0 = Slope((y0 - pts[i - 1].Y) / Math.Max(1e-5f, x0 - pts[i - 1].X), dm, x0 - pts[i - 1].X, dx);
            if (i < n - 2) m1 = Slope(dm, (pts[i + 2].Y - y1) / Math.Max(1e-5f, pts[i + 2].X - x1), dx, pts[i + 2].X - x1);
            float t2 = t * t, t3 = t2 * t, r = (2 * t3 - 3 * t2 + 1) * y0 + (t3 - 2 * t2 + t) * dx * m0 + (-2 * t3 + 3 * t2) * y1 + (t3 - t2) * dx * m1;
            return r < 0f ? 0f : (r > 1f ? 1f : r);
        }
        public float EvalHueSat(float r, float g, float b) {
            float mx = Math.Max(r, Math.Max(g, b)), mn = Math.Min(r, Math.Min(g, b)), d = mx - mn; if (d < 1e-5f) return GlobalSat;
            float h = (mx == r) ? ((g - b) / d + (g < b ? 6f : 0f)) : (mx == g ? ((b - r) / d + 2f) : ((r - g) / d + 4f));
            int i0 = ((int)Math.Floor(h)) % 6; float f = h - (float)Math.Floor(h);
            return GlobalSat * (HueSatGain[i0] * (1f - f) + HueSatGain[i0 + 1] * f);
        }
    }

    public class FitsPlaneData
    {
        public int Width;
        public int Height;
        public int FullWidth;
        public int FullHeight;
        public bool IsColor;
        public string BayerPattern;
        public string Filter;
        public string ObjectName;
        public double ExposureSec;
        public float[] R;
        public float[] G;
        public float[] B;
        public string FileName;
        public bool IsScrambled;
        private float[] _cr, _cg, _cb;
        // Hot-pixel-cleaned channels, kept so that moving a slider does not repeat the work
        public float[] Clean(int c)
        {
            if (c == 0) return _cr ?? (_cr = FitsImageRenderer.CleanHotPixels(R, Width, Height));
            if (c == 1) return _cg ?? (_cg = FitsImageRenderer.CleanHotPixels(G, Width, Height));
            return _cb ?? (_cb = FitsImageRenderer.CleanHotPixels(B, Width, Height));
        }
        public void Touch() { _cr = _cg = _cb = null; }
    }

       public static class CalibrationCache
    {
        private static readonly Dictionary<string, FitsPlaneData> _cache = new Dictionary<string, FitsPlaneData>(StringComparer.OrdinalIgnoreCase);
        public static string LastCalibrationStatus = "";

        public static void Clear()
        {
            lock (_cache) { _cache.Clear(); }
            LastCalibrationStatus = "";
        }

        public static void ApplyCalibration(FitsPlaneData light, string masterDarkPath, string masterFlatPath)
        {
            LastCalibrationStatus = "";
            if (light == null || light.R == null) return;

            string darkErr, flatErr;
            FitsPlaneData dark = LoadMaster(masterDarkPath, out darkErr);
            FitsPlaneData flat = ResolveMasterFlat(masterFlatPath, light.Filter, out flatErr);

            bool hasDark = false;
            bool hasFlat = false;
            var notes = new List<string>();

            if (dark != null)
            {
                dark = AdaptMasterToLight(dark, light);
                if (dark.Width == light.Width && dark.Height == light.Height && dark.IsColor == light.IsColor)
                {
                    hasDark = true;
                }
                else
                {
                    notes.Add(string.Format("Dark mismatch ({0}x{1} {2} vs Light {3}x{4} {5})",
                        dark.Width, dark.Height, dark.IsColor ? "RGB" : "Mono/CFA",
                        light.Width, light.Height, light.IsColor ? "RGB" : "Mono/CFA"));
                }
            }
            else if (!string.IsNullOrWhiteSpace(darkErr))
            {
                notes.Add("Dark error: " + darkErr);
            }

            if (flat != null)
            {
                flat = AdaptMasterToLight(flat, light);
                if (flat.Width == light.Width && flat.Height == light.Height && flat.IsColor == light.IsColor)
                {
                    hasFlat = true;
                }
                else
                {
                    notes.Add(string.Format("Flat mismatch ({0}x{1} {2} vs Light {3}x{4} {5})",
                        flat.Width, flat.Height, flat.IsColor ? "RGB" : "Mono/CFA",
                        light.Width, light.Height, light.IsColor ? "RGB" : "Mono/CFA"));
                }
            }
            else if (!string.IsNullOrWhiteSpace(flatErr))
            {
                notes.Add("Flat error: " + flatErr);
            }
            if (!hasDark && !hasFlat)

            {
                if (notes.Count > 0) LastCalibrationStatus = " [" + string.Join("; ", notes) + "]";
                return;
            }

            float flatNormR = hasFlat ? ComputeMedian(flat.R) : 1f;
            float flatNormG = (hasFlat && flat.IsColor) ? ComputeMedian(flat.G) : flatNormR;
            float flatNormB = (hasFlat && flat.IsColor) ? ComputeMedian(flat.B) : flatNormR;

            if (flatNormR <= 1e-5f) flatNormR = 1f;
            if (flatNormG <= 1e-5f) flatNormG = 1f;
            if (flatNormB <= 1e-5f) flatNormB = 1f;

            float pedR = (!hasDark && hasFlat) ? EstimatePedestal(light.R) : 0f;
            float pedG = (!hasDark && hasFlat && light.IsColor) ? EstimatePedestal(light.G) : 0f;
            float pedB = (!hasDark && hasFlat && light.IsColor) ? EstimatePedestal(light.B) : 0f;

            int len = light.R.Length;
            for (int i = 0; i < len; i++)
            {
                float rv = light.R[i];
                if (hasDark) rv = Math.Max(0f, rv - dark.R[i]);
                else if (pedR > 0f) rv = Math.Max(0f, rv - pedR);

                if (hasFlat)
                {
                    float fv = flat.R[i] / flatNormR;
                    if (fv > 0.1f) rv /= fv;
                }
                light.R[i] = Math.Max(0f, Math.Min(1f, rv));

                if (light.IsColor)
                {
                    float gv = light.G[i];
                    float bv = light.B[i];
                    if (hasDark)
                    {
                        gv = Math.Max(0f, gv - dark.G[i]);
                        bv = Math.Max(0f, bv - dark.B[i]);
                    }
                    else
                    {
                        if (pedG > 0f) gv = Math.Max(0f, gv - pedG);
                        if (pedB > 0f) bv = Math.Max(0f, bv - pedB);
                    }

                    if (hasFlat)
                    {
                        float fg = flat.G[i] / flatNormG;
                        float fb = flat.B[i] / flatNormB;
                        if (fg > 0.1f) gv /= fg;
                        if (fb > 0.1f) bv /= fb;
                    }
                    light.G[i] = Math.Max(0f, Math.Min(1f, gv));
                    light.B[i] = Math.Max(0f, Math.Min(1f, bv));
                }
            }

            string calTag = (hasDark && hasFlat) ? "Cal: D+F" : (hasDark ? "Cal: Dark" : "Cal: Flat");
            if (notes.Count > 0) calTag += " (" + string.Join("; ", notes) + ")";
            LastCalibrationStatus = " [" + calTag + "]";
        }

        private static FitsPlaneData AdaptMasterToLight(FitsPlaneData master, FitsPlaneData light)
        {
            if (master == null || light == null) return master;
            if (master.Width == light.Width && master.Height == light.Height && master.IsColor == light.IsColor)
                return master;

            int lw = light.Width;
            int lh = light.Height;
            int mw = master.Width;
            int mh = master.Height;

            // Case 1: Master is 1-channel CFA (IsColor == false) and Light is debayered OSC (IsColor == true)
            if (!master.IsColor && light.IsColor)
            {
                var rOut = new float[lw * lh];
                var gOut = new float[lw * lh];
                var bOut = new float[lw * lh];

                if (mw == lw && mh == lh)
                {
                    FitsImageRenderer.DebayerFromFloatBuffer(master.R, mw, mh, light.BayerPattern, rOut, gOut, bOut);
                }
                else if (mw == lw * 2 && mh == lh * 2)
                {
                    string pat = (light.BayerPattern ?? "RGGB").Trim().ToUpperInvariant();
                    int rOffX = 0, rOffY = 0, bOffX = 1, bOffY = 1, g1OffX = 1, g1OffY = 0, g2OffX = 0, g2OffY = 1;
                    if (pat == "BGGR") { bOffX = 0; bOffY = 0; g1OffX = 1; g1OffY = 0; g2OffX = 0; g2OffY = 1; rOffX = 1; rOffY = 1; }
                    else if (pat == "GRBG") { g1OffX = 0; g1OffY = 0; rOffX = 1; rOffY = 0; bOffX = 0; bOffY = 1; g2OffX = 1; g2OffY = 1; }
                    else if (pat == "GBRG") { g1OffX = 0; g1OffY = 0; bOffX = 1; bOffY = 0; rOffX = 0; rOffY = 1; g2OffX = 1; g2OffY = 1; }

                    for (int y = 0; y < lh; y++)
                    {
                        int sy = y * 2;
                        for (int x = 0; x < lw; x++)
                        {
                            int sx = x * 2;
                            int dst = y * lw + x;
                            rOut[dst] = master.R[(sy + rOffY) * mw + (sx + rOffX)];
                            gOut[dst] = 0.5f * (master.R[(sy + g1OffY) * mw + (sx + g1OffX)] + master.R[(sy + g2OffY) * mw + (sx + g2OffX)]);
                            bOut[dst] = master.R[(sy + bOffY) * mw + (sx + bOffX)];
                        }
                    }
                }
                else
                {
                    for (int y = 0; y < lh; y++)
                    {
                        int sy = Math.Min(mh - 1, (int)((long)y * mh / lh));
                        for (int x = 0; x < lw; x++)
                        {
                            int sx = Math.Min(mw - 1, (int)((long)x * mw / lw));
                            float v = master.R[sy * mw + sx];
                            int dst = y * lw + x;
                            rOut[dst] = v;
                            gOut[dst] = v;
                            bOut[dst] = v;
                        }
                    }
                }

                return new FitsPlaneData
                {
                    Width = lw,
                    Height = lh,
                    FullWidth = master.FullWidth,
                    FullHeight = master.FullHeight,
                    IsColor = true,
                    BayerPattern = light.BayerPattern,
                    R = rOut,
                    G = gOut,
                    B = bOut,
                    FileName = master.FileName
                };
            }

            // Case 2: Both have same color mode, just different downsample step
            if (master.IsColor == light.IsColor && (mw != lw || mh != lh))
            {
                var rOut = new float[lw * lh];
                var gOut = light.IsColor ? new float[lw * lh] : null;
                var bOut = light.IsColor ? new float[lw * lh] : null;

                for (int y = 0; y < lh; y++)
                {
                    int sy = Math.Min(mh - 1, (int)((long)y * mh / lh));
                    for (int x = 0; x < lw; x++)
                    {
                        int sx = Math.Min(mw - 1, (int)((long)x * mw / lw));
                        int src = sy * mw + sx;
                        int dst = y * lw + x;
                        rOut[dst] = master.R[src];
                        if (light.IsColor)
                        {
                            gOut[dst] = master.G[src];
                            bOut[dst] = master.B[src];
                        }
                    }
                }

                return new FitsPlaneData
                {
                    Width = lw,
                    Height = lh,
                    FullWidth = master.FullWidth,
                    FullHeight = master.FullHeight,
                    IsColor = light.IsColor,
                    BayerPattern = master.BayerPattern,
                    R = rOut,
                    G = gOut,
                    B = bOut,
                    FileName = master.FileName
                };
            }

            return master;
        }

        private static float EstimatePedestal(float[] arr)

        {
            int step = Math.Max(1, arr.Length / 10000);
            var list = new List<float>(arr.Length / step + 1);
            for (int i = 0; i < arr.Length; i += step)
            {
                if (arr[i] > 0f) list.Add(arr[i]);
            }
            if (list.Count < 10) return 0f;
            list.Sort();
            return list[(int)(list.Count * 0.02)] * 0.85f;
        }

        private static FitsPlaneData ResolveMasterFlat(string pathOrFolder, string filterName, out string err)
        {
            err = "";
            if (string.IsNullOrWhiteSpace(pathOrFolder)) return null;
            if (File.Exists(pathOrFolder)) return LoadMaster(pathOrFolder, out err);

            if (Directory.Exists(pathOrFolder))
            {
                string cleanFilter = (filterName ?? "").Trim();
                string[] files = null;
                try
                {
                    var list = new List<string>();
                    list.AddRange(Directory.GetFiles(pathOrFolder, "*.fit*"));
                    list.AddRange(Directory.GetFiles(pathOrFolder, "*.xisf"));
                    files = list.ToArray();
                }
                catch { }
                if (files == null || files.Length == 0) return null;

                if (!string.IsNullOrWhiteSpace(cleanFilter) && !cleanFilter.Equals("NoFilter", StringComparison.OrdinalIgnoreCase))
                {
                    foreach (string f in files)
                    {
                        string name = Path.GetFileNameWithoutExtension(f);
                        if (Regex.IsMatch(name, @"(?:^|[_\-\s])" + Regex.Escape(cleanFilter) + @"(?:$|[_\-\s])", RegexOptions.IgnoreCase))
                            return LoadMaster(f, out err);
                    }
                }
                return LoadMaster(files[0], out err);
            }
            return null;
        }

        private static FitsPlaneData LoadMaster(string filePath, out string err)
        {
            err = "";
            if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return null;
            lock (_cache)
            {
                FitsPlaneData cached;
                if (_cache.TryGetValue(filePath, out cached)) return cached;
                try
                {
                    var loaded = filePath.EndsWith(".xisf", StringComparison.OrdinalIgnoreCase)
                        ? XisfImageLoader.LoadXisfPlanes(filePath)
                        : FitsImageRenderer.LoadFitsPlanes(filePath);
                    _cache[filePath] = loaded;
                    return loaded;
                }
                catch (Exception ex)
                {
                    err = ex.Message;
                    return null;
                }
            }
        }

        private static float ComputeMedian(float[] arr)
        {
            int step = Math.Max(1, arr.Length / 10000);
            var list = new List<float>(arr.Length / step + 1);
            for (int i = 0; i < arr.Length; i += step)
            {
                if (arr[i] > 0f) list.Add(arr[i]);
            }
            if (list.Count == 0) return 1f;
            list.Sort();
            return list[list.Count / 2];
        }
    }


               public static class XisfImageLoader
    {
        public static bool IsXisf(string path)
        {
            try
            {
                using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                {
                    byte[] b = new byte[8];
                    return fs.Read(b, 0, 8) == 8 && Encoding.ASCII.GetString(b) == "XISF0100";
                }
            }
            catch { return false; }
        }

        public static System.Xml.XmlDocument ReadHeader(string path)
        {
            using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            {
                byte[] sig = new byte[16];
                if (fs.Read(sig, 0, 16) < 16 || Encoding.ASCII.GetString(sig, 0, 8) != "XISF0100") return null;
                int len = BitConverter.ToInt32(sig, 8);
                if (len <= 0 || len > 64000000 || len + 16L > fs.Length) return null;
                byte[] h = new byte[len];
                int off = 0, n;
                while (off < len && (n = fs.Read(h, off, len - off)) > 0) off += n;
                if (off < len) return null;
                var doc = new System.Xml.XmlDocument();
                doc.LoadXml(Encoding.UTF8.GetString(h).TrimEnd('\0'));
                return doc;
            }
        }

        public static Dictionary<string, string> ReadKeywords(System.Xml.XmlDocument doc)
        {
            var d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (System.Xml.XmlNode kw in doc.SelectNodes("//*[local-name()='FITSKeyword']"))
                if (kw.Attributes["name"] != null && kw.Attributes["value"] != null)
                    d[kw.Attributes["name"].Value.Trim()] = kw.Attributes["value"].Value.Trim().Trim('\'').Trim();
            return d;
        }

        // True for raw subs written by N.I.N.A., false for calibrated or processed files from PixInsight
        public static bool IsNinaSub(string path)
        {
            try
            {
                var doc = ReadHeader(path);
                if (doc == null) return false;
                var app = doc.SelectSingleNode("//*[local-name()='Property'][@id='XISF:CreatorApplication']");
                if (app == null) return false;
                string v = app.InnerText + (app.Attributes["value"] != null ? app.Attributes["value"].Value : "");
                return v.IndexOf("N.I.N.A", StringComparison.OrdinalIgnoreCase) >= 0;
            }
            catch { return false; }
        }

        public static bool IsComplete(string path)
        {
            var doc = ReadHeader(path);
            if (doc == null) return false;
            long size = new FileInfo(path).Length;
            bool any = false;
            foreach (System.Xml.XmlNode n in doc.SelectNodes("//*[@location]"))
            {
                string[] p = n.Attributes["location"].Value.Split(':');
                if (p.Length < 3 || p[0] != "attachment") continue;
                any = true;
                if (long.Parse(p[1]) + long.Parse(p[2]) > size) return false;
            }
            return any;
        }

        private static byte[] Lz4Decode(byte[] src, int size)
        {
            byte[] dst = new byte[size];
            int s = 0, d = 0;
            while (s < src.Length)
            {
                int token = src[s++], lit = token >> 4, x;
                if (lit == 15) do { x = src[s++]; lit += x; } while (x == 255);
                Buffer.BlockCopy(src, s, dst, d, lit);
                s += lit; d += lit;
                if (s >= src.Length) break;
                int back = src[s] | (src[s + 1] << 8); s += 2;
                int len = token & 15;
                if (len == 15) do { x = src[s++]; len += x; } while (x == 255);
                len += 4;
                if (back == 0 || back > d) throw new Exception("Damaged LZ4 data in XISF file.");
                for (int i = 0; i < len; i++, d++) dst[d] = dst[d - back];
            }
            if (d != size) throw new Exception("Incomplete LZ4 data in XISF file.");
            return dst;
        }

        public static FitsPlaneData LoadXisfPlanes(string filePath)
        {
            using (var fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            {
                byte[] sig = new byte[16];
                if (fs.Read(sig, 0, 16) < 16 || Encoding.ASCII.GetString(sig, 0, 8) != "XISF0100")
                    throw new Exception("Invalid XISF file signature.");

                int headerLen = BitConverter.ToInt32(sig, 8);
                byte[] hdrBytes = new byte[headerLen];
                if (fs.Read(hdrBytes, 0, headerLen) < headerLen)
                    throw new Exception("Incomplete XISF XML header.");

                string xmlStr = Encoding.UTF8.GetString(hdrBytes);
                var doc = new System.Xml.XmlDocument();
                doc.LoadXml(xmlStr);

                var imgNode = doc.SelectSingleNode("//*[local-name()='Image']");
                if (imgNode == null) throw new Exception("No Image element found in XISF.");

                string geom = imgNode.Attributes["geometry"] != null ? imgNode.Attributes["geometry"].Value : "";
                string sampleFormat = imgNode.Attributes["sampleFormat"] != null ? imgNode.Attributes["sampleFormat"].Value : "Float32";
                string colorSpace = imgNode.Attributes["colorSpace"] != null ? imgNode.Attributes["colorSpace"].Value : "Gray";
                string location = imgNode.Attributes["location"] != null ? imgNode.Attributes["location"].Value : "";
                string compression = imgNode.Attributes["compression"] != null ? imgNode.Attributes["compression"].Value : "";

                var kws = ReadKeywords(doc);
                string kwFilter, kwObject, kwExp; double expSec = 0;
                if (!kws.TryGetValue("FILTER", out kwFilter)) kwFilter = "";
                if (!kws.TryGetValue("OBJECT", out kwObject)) kwObject = "";
                if (kws.TryGetValue("EXPTIME", out kwExp) || kws.TryGetValue("EXPOSURE", out kwExp))
                    double.TryParse(kwExp, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out expSec);

                string bayerPat = "";
                var kwNodes = doc.SelectNodes("//*[local-name()='FITSKeyword']");
                if (kwNodes != null)
                {
                    foreach (System.Xml.XmlNode kw in kwNodes)
                    {
                        if (kw.Attributes["name"] != null && kw.Attributes["name"].Value.Equals("BAYERPAT", StringComparison.OrdinalIgnoreCase))
                        {
                            bayerPat = (kw.Attributes["value"] != null ? kw.Attributes["value"].Value : "").Trim('\'', ' ');
                            break;
                        }
                    }
                }

                string[] gParts = geom.Split(':');
                int width = int.Parse(gParts[0]);
                int height = int.Parse(gParts[1]);
                int channels = gParts.Length > 2 ? int.Parse(gParts[2]) : 1;

                string[] locParts = location.Split(':');
                if (locParts.Length < 3 || locParts[0] != "attachment")
                    throw new Exception("Unsupported XISF data location.");

                long dataOffset = long.Parse(locParts[1]);
                long dataSize = long.Parse(locParts[2]);

                fs.Seek(dataOffset, SeekOrigin.Begin);
                byte[] filePayload = new byte[dataSize];
                int readTotal = 0;
                while (readTotal < filePayload.Length)
                {
                    int r = fs.Read(filePayload, readTotal, filePayload.Length - readTotal);
                    if (r <= 0) break;
                    readTotal += r;
                }

                byte[] raw = DecompressIfNeeded(filePayload, compression);

                int outW = width;
                int outH = height;
                int totalPixels = outW * outH;

                bool isColor = (channels >= 3) || colorSpace.Equals("RGB", StringComparison.OrdinalIgnoreCase) || !string.IsNullOrWhiteSpace(bayerPat);
                string pat = (bayerPat ?? "").Trim().ToUpperInvariant();

                float[] rBuf = new float[totalPixels];
                float[] gBuf = isColor ? new float[totalPixels] : null;
                float[] bBuf = isColor ? new float[totalPixels] : null;

                if (channels >= 3 || colorSpace.Equals("RGB", StringComparison.OrdinalIgnoreCase))
                {
                    Parallel.For(0, outH, y =>
                    {
                        int rowOff = y * outW;
                        for (int x = 0; x < outW; x++)
                        {
                            int idx = rowOff + x;
                            rBuf[idx] = ReadXisfSample(raw, idx, sampleFormat);
                            gBuf[idx] = ReadXisfSample(raw, totalPixels + idx, sampleFormat);
                            bBuf[idx] = ReadXisfSample(raw, (totalPixels * 2) + idx, sampleFormat);
                        }
                    });
                }
                else if (!string.IsNullOrWhiteSpace(pat) && pat.Length >= 4)
                {
                    float[] cfa = new float[totalPixels];
                    Parallel.For(0, totalPixels, i =>
                    {
                        cfa[i] = ReadXisfSample(raw, i, sampleFormat);
                    });
                    FitsImageRenderer.DebayerFromFloatBuffer(cfa, outW, outH, pat, rBuf, gBuf, bBuf);
                }
                else
                {
                    Parallel.For(0, totalPixels, i =>
                    {
                        rBuf[i] = ReadXisfSample(raw, i, sampleFormat);
                    });
                }

                return new FitsPlaneData
                {
                    Width = outW,
                    Height = outH,
                    FullWidth = width,
                    FullHeight = height,
                    IsColor = isColor,
                    BayerPattern = pat,
                    Filter = kwFilter,
                    ObjectName = kwObject,
                    ExposureSec = expSec,
                    R = rBuf,
                    G = gBuf,
                    B = bBuf,
                    FileName = Path.GetFileName(filePath)
                };
            }
        }
        private static byte[] DecompressIfNeeded(byte[] payload, string compression)
        {
            if (string.IsNullOrWhiteSpace(compression))
                return payload;

            string[] parts = compression.Split(':');
            string codec = parts[0].ToLowerInvariant();
            int uncompressedSize = parts.Length > 1 ? int.Parse(parts[1]) : 0;
            int itemSize = parts.Length > 2 ? int.Parse(parts[2]) : 1;

            if (codec.StartsWith("lz4"))
            {
                byte[] un = Lz4Decode(payload, uncompressedSize);
                return codec.EndsWith("+sh") && itemSize > 1 ? UnshuffleBytes(un, itemSize) : un;
            }
            if (!codec.StartsWith("zlib"))
                throw new Exception("Unsupported XISF compression (" + codec + "). Save master with zlib or no compression in PixInsight.");

            byte[] decompressed = new byte[uncompressedSize];
            using (var ms = new MemoryStream(payload, 2, payload.Length - 2))
            using (var ds = new System.IO.Compression.DeflateStream(ms, System.IO.Compression.CompressionMode.Decompress))
            {
                int offset = 0;
                while (offset < uncompressedSize)
                {
                    int r = ds.Read(decompressed, offset, uncompressedSize - offset);
                    if (r <= 0) break;
                    offset += r;
                }
            }

            if (codec.EndsWith("+sh") && itemSize > 1)
                return UnshuffleBytes(decompressed, itemSize);

            return decompressed;
        }

        private static byte[] UnshuffleBytes(byte[] shuffled, int itemSize)
        {
            int count = shuffled.Length / itemSize;
            byte[] output = new byte[shuffled.Length];
            for (int b = 0; b < itemSize; b++)
            {
                int srcPlane = b * count;
                for (int i = 0; i < count; i++)
                {
                    output[i * itemSize + b] = shuffled[srcPlane + i];
                }
            }
            return output;
        }

        private static float ReadXisfSample(byte[] raw, int index, string format)
        {
            if (format == "Float32")
            {
                int pos = index * 4;
                if (pos + 3 >= raw.Length) return 0f;
                float v = BitConverter.ToSingle(raw, pos);
                return float.IsNaN(v) || float.IsInfinity(v) ? 0f : Math.Max(0f, Math.Min(1f, v));
            }
            if (format == "Float64")
            {
                int pos = index * 8;
                if (pos + 7 >= raw.Length) return 0f;
                double v = BitConverter.ToDouble(raw, pos);
                return double.IsNaN(v) || double.IsInfinity(v) ? 0f : (float)Math.Max(0.0, Math.Min(1.0, v));
            }
            if (format == "UInt16")
            {
                int pos = index * 2;
                if (pos + 1 >= raw.Length) return 0f;
                ushort v = BitConverter.ToUInt16(raw, pos);
                return v / 65535f;
            }
            if (format == "UInt8")
            {
                if (index >= raw.Length) return 0f;
                return raw[index] / 255f;
            }
            if (format == "UInt32")
            {
                int pos = index * 4;
                if (pos + 3 >= raw.Length) return 0f;
                uint v = BitConverter.ToUInt32(raw, pos);
                return (float)(v / 4294967295.0);
            }
            return 0f;
        }
    }


    public class HeaderInfo
    {
        public readonly Dictionary<string, string> Cards = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        public string Creator = "";

        public string Text(params string[] keys) { foreach (string k in keys) { string v; if (Cards.TryGetValue(k, out v) && !string.IsNullOrWhiteSpace(v)) return v; } return null; }
        public double? Number(params string[] keys)
        {
            foreach (string k in keys) { string v; double d; if (Cards.TryGetValue(k, out v) && double.TryParse(v, NumberStyles.Float, CultureInfo.InvariantCulture, out d)) return d; }
            return null;
        }

        public static HeaderInfo Read(string path)
        {
            var h = new HeaderInfo();
            try
            {
                using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 65536))
                {
                    byte[] sig = new byte[16];
                    if (fs.Read(sig, 0, 16) == 16 && Encoding.ASCII.GetString(sig, 0, 8) == "XISF0100")
                    {
                        int len = BitConverter.ToInt32(sig, 8);
                        if (len <= 0 || len > 33554432) return h;
                        byte[] b = new byte[Math.Min(len, fs.Length - 16)]; int off = 0, n;
                        while (off < b.Length && (n = fs.Read(b, off, b.Length - off)) > 0) off += n;
                        string xml = Encoding.UTF8.GetString(b, 0, off);
                        foreach (Match m in Regex.Matches(xml, @"<FITSKeyword\b[^>]*>"))
                        {
                            var kn = Regex.Match(m.Value, @"\bname=""([^""]*)"""); var kv = Regex.Match(m.Value, @"\bvalue=""([^""]*)""");
                            if (kn.Success && kv.Success && !h.Cards.ContainsKey(kn.Groups[1].Value.Trim())) h.Cards[kn.Groups[1].Value.Trim()] = WebUtility.HtmlDecode(kv.Groups[1].Value).Trim().Trim('\'').Trim();
                        }
                        var c = Regex.Match(xml, @"<Property\b[^>]*id=""XISF:CreatorApplication""[^>]*?(?:value=""([^""]*)""[^>]*/>|>([^<]*)<)");
                        if (c.Success) h.Creator = WebUtility.HtmlDecode(c.Groups[1].Value + c.Groups[2].Value).Trim();
                        return h;
                    }
                    // FITS: strict 80-character cards until END, however long the header is
                    fs.Seek(0, SeekOrigin.Begin);
                    byte[] block = new byte[2880]; int total = 0, got;
                    while (total < 576000)
                    {
                        got = 0; int r; while (got < 2880 && (r = fs.Read(block, got, 2880 - got)) > 0) got += r;
                        for (int p = 0; p + 80 <= got; p += 80)
                        {
                            string card = Encoding.ASCII.GetString(block, p, 80), key = card.Substring(0, 8).Trim();
                            if (key == "END") { h.Creator = h.Text("SWCREATE", "CREATOR", "PROGRAM") ?? ""; return h; }
                            if (card[8] != '=' || key == "" || h.Cards.ContainsKey(key)) continue;
                            string v = card.Substring(10).TrimStart();
                            if (v.StartsWith("'")) { int q = 1; var sb = new StringBuilder(); while (q < v.Length) { if (v[q] == '\'') { if (q + 1 < v.Length && v[q + 1] == '\'') { sb.Append('\''); q += 2; continue; } break; } sb.Append(v[q++]); } v = sb.ToString(); }
                            else { int sl = v.IndexOf('/'); if (sl >= 0) v = v.Substring(0, sl); }
                            h.Cards[key] = v.Trim();
                        }
                        total += got; if (got < 2880) break;
                    }
                }
            }
            catch { }
            return h;
        }
    }

    // ==================== Clouds and obstructions ====================

    // Reads the raw values of an uncompressed, ZLIB or LZ4 XISF image, without turning them into color
    public static class XisfRaw
    {
        public static float[] Read(string path, out int w, out int h)
        {
            using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            {
                w = h = 0; byte[] sig = new byte[16];
                if (fs.Read(sig, 0, 16) < 16 || Encoding.ASCII.GetString(sig, 0, 8) != "XISF0100") return null;
                int len = BitConverter.ToInt32(sig, 8); if (len <= 0 || len > 64000000) return null;
                byte[] head = new byte[len]; int o = 0, n; while (o < len && (n = fs.Read(head, o, len - o)) > 0) o += n;
                var img = Regex.Match(Encoding.UTF8.GetString(head), "<Image\\b[^>]*>"); if (!img.Success) return null;
                Func<string, string> at = k => Regex.Match(img.Value, "\\b" + k + "=\"([^\"]*)\"").Groups[1].Value;
                string[] g = at("geometry").Split(':'), loc = at("location").Split(':'); if (g.Length < 2 || loc.Length < 3 || loc[0] != "attachment") return null;
                w = int.Parse(g[0]); h = int.Parse(g[1]); byte[] data = new byte[long.Parse(loc[2])]; fs.Seek(long.Parse(loc[1]), SeekOrigin.Begin);
                o = 0; while (o < data.Length && (n = fs.Read(data, o, data.Length - o)) > 0) o += n; if (o < data.Length) return null;
                byte[] raw = DecompressIfNeeded(data, at("compression")); string fmt = at("sampleFormat"); var a = new float[w * h];
                Parallel.For(0, a.Length, i => { a[i] = ReadXisfSample(raw, i, fmt) * 65535f; });
                return a;
            }
        }

        private static byte[] Lz4Decode(byte[] src, int size)
        {
            byte[] dst = new byte[size];
            int s = 0, d = 0;
            while (s < src.Length)
            {
                int token = src[s++], lit = token >> 4, x;
                if (lit == 15) do { x = src[s++]; lit += x; } while (x == 255);
                Buffer.BlockCopy(src, s, dst, d, lit);
                s += lit; d += lit;
                if (s >= src.Length) break;
                int back = src[s] | (src[s + 1] << 8); s += 2;
                int len = token & 15;
                if (len == 15) do { x = src[s++]; len += x; } while (x == 255);
                len += 4;
                if (back == 0 || back > d) throw new Exception("Damaged LZ4 data in XISF file.");
                for (int i = 0; i < len; i++, d++) dst[d] = dst[d - back];
            }
            if (d != size) throw new Exception("Incomplete LZ4 data in XISF file.");
            return dst;
        }

        private static byte[] DecompressIfNeeded(byte[] payload, string compression)
        {
            if (string.IsNullOrWhiteSpace(compression))
                return payload;

            string[] parts = compression.Split(':');
            string codec = parts[0].ToLowerInvariant();
            int uncompressedSize = parts.Length > 1 ? int.Parse(parts[1]) : 0;
            int itemSize = parts.Length > 2 ? int.Parse(parts[2]) : 1;

            if (codec.StartsWith("lz4"))
            {
                byte[] un = Lz4Decode(payload, uncompressedSize);
                return codec.EndsWith("+sh") && itemSize > 1 ? UnshuffleBytes(un, itemSize) : un;
            }
            if (!codec.StartsWith("zlib"))
                throw new Exception("Unsupported XISF compression (" + codec + "). Save master with zlib or no compression in PixInsight.");

            byte[] decompressed = new byte[uncompressedSize];
            using (var ms = new MemoryStream(payload, 2, payload.Length - 2))
            using (var ds = new System.IO.Compression.DeflateStream(ms, System.IO.Compression.CompressionMode.Decompress))
            {
                int offset = 0;
                while (offset < uncompressedSize)
                {
                    int r = ds.Read(decompressed, offset, uncompressedSize - offset);
                    if (r <= 0) break;
                    offset += r;
                }
            }

            if (codec.EndsWith("+sh") && itemSize > 1)
                return UnshuffleBytes(decompressed, itemSize);

            return decompressed;
        }

        private static byte[] UnshuffleBytes(byte[] shuffled, int itemSize)
        {
            int count = shuffled.Length / itemSize;
            byte[] output = new byte[shuffled.Length];
            for (int b = 0; b < itemSize; b++)
            {
                int srcPlane = b * count;
                for (int i = 0; i < count; i++)
                {
                    output[i * itemSize + b] = shuffled[srcPlane + i];
                }
            }
            return output;
        }

        private static float ReadXisfSample(byte[] raw, int index, string format)
        {
            if (format == "Float32")
            {
                int pos = index * 4;
                if (pos + 3 >= raw.Length) return 0f;
                float v = BitConverter.ToSingle(raw, pos);
                return float.IsNaN(v) || float.IsInfinity(v) ? 0f : Math.Max(0f, Math.Min(1f, v));
            }
            if (format == "Float64")
            {
                int pos = index * 8;
                if (pos + 7 >= raw.Length) return 0f;
                double v = BitConverter.ToDouble(raw, pos);
                return double.IsNaN(v) || double.IsInfinity(v) ? 0f : (float)Math.Max(0.0, Math.Min(1.0, v));
            }
            if (format == "UInt16")
            {
                int pos = index * 2;
                if (pos + 1 >= raw.Length) return 0f;
                ushort v = BitConverter.ToUInt16(raw, pos);
                return v / 65535f;
            }
            if (format == "UInt8")
            {
                if (index >= raw.Length) return 0f;
                return raw[index] / 255f;
            }
            if (format == "UInt32")
            {
                int pos = index * 4;
                if (pos + 3 >= raw.Length) return 0f;
                uint v = BitConverter.ToUInt32(raw, pos);
                return (float)(v / 4294967295.0);
            }
            return 0f;
        }

    }

    // What one image shows of the sky
    public class FrameSky
    {
        public string Path, Target = "", Filter = "", Group = "", Reason;
        public int Width, Height, Stars;
        public double RA, Dec, Focal; public bool HasPos;
        public float[] Flux = new float[0];             // brightest stars, brightest first
        public int[] Tiles = new int[SkyCheck.N * SkyCheck.N]; // stars per part of the image
        public DateTime When;
        public bool Bad;
        public float SkyLevel, Noise; public List<int> Spots = new List<int>(); // spots: star positions in the half-size image
        public double Level = 1;                         // brightness of the stars compared with the clear images
    }

    // Finds images where clouds dim the stars, or where something blocks part of the view.
    // Each image is compared only with others of the same target, filter, exposure and camera.
    public static class SkyCheck
    {
        public const string FolderName = "_Obstructed", RejectedName = "_Rejected";
        public const int N = 6, MinFrames = 5, Ranks = 60;

        public static FrameSky Measure(string path) { return Measure(path, null, null); }
        // before gets the untouched pixels, after gets them with the sky taken away
        public static FrameSky Measure(string path, Action<HeaderInfo, float[], int, int> before, Action<HeaderInfo, float[], int, int, FrameSky> after)
        {
            var h = HeaderInfo.Read(path);
            int w, ht; float[] px = ReadPixels(path, h, out w, out ht);
            if (px == null || w < 200 || ht < 200) return null;
            var f = new FrameSky { Path = path, Width = w, Height = ht, Target = (h.Text("OBJECT", "OBJNAME") ?? "").Trim(), Filter = (h.Text("FILTER") ?? "").Trim() };
            Func<string, string> num = k => { double? v = h.Number(k); return v.HasValue ? Math.Round(v.Value, 2).ToString(CultureInfo.InvariantCulture) : ""; };
            f.Group = string.Join("|", new[] { f.Target.ToLowerInvariant(), f.Filter.ToLowerInvariant(), num("EXPTIME") == "" ? num("EXPOSURE") : num("EXPTIME"), num("GAIN"), num("XBINNING"), w + "x" + ht, h.Text("INSTRUME") ?? "" }); f.Focal = h.Number("FOCALLEN") ?? 0;
            double? ra = h.Number("RA"), de = h.Number("DEC");
            if (ra.HasValue && de.HasValue) { f.RA = ra.Value; f.Dec = de.Value; f.HasPos = true; }
            DateTime dt; if (DateTime.TryParse(h.Text("DATE-OBS") ?? "", CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out dt)) f.When = dt; else f.When = File.GetLastWriteTimeUtc(path);
            if (before != null) before(h, px, w, ht);
            FindStars(px, w, ht, f);
            if (after != null) after(h, px, w, ht, f);
            return f;
        }

        public static float[] ReadPixels(string path, HeaderInfo h, out int w, out int ht)
        {
            w = ht = 0;
            if (path.EndsWith(".xisf", StringComparison.OrdinalIgnoreCase)) return XisfRaw.Read(path, out w, out ht);
            double? bp = h.Number("BITPIX"), n1 = h.Number("NAXIS1"), n2 = h.Number("NAXIS2");
            if (!bp.HasValue || !n1.HasValue || !n2.HasValue) return null;
            w = (int)n1.Value; ht = (int)n2.Value; int bits = (int)bp.Value, by = Math.Abs(bits) / 8; if (by < 1 || by > 8 || w < 1 || ht < 1 || (long)w * ht > 250000000L) return null;
            double zero = h.Number("BZERO") ?? 0, scale = h.Number("BSCALE") ?? 1; if (scale == 0) scale = 1; if (bits < 0) scale *= 1.0;
            var a = new float[w * ht];
            using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1048576))
            {
                byte[] c = new byte[80]; long start = -1;
                for (long p = 0; p < 576000; p += 80) { if (fs.Read(c, 0, 80) < 80) return null; if (Encoding.ASCII.GetString(c, 0, 8).Trim() == "END") { start = (p + 80 + 2879) / 2880 * 2880; break; } }
                if (start < 0) return null; fs.Seek(start, SeekOrigin.Begin);
                byte[] row = new byte[w * by], t4 = new byte[4], t8 = new byte[8];
                for (int y = 0; y < ht; y++)
                {
                    int got = 0, r; while (got < row.Length && (r = fs.Read(row, got, row.Length - got)) > 0) got += r;
                    if (got < row.Length) return null;
                    int o = y * w;
                    if (bits == 16) for (int x = 0; x < w; x++) a[o + x] = (float)((short)((row[2 * x] << 8) | row[2 * x + 1]) * scale + zero);
                    else if (bits == 8) for (int x = 0; x < w; x++) a[o + x] = (float)(row[x] * scale + zero);
                    else if (bits == 32) for (int x = 0; x < w; x++) a[o + x] = (float)(((row[4 * x] << 24) | (row[4 * x + 1] << 16) | (row[4 * x + 2] << 8) | row[4 * x + 3]) * scale + zero);
                    else if (bits == -32) for (int x = 0; x < w; x++) { for (int k = 0; k < 4; k++) t4[k] = row[4 * x + 3 - k]; a[o + x] = (float)(BitConverter.ToSingle(t4, 0) * scale + zero); }
                    else if (bits == -64) for (int x = 0; x < w; x++) { for (int k = 0; k < 8; k++) t8[k] = row[8 * x + 7 - k]; a[o + x] = (float)(BitConverter.ToDouble(t8, 0) * scale + zero); }
                    else return null;
                }
            }
            return a;
        }

        private static void FindStars(float[] a, int w, int h, FrameSky f)
        {
            // 1. Take away the sky, separately for each of the four color positions of a color camera
            const int T = 64; int tw = (w + T - 1) / T, th = (h + T - 1) / T; var sky = new float[tw * th * 4]; var buf = new float[(T / 2) * (T / 2)];
            for (int ty = 0; ty < th; ty++) for (int tx = 0; tx < tw; tx++) for (int c = 0; c < 4; c++)
            {
                int n = 0; int x0 = Math.Min(tx * T, Math.Max(0, w - T)) & ~1, y0 = Math.Min(ty * T, Math.Max(0, h - T)) & ~1;
                for (int y = y0 + (c >> 1); y < Math.Min(h, y0 + T); y += 2) for (int x = x0 + (c & 1); x < Math.Min(w, x0 + T); x += 2) { float v = a[y * w + x]; if (!float.IsNaN(v) && n < buf.Length) buf[n++] = v; }
                Array.Sort(buf, 0, n); sky[(ty * tw + tx) * 4 + c] = n > 0 ? buf[n / 2] : 0;
            }
            System.Threading.Tasks.Parallel.For(0, h, y => {
                float gy = (y + 0.5f) / T - 0.5f; int y0 = (int)Math.Floor(gy); float fy = gy - y0; int ya = Math.Max(0, Math.Min(th - 1, y0)), yb = Math.Max(0, Math.Min(th - 1, y0 + 1));
                for (int x = 0; x < w; x++)
                {
                    float gx = (x + 0.5f) / T - 0.5f; int xi = (int)Math.Floor(gx); float fx = gx - xi; int xa = Math.Max(0, Math.Min(tw - 1, xi)), xb = Math.Max(0, Math.Min(tw - 1, xi + 1)), c = (y & 1) * 2 + (x & 1);
                    float s = (sky[(ya * tw + xa) * 4 + c] * (1 - fx) + sky[(ya * tw + xb) * 4 + c] * fx) * (1 - fy) + (sky[(yb * tw + xa) * 4 + c] * (1 - fx) + sky[(yb * tw + xb) * 4 + c] * fx) * fy;
                    float v = a[y * w + x] - s; a[y * w + x] = float.IsNaN(v) ? 0 : v;
                }
            });
            // 2. Drop hot pixels (bright, with nothing around them), then add up groups of 2 x 2 pixels
            int bw = w / 2, bh = h / 2; var b = new float[bw * bh];
            System.Threading.Tasks.Parallel.For(1, bh - 1, by => {
                for (int bx = 1; bx < bw - 1; bx++)
                {
                    float sum = 0;
                    for (int dy = 0; dy < 2; dy++) for (int dx = 0; dx < 2; dx++)
                    {
                        int p = (by * 2 + dy) * w + bx * 2 + dx; float v = a[p];
                        if (v > 0) { float near = a[p - 1] + a[p + 1] + a[p - w] + a[p + w] + a[p - w - 1] + a[p - w + 1] + a[p + w - 1] + a[p + w + 1]; if (near < v * 0.8f) v = Math.Max(0, near / 8); }
                        sum += v;
                    }
                    b[by * bw + bx] = sum;
                }
            });
            // 3. Noise, from the middle part of the values
            var smp = new float[Math.Min(200000, b.Length)]; int step = Math.Max(1, b.Length / smp.Length), m = 0;
            for (int i = 0; i < b.Length && m < smp.Length; i += step) smp[m++] = b[i];
            Array.Sort(smp, 0, m); float med = smp[m / 2], sig = Math.Max(0.5f, (smp[(int)(m * 0.84)] - smp[(int)(m * 0.16)]) / 2);
            // 4. Every bright, star-shaped spot
            var found = new List<float>(); var spots = new List<int>(); object gate = new object();
            System.Threading.Tasks.Parallel.For(1, 33, part => {
                var fl = new List<float>(); var sp = new List<int>(); int ys = Math.Max(5, bh * (part - 1) / 32), ye = Math.Min(bh - 5, bh * part / 32);
                for (int y = ys; y < ye; y++) for (int x = 5; x < bw - 5; x++)
                {
                    int p = y * bw + x; float v = b[p] - med; if (v < 5 * sig) continue;
                    if (b[p - 1] > b[p] || b[p + 1] >= b[p] || b[p - bw] > b[p] || b[p + bw] >= b[p] || b[p - bw - 1] > b[p] || b[p - bw + 1] > b[p] || b[p + bw - 1] >= b[p] || b[p + bw + 1] >= b[p]) continue;
                    float s3 = 0; for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) s3 += b[p + dy * bw + dx] - med;
                    if (s3 < 15 * sig || s3 < 1.35f * v) continue;
                    // Brightness above a ring close to the star, so nebulae do not count as light from the star
                    float s7 = 0, ring = 0; int n7 = 0, nr = 0;
                    for (int dy = -5; dy <= 5; dy++) for (int dx = -5; dx <= 5; dx++) { int d2 = dx * dx + dy * dy; float q = b[p + dy * bw + dx]; if (d2 <= 10) { s7 += q; n7++; } else if (d2 >= 20 && d2 <= 27) { ring += q; nr++; } }
                    float flux = s7 - ring / nr * n7; if (flux < 15 * sig) continue;
                    if (b[p] - ring / nr < 4 * sig) continue;
                    // A thin line such as a satellite trail is bright in one direction only
                    float hx = b[p - 3] + b[p + 3], vy = b[p - 3 * bw] + b[p + 3 * bw], d1 = b[p - 3 * bw - 3] + b[p + 3 * bw + 3], d3 = b[p - 3 * bw + 3] + b[p + 3 * bw - 3]; float mx = Math.Max(Math.Max(hx, vy), Math.Max(d1, d3)) - 2 * med;
                    if (mx > 1.5f * v) continue;
                    fl.Add(flux); sp.Add(p);
                }
                lock (gate) { found.AddRange(fl); spots.AddRange(sp); }
            });
            f.Stars = found.Count; f.Noise = sig; f.Spots = spots; var lv = (float[])sky.Clone(); Array.Sort(lv); f.SkyLevel = lv[lv.Length / 2];
            foreach (int p in spots) f.Tiles[Math.Min(N - 1, (p / bw) * N / bh) * N + Math.Min(N - 1, (p % bw) * N / bw)]++;
            found.Sort((x, y) => y.CompareTo(x)); f.Flux = found.Take(Ranks).ToArray();
        }

        // A value from the clearest images, but not from one single image when there are enough
        private static double Clearest(List<double> v) { v.Sort(); return v[Math.Max(0, Math.Min((int)Math.Floor(0.9 * (v.Count - 1) + 0.5), v.Count >= 6 ? v.Count - 2 : v.Count - 1))]; }
        private static double Pick(List<double> v, double q) { v.Sort(); return v.Count == 0 ? 0 : v[(int)Math.Min(v.Count - 1, Math.Floor(q * (v.Count - 1) + 0.5))]; }

        // Compares the images of one group. strict: 0 = only the worst, 1 = normal, 2 = also thin clouds.
        // Returns false when there is not enough to compare with.
        public static bool Judge(List<FrameSky> all, int strict, out string note)
        {
            note = null; foreach (var f in all) { f.Bad = false; f.Reason = null; f.Level = 1; }
            if (all.Count < MinFrames) { note = "only " + all.Count + " image(s) to compare, at least " + MinFrames + " are needed"; return false; }
            // The clear images are the better part of the group
            var refFlux = new double[Ranks]; for (int k = 0; k < Ranks; k++) refFlux[k] = Clearest(all.Select(f => k < f.Flux.Length ? (double)f.Flux[k] : 0).ToList());
            double refStars = Clearest(all.Select(f => (double)f.Stars).ToList());
            int use = 0; while (use < Ranks && refFlux[use] > 0) use++;
            if (use < 12) { note = "too few stars in these images to judge them"; return false; }
            double limit = strict == 0 ? 0.35 : strict == 2 ? 0.7 : 0.5;
            foreach (var f in all)
            {
                // The very brightest stars are often overexposed, so they are left out
                var r = new List<double>(); for (int k = Math.Min(4, use / 4); k < use; k++) r.Add((k < f.Flux.Length ? f.Flux[k] : 0) / refFlux[k]);
                f.Level = Math.Min(1, Pick(r, 0.5));
                if (f.Stars < 0.12 * refStars) { f.Bad = true; f.Level = Math.Min(f.Level, f.Stars / refStars); f.Reason = f.Stars == 0 ? "No stars visible (thick clouds, or the view is blocked)" : "Almost no stars visible (thick clouds, or the view is blocked)"; }
                else if (f.Level < limit && f.Stars < (strict == 2 ? 0.95 : 0.85) * refStars) { f.Bad = true; f.Reason = "Stars are " + Math.Round((1 - f.Level) * 100) + "% dimmer than in your clear images (clouds, or the view is partly blocked)"; }
            }
            var clear = all.Where(f => !f.Bad).ToList(); if (clear.Count < 3) return true;
            foreach (int g in new[] { N, N / 2 })
            {
                int s = N / g; Func<FrameSky, int, int, int> cnt = (f, x, y) => { int c = 0; for (int j = 0; j < s; j++) for (int i = 0; i < s; i++) c += f.Tiles[(y * s + j) * N + x * s + i]; return c; };
                foreach (var f in all.Where(z => !z.Bad).ToList())
                {
                    // The same part of the image, or the opposite part after a meridian flip, whichever fits better
                    int best = int.MaxValue, usable = 0;
                    foreach (bool flip in new[] { false, true })
                    {
                        var blocked = new bool[g, g]; int ok = 0;
                        for (int y = 0; y < g; y++) for (int x = 0; x < g; x++)
                        {
                            var o = clear.Where(z => z != f).Select(z => (double)(flip ? cnt(z, g - 1 - x, g - 1 - y) : cnt(z, x, y))).ToList(); double want = Pick(o, 0.35) * Math.Min(1, f.Stars / Math.Max(1, refStars) + 0.25);
                            if (want < 9) continue; ok++; if (cnt(f, x, y) <= want * 0.12) blocked[x, y] = true;
                        }
                        int big = 0; var seen = new bool[g, g];
                        for (int y = 0; y < g; y++) for (int x = 0; x < g; x++) if (blocked[x, y] && !seen[x, y])
                        {
                            int size = 0; bool edge = false; var st = new Stack<int>(); st.Push(y * g + x); seen[x, y] = true;
                            while (st.Count > 0) { int q = st.Pop(), qx = q % g, qy = q / g; size++; if (qx == 0 || qy == 0 || qx == g - 1 || qy == g - 1) edge = true; foreach (var d in new[] { new[] { 1, 0 }, new[] { -1, 0 }, new[] { 0, 1 }, new[] { 0, -1 } }) { int nx = qx + d[0], ny = qy + d[1]; if (nx >= 0 && ny >= 0 && nx < g && ny < g && blocked[nx, ny] && !seen[nx, ny]) { seen[nx, ny] = true; st.Push(ny * g + nx); } } }
                            if (edge && size > big) big = size;
                        }
                        if (big < best) best = big; usable = Math.Max(usable, ok);
                    }
                    int need = g == N ? (strict == 2 ? 2 : strict == 0 ? 6 : 3) : (strict == 0 ? 2 : 1);
                    if (usable > 0 && best >= need && best != int.MaxValue) { f.Bad = true; f.Reason = "About " + Math.Round(best * 100.0 / (g * g)) + "% of the image has no stars (something is blocking part of the view)"; }
                }
            }
            // One whole side of the image that lost many of its stars, such as a roof or wall at the edge
            var ok2 = all.Where(f => !f.Bad).ToList();
            foreach (var f in ok2)
            {
                double worst = 0;
                foreach (bool flip in new[] { false, true })
                {
                    double low = 1;
                    for (int side = 0; side < 4; side++)
                    {
                        int sd = side; Func<FrameSky, int, double> strip = (z, q) => { double c = 0; for (int k = 0; k < N; k++) c += z.Tiles[q == 0 ? k : q == 1 ? (N - 1) * N + k : q == 2 ? k * N : k * N + N - 1]; return c / Math.Max(1, z.Stars); };
                        double want = Pick(ok2.Where(z => z != f).Select(z => strip(z, flip ? sd ^ 1 : sd)).ToList(), 0.35);
                        if (want * refStars >= 40) low = Math.Min(low, strip(f, sd) / want);
                    }
                    worst = Math.Max(worst, low);
                }
                if (worst < (strict == 0 ? 0.2 : strict == 2 ? 0.6 : 0.45)) { f.Bad = true; f.Reason = "One side of the image has lost most of its stars (something is blocking the edge of the view)"; }
            }
            return true;
        }

        // Puts images that point at nearly the same place together
        public static List<List<FrameSky>> Groups(IEnumerable<FrameSky> frames)
        {
            var res = new List<List<FrameSky>>();
            foreach (var f in frames.OrderBy(x => x.When))
            {
                var g = res.FirstOrDefault(l => l[0].Group == f.Group && SameField(l[0], f));
                if (g == null) res.Add(g = new List<FrameSky>()); g.Add(f);
            }
            return res;
        }
        public static bool SameField(FrameSky a, FrameSky b)
        {
            if (a.Focal > 0 && b.Focal > 0 && Math.Abs(a.Focal - b.Focal) > 0.1 * a.Focal) return false; // solved focal lengths differ slightly from image to image
            if (!a.HasPos || !b.HasPos) return true;
            double dr = Math.Abs(a.RA - b.RA); if (dr > 180) dr = 360 - dr;
            return Math.Abs(a.Dec - b.Dec) < 0.15 && dr * Math.Cos(a.Dec * Math.PI / 180) < 0.15;
        }

        // The target folder an image belongs to: the one that holds Frames or Lights. Without those, it is the chosen folder.
        public static string TargetRoot(string file, string chosen)
        {
            Func<string, string> up = System.IO.Path.GetDirectoryName, name = p => (System.IO.Path.GetFileName(p) ?? "").ToLowerInvariant();
            chosen = chosen.TrimEnd('\\', '/');
            for (string d = up(file); !string.IsNullOrEmpty(d); d = up(d))
            {
                if (name(d) == "frames") return up(d);
                if (name(d) != "lights") continue;
                string p = up(d); if (name(p) == "frames") return up(p);
                if (p.Length >= chosen.Length) return p;
            }
            return chosen;
        }
        public static string FilterFolder(string filter) { string f = Regex.Replace(filter ?? "", @"[\\/:*?""<>|\x00-\x1f]", "_").Trim().TrimEnd('.', ' '); return f == "" ? "NoFilter" : f; }
    }

    // ==================== Review Bad Frames ====================

    // Sends files to the Windows Recycle Bin. Refuses when the drive has none, so nothing is lost for good.
    public static class Recycler
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct Op64 { public IntPtr hwnd; public uint wFunc; [MarshalAs(UnmanagedType.LPWStr)] public string pFrom; [MarshalAs(UnmanagedType.LPWStr)] public string pTo; public ushort fFlags; public int fAborted; public IntPtr hNames; [MarshalAs(UnmanagedType.LPWStr)] public string title; }
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode, Pack = 1)]
        private struct Op32 { public IntPtr hwnd; public uint wFunc; [MarshalAs(UnmanagedType.LPWStr)] public string pFrom; [MarshalAs(UnmanagedType.LPWStr)] public string pTo; public ushort fFlags; public int fAborted; public IntPtr hNames; [MarshalAs(UnmanagedType.LPWStr)] public string title; }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode, EntryPoint = "SHFileOperationW")] private static extern int Run64(ref Op64 op);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode, EntryPoint = "SHFileOperationW")] private static extern int Run32(ref Op32 op);
        public static Func<string, bool> Test; // used by automated tests

        public static bool HasBin(string path)
        {
            if (Test != null) return true;
            try { return !path.StartsWith(@"\\") && new DriveInfo(Path.GetPathRoot(Path.GetFullPath(path))).DriveType == DriveType.Fixed; } catch { return false; }
        }
        public static bool Send(string file, IntPtr owner)
        {
            if (Test != null) return Test(file);
            if (!HasBin(file) || !File.Exists(file)) return false;
            // Undo allowed, no question for each file, but Windows still warns when a file can't go to the bin
            const ushort flags = 0x40 | 0x10 | 0x4000 | 0x4; string from = Path.GetFullPath(file) + "\0\0";
            try
            {
                if (IntPtr.Size == 8) { var o = new Op64 { hwnd = owner, wFunc = 3, pFrom = from, fFlags = flags }; Run64(ref o); }
                else { var o = new Op32 { hwnd = owner, wFunc = 3, pFrom = from, fFlags = flags }; Run32(ref o); }
            }
            catch { return false; }
            return !File.Exists(file);
        }
    }

    // Turns an image file into a picture with AstroPull's automatic stretch (STF, STF+ or STF++)
    public static class QuickView
    {
        public static Bitmap Render(string path, int boost, bool red)
        {
            var h = HeaderInfo.Read(path); int w, ht; float[] a = SkyCheck.ReadPixels(path, h, out w, out ht);
            if (a == null) throw new Exception("This file can't be shown. It may be damaged.");
            return FromPixels(h, a, w, ht, boost, red);
        }
        public static Bitmap FromPixels(HeaderInfo h, float[] a, int w, int ht, int boost, bool red)
        {
            double? bp = h.Number("BITPIX"); float div = 65535f;
            if (bp.HasValue && bp.Value == 8) div = 255f; else if (bp.HasValue && bp.Value == 32) div = 4294967295f;
            else if (bp.HasValue && bp.Value < 0) { float mx = 0; for (int i = 0; i < a.Length; i += 7) if (a[i] > mx) mx = a[i]; if (mx <= 1.5f) div = 1f; }
            string pat = (h.Text("BAYERPAT", "COLORTYP") ?? "").ToUpperInvariant(); bool color = pat.Length >= 4 && pat.IndexOf('R') >= 0 && pat.IndexOf('B') >= 0;
            int bin = color || (long)w * ht > 16000000L ? 2 : 1, ow = w / bin, oh = ht / bin; int W = w; float D = div; float[] A = a;
            var c = new float[color ? 3 : 1][]; for (int k = 0; k < c.Length; k++) c[k] = new float[ow * oh];
            Parallel.For(0, oh, y =>
            {
                for (int x = 0; x < ow; x++)
                {
                    int o = y * ow + x, p = y * bin * W + x * bin;
                    if (bin == 1) { c[0][o] = A[p] / D; continue; }
                    if (!color) { c[0][o] = (A[p] + A[p + 1] + A[p + W] + A[p + W + 1]) / 4 / D; continue; }
                    float g = 0; for (int k = 0; k < 4; k++) { float v = A[p + (k >> 1) * W + (k & 1)] / D; char f = pat[k]; if (f == 'R') c[0][o] = v; else if (f == 'B') c[2][o] = v; else g += v / 2; }
                    c[1][o] = g;
                }
            });
            var sh = new float[c.Length]; var mid = new float[c.Length];
            for (int k = 0; k < c.Length; k++) { float bg = Stf(c[k], boost, out sh[k], out mid[k]); c[k] = NoHotPixels(c[k], ow, oh, bg); }
            var bmp = new Bitmap(ow, oh, PixelFormat.Format24bppRgb); var bd = bmp.LockBits(new Rectangle(0, 0, ow, oh), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
            try
            {
                int stride = bd.Stride; long scan = bd.Scan0.ToInt64();
                Parallel.For(0, oh, y =>
                {
                    var line = new byte[stride];
                    for (int x = 0; x < ow; x++) for (int k = 0; k < 3; k++) { int q = c.Length == 1 ? 0 : 2 - k; line[x * 3 + k] = (byte)(Mtf(c[q][y * ow + x], sh[q], mid[q]) * 255f + 0.5f); }
                    // Night mode shows the picture in red only
                    if (red) for (int x = 0; x < ow; x++) { float l = (line[x * 3] * 0.15f + line[x * 3 + 1] * 0.45f + line[x * 3 + 2] * 0.4f) * 0.85f; line[x * 3] = line[x * 3 + 1] = (byte)(l * 0.06f); line[x * 3 + 2] = (byte)l; }
                    Marshal.Copy(line, 0, new IntPtr(scan + (long)y * stride), stride);
                });
            }
            finally { bmp.UnlockBits(bd); }
            return bmp;
        }

        private static float[] NoHotPixels(float[] a, int w, int h, float bg)
        {
            var b = (float[])a.Clone();
            Parallel.For(1, h - 1, y =>
            {
                for (int x = 1; x < w - 1; x++)
                {
                    int p = y * w + x; float v = a[p] - bg; if (v <= 0) continue; float m = 0;
                    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) if (i != 0 || j != 0) m = Math.Max(m, a[p + j * w + i] - bg);
                    if (v > 3 * m) b[p] = bg + m;
                }
            });
            return b;
        }
        private static float Mtf(float x, float s, float m)
        {
            x = (x - s) / Math.Max(1e-6f, 1f - s); if (!(x > 0f)) return 0f; if (x >= 1f) return 1f;
            float d = (2f * m - 1f) * x - m; return Math.Abs(d) < 1e-9f ? 0f : Math.Max(0f, Math.Min(1f, (m - 1f) * x / d));
        }
        // The same numbers as AstroPull's live preview
        private static float Stf(float[] ch, int boost, out float shadow, out float midtone)
        {
            int step = Math.Max(1, ch.Length / 40000); var s = new List<float>(); for (int i = 0; i < ch.Length; i += step) if (ch[i] > 0f && ch[i] < 1f) s.Add(ch[i]);
            shadow = 0f; midtone = 0.5f; if (s.Count < 16) return 0f; s.Sort(); float med = s[s.Count / 2]; var dev = s.Select(v => Math.Abs(v - med)).ToList(); dev.Sort(); float mad = dev[dev.Count / 2] * 1.4826f;
            float t = boost == 2 ? 0.43f : boost == 1 ? 0.34f : 0.25f, clip = boost == 2 ? -4.2f : boost == 1 ? -3.5f : -2.8f;
            shadow = mad < 1e-7f ? med * 0.5f : Math.Max(0f, Math.Min(med + clip * mad, med * 0.96f)); float m = Math.Max(1e-5f, med - shadow);
            midtone = Math.Max(0.0002f, Math.Min(0.9995f, m * (t - 1f) / ((2f * t - 1f) * m - t))); return med;
        }
    }

    // Shows one picture. Fits it to the window, or shows it full size where it can be dragged.
    public class PictureCanvas : Control
    {
        private Bitmap _img, _part; private string _msg = ""; private bool _full; private PointF _c = new PointF(0.5f, 0.5f); private Point _down; private PointF _c0; private bool _drag;
        public PictureCanvas() { SetStyle(ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
        public List<float[]> Lines; // trails, as x1 y1 x2 y2 from 0 to 1
        public bool FullSize { get { return _full; } set { _full = value; Cursor = value ? Cursors.SizeAll : Cursors.Default; Invalidate(); } }
        public void Show(Bitmap b, string msg) { _img = b; _msg = msg ?? ""; Invalidate(); }
        protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); _down = e.Location; _c0 = _c; _drag = _full; }
        protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); _drag = false; }
        protected override void OnMouseMove(MouseEventArgs e)
        {
            base.OnMouseMove(e); if (!_drag || _img == null) return;
            _c = new PointF(Math.Max(0, Math.Min(1, _c0.X - (e.X - _down.X) / (float)_img.Width)), Math.Max(0, Math.Min(1, _c0.Y - (e.Y - _down.Y) / (float)_img.Height))); Invalidate();
        }
        protected override void OnMouseDoubleClick(MouseEventArgs e)
        {
            base.OnMouseDoubleClick(e); if (_img == null) return;
            if (!_full) { var r = Fit(); _c = new PointF(Math.Max(0, Math.Min(1, (e.X - r.X) / (float)r.Width)), Math.Max(0, Math.Min(1, (e.Y - r.Y) / (float)r.Height))); }
            FullSize = !_full;
        }
        private Rectangle Fit() { float s = Math.Min(Width / (float)_img.Width, Height / (float)_img.Height); int w = Math.Max(1, (int)(_img.Width * s)), h = Math.Max(1, (int)(_img.Height * s)); return new Rectangle((Width - w) / 2, (Height - h) / 2, w, h); }
        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.Clear(Night.On ? Color.FromArgb(8, 2, 2) : Color.FromArgb(24, 24, 24));
            if (_img != null)
            {
                if (!_full) { e.Graphics.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBilinear; e.Graphics.DrawImage(_img, Fit());
                    if (Lines != null)
                    {
                        var r = Fit(); e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                        using (var p = new Pen(Night.On ? Night.Bright : Color.FromArgb(255, 200, 0), 1.5f) { DashStyle = System.Drawing.Drawing2D.DashStyle.Dash })
                            foreach (var l in Lines)
                            {
                                float x1 = r.X + l[0] * r.Width, y1 = r.Y + l[1] * r.Height, x2 = r.X + l[2] * r.Width, y2 = r.Y + l[3] * r.Height, len = (float)Math.Sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1)); if (len < 1) continue;
                                float nx = -(y2 - y1) / len * 7, ny = (x2 - x1) / len * 7; e.Graphics.DrawLine(p, x1 + nx, y1 + ny, x2 + nx, y2 + ny); e.Graphics.DrawLine(p, x1 - nx, y1 - ny, x2 - nx, y2 - ny);
                            }
                    } }
                else
                {
                    // Only the part that is visible, pixel for pixel
                    int w = Math.Min(Width, _img.Width), h = Math.Min(Height, _img.Height), sx = Math.Max(0, Math.Min(_img.Width - w, (int)(_c.X * _img.Width - Width / 2f))), sy = Math.Max(0, Math.Min(_img.Height - h, (int)(_c.Y * _img.Height - Height / 2f)));
                    if (_part != null) _part.Dispose(); _part = _img.Clone(new Rectangle(sx, sy, w, h), PixelFormat.Format32bppRgb);
                    e.Graphics.DrawImage(_part, new Rectangle((Width - w) / 2, (Height - h) / 2, w, h));
                }
            }
            if (_msg != "") TextRenderer.DrawText(e.Graphics, _msg, Font, ClientRectangle, Night.On ? Night.Text : Color.White, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.WordBreak);
        }
    }

    public class FrameChoice { public string Path; public int Mark; } // 0 = not decided, 1 = keep, 2 = discard

    public class ReviewFramesDialog : AstroForm
    {
        // apply(keep, discard) carries out the choices and returns the files it handled
        private readonly Func<List<string>, List<string>, List<string>> _apply; private readonly Func<List<string>> _pick; private readonly Func<string, string> _keepTo;
        private List<FrameChoice> _items = new List<FrameChoice>(); private readonly ListBox _list; private readonly PictureCanvas _pic; private readonly Label _name, _sum; private readonly Button _go, _stretch, _zoom;
        private readonly Dictionary<string, Bitmap> _cache = new Dictionary<string, Bitmap>(); private readonly List<string> _order = new List<string>(); private readonly HashSet<string> _busy = new HashSet<string>(); private readonly Dictionary<string, string> _failed = new Dictionary<string, string>();
        private int _boost; private bool _closed;
        public static Action<ReviewFramesDialog> TestHook; // used by automated tests

        public ReviewFramesDialog(List<string> files, int boost, Func<string, string> keepTo, Func<List<string>, List<string>, List<string>> apply, Func<List<string>> pick)
        {
            _apply = apply; _pick = pick; _keepTo = keepTo; _boost = Math.Max(0, Math.Min(2, boost));
            Text = "Review Bad Frames"; ClientSize = new Size(1240, 780); MinimumSize = new Size(1000, 560); StartPosition = FormStartPosition.CenterParent; Font = new Font("Segoe UI", 9.5f); ShowInTaskbar = false; MinimizeBox = false; KeyPreview = true;
            var help = new Label { Text = "Space: switch Keep / Discard     K: Keep     D: Discard     U: no choice     Left / Right: previous / next     S: stretch     Z or double-click: zoom", Location = new Point(14, 10), Size = new Size(1212, 22), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, UseMnemonic = false };
            _list = new ListBox { Location = new Point(14, 38), Size = new Size(330, 640), Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left, DrawMode = DrawMode.OwnerDrawFixed, ItemHeight = 42, IntegralHeight = false, BorderStyle = BorderStyle.None, Tag = "_darkOv_list", BackColor = Night.On ? Night.Input : Color.White };
            _pic = new PictureCanvas { Location = new Point(354, 66), Size = new Size(872, 612), Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right };
            _name = new Label { Location = new Point(354, 38), Size = new Size(872, 24), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, UseMnemonic = false, AutoEllipsis = true, Font = new Font("Segoe UI", 9.5f, FontStyle.Bold) };
            _sum = new Label { Location = new Point(14, 744), Size = new Size(700, 24), Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right, UseMnemonic = false };
            int x = 354, y = 690; Func<string, int, Button> add = (t, w) => { var b = new Button { Text = t, Location = new Point(x, y), Size = new Size(w, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, TabStop = false }; x += w + 6; Controls.Add(b); return b; };
            add("Previous", 80).Click += (s, e) => Go(-1); add("Next", 64).Click += (s, e) => Go(1); x += 10;
            add("Keep (K)", 92).Click += (s, e) => Mark(1, false); add("Discard (D)", 100).Click += (s, e) => Mark(2, false); add("No Choice (U)", 108).Click += (s, e) => Mark(0, false); x += 10;
            _stretch = add("Stretch: STF", 126); _stretch.Click += (s, e) => NextStretch(); _zoom = add("Zoom: Fit", 96); _zoom.Click += (s, e) => Zoom();
            x = 14; add("Keep All", 90).Click += (s, e) => MarkAll(1); add("Discard All", 98).Click += (s, e) => MarkAll(2); add("Other Folder...", 124).Click += (s, e) => PickFolder();
            _go = new Button { Text = "Apply My Choices...", Location = new Point(930, 736), Size = new Size(180, 34), Anchor = AnchorStyles.Bottom | AnchorStyles.Right, BackColor = Color.FromArgb(0, 120, 215), ForeColor = Color.White, FlatStyle = FlatStyle.Flat, TabStop = false };
            var close = new Button { Text = "Close", Location = new Point(1118, 736), Size = new Size(108, 34), Anchor = AnchorStyles.Bottom | AnchorStyles.Right, TabStop = false };
            _go.Click += (s, e) => Apply(true); close.Click += (s, e) => Close();
            Controls.AddRange(new Control[] { help, _list, _name, _pic, _sum, _go, close });
            _list.DrawItem += DrawRow; _list.SelectedIndexChanged += (s, e) => ShowCurrent(); _pic.MouseDoubleClick += (s, e) => ZoomText();
            FormClosing += (s, e) =>
            {
                if (_items.Any(i => i.Mark != 0) && TestHook == null)
                {
                    var a = NightBox.Show(this, "You have marked frames, but the changes have not been made yet.\n\nMake them now?", "Review Bad Frames", MessageBoxButtons.YesNoCancel, MessageBoxIcon.Question);
                    if (a == DialogResult.Cancel || (a == DialogResult.Yes && !Apply(false))) { e.Cancel = true; return; }
                }
                _closed = true;
            };
            Disposed += (s, e) => { _pic.Show(null, ""); foreach (var b in _cache.Values) b.Dispose(); _cache.Clear(); };
            Shown += (s, e) => { Night.ScrollBars(_list); _list.Focus(); if (TestHook != null) TestHook(this); };
            StretchText(); Load(files);
        }

        private new void Load(List<string> files)
        {
            _items = files.Distinct(StringComparer.OrdinalIgnoreCase).Select(f => new FrameChoice { Path = f }).ToList();
            _list.BeginUpdate(); _list.Items.Clear(); foreach (var i in _items) _list.Items.Add(i); _list.EndUpdate();
            if (_items.Count > 0) _list.SelectedIndex = 0; else ShowCurrent(); Totals();
        }
        private FrameChoice Cur { get { return _list.SelectedIndex >= 0 && _list.SelectedIndex < _items.Count ? _items[_list.SelectedIndex] : null; } }
        private void Go(int d) { if (_items.Count > 0) _list.SelectedIndex = Math.Max(0, Math.Min(_items.Count - 1, _list.SelectedIndex + d)); }
        public void Mark(int m, bool next) { var c = Cur; if (c == null) return; c.Mark = m; _list.Invalidate(); Totals(); NameText(); if (next) Go(1); }
        private void MarkAll(int m) { foreach (var i in _items) i.Mark = m; _list.Invalidate(); Totals(); NameText(); }
        private void Zoom() { _pic.FullSize = !_pic.FullSize; ZoomText(); }
        private void ZoomText() { _zoom.Text = _pic.FullSize ? "Zoom: 100%" : "Zoom: Fit"; }
        private void StretchText() { _stretch.Text = "Stretch: " + new[] { "STF", "STF+", "STF++" }[_boost]; }
        private void NextStretch() { _boost = (_boost + 1) % 3; StretchText(); ShowCurrent(); }
        private void PickFolder()
        {
            if (_items.Any(i => i.Mark != 0)) { NightBox.Show(this, "Apply your choices first, or set them back to No Choice.", "Review Bad Frames"); return; }
            var f = _pick(); if (f == null) return;
            if (f.Count == 0) { NightBox.Show(this, "There are no FITS or XISF images in that folder.", "Review Bad Frames"); return; }
            Load(f);
        }

        // Shortcuts work wherever the focus is
        protected override bool ProcessCmdKey(ref Message msg, Keys k)
        {
            switch (k)
            {
                case Keys.Space: var c = Cur; if (c != null) Mark(c.Mark == 2 ? 1 : 2, false); return true;
                case Keys.K: Mark(1, true); return true;
                case Keys.D: Mark(2, true); return true;
                case Keys.U: Mark(0, false); return true;
                case Keys.Left: case Keys.Up: Go(-1); return true;
                case Keys.Right: case Keys.Down: Go(1); return true;
                case Keys.S: NextStretch(); return true;
                case Keys.Z: Zoom(); return true;
                case Keys.Escape: Close(); return true;
            }
            return base.ProcessCmdKey(ref msg, k);
        }

        private void NameText() { var c = Cur; _name.Text = c == null ? "" : (c.Mark == 1 ? "KEEP   " : c.Mark == 2 ? "DISCARD   " : "") + Path.GetFileName(c.Path); }
        private void Totals()
        {
            int k = _items.Count(i => i.Mark == 1), d = _items.Count(i => i.Mark == 2);
            _sum.Text = _items.Count == 0 ? "" : string.Format("{0} frame(s)     Keep {1}     Discard {2}     No choice {3} (these stay where they are)", _items.Count, k, d, _items.Count - k - d); _go.Enabled = k + d > 0;
        }
        private void DrawRow(object s, DrawItemEventArgs e)
        {
            bool n = Night.On, sel = (e.State & DrawItemState.Selected) != 0; if (e.Index < 0 || e.Index >= _items.Count) return; var it = _items[e.Index];
            using (var b = new SolidBrush(n ? (sel ? Night.Hot : Night.Input) : sel ? Color.FromArgb(204, 228, 247) : Color.White)) e.Graphics.FillRectangle(b, e.Bounds);
            Color fg = n ? Night.Text : Color.FromArgb(32, 32, 32); string tag = it.Mark == 1 ? "KEEP" : it.Mark == 2 ? "DISCARD" : "-";
            using (var f = new Font(Font, it.Mark == 0 ? FontStyle.Regular : FontStyle.Bold)) TextRenderer.DrawText(e.Graphics, tag, f, new Rectangle(e.Bounds.X + 6, e.Bounds.Y, 74, e.Bounds.Height), n ? (it.Mark == 0 ? Night.Dim : Night.Bright) : it.Mark == 1 ? Color.FromArgb(16, 124, 16) : it.Mark == 2 ? Color.FromArgb(196, 43, 28) : Color.Gray, TextFormatFlags.VerticalCenter | TextFormatFlags.Left);
            var r = new Rectangle(e.Bounds.X + 80, e.Bounds.Y + 3, e.Bounds.Width - 84, 18); string root = Folder(it.Path);
            TextRenderer.DrawText(e.Graphics, Short(Path.GetFileName(it.Path)), Font, r, fg, TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
            r.Y += 18; TextRenderer.DrawText(e.Graphics, root, Font, r, n ? Night.Dim : Color.FromArgb(96, 96, 96), TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
            using (var p = new Pen(n ? Night.Line : Color.FromArgb(225, 225, 225))) e.Graphics.DrawLine(p, e.Bounds.Left, e.Bounds.Bottom - 1, e.Bounds.Right, e.Bounds.Bottom - 1);
        }
        // The end of the name tells the frames apart, so that part is shown
        private static string Short(string f) { return f.Length <= 34 ? f : "..." + f.Substring(f.Length - 32); }
        private static string Folder(string p) { string d = Path.GetDirectoryName(p), u = Path.GetDirectoryName(d) ?? ""; for (int i = 0; i < 3 && !string.IsNullOrEmpty(d); i++) { if (Path.GetFileName(d).StartsWith("_")) return Path.GetFileName(Path.GetDirectoryName(d)) + "  " + Path.GetFileName(d) + p.Substring(d.Length, Path.GetDirectoryName(p).Length - d.Length); d = Path.GetDirectoryName(d); } return Path.GetFileName(u) + Path.DirectorySeparatorChar + Path.GetFileName(Path.GetDirectoryName(p)); }

        private void ShowCurrent()
        {
            var c = Cur; NameText(); if (c == null) { _pic.Show(null, "No bad frames to review."); return; }
            string key = c.Path + "|" + _boost, why; Bitmap b;
            if (_cache.TryGetValue(key, out b)) _pic.Show(b, ""); else if (_failed.TryGetValue(key, out why)) _pic.Show(null, why); else { _pic.Show(null, "Loading..."); Fetch(c.Path, _boost); return; }
            int n = _list.SelectedIndex + 1; if (n < _items.Count) Fetch(_items[n].Path, _boost); // the next one is ready before it is needed
        }
        private void Fetch(string path, int boost)
        {
            string key = path + "|" + boost; if (_cache.ContainsKey(key) || _failed.ContainsKey(key) || !_busy.Add(key)) return; bool red = Night.On;
            Task.Run(() =>
            {
                Bitmap b = null; string err = null; try { b = QuickView.Render(path, boost, red); } catch (Exception ex) { err = "This image can't be shown.\n" + ex.Message; }
                try
                {
                    BeginInvoke(new Action(() =>
                    {
                        _busy.Remove(key); if (_closed || IsDisposed) { if (b != null) b.Dispose(); return; }
                        if (b == null) _failed[key] = err;
                        else
                        {
                            _cache[key] = b; _order.Add(key); string cur = Cur == null ? "" : Cur.Path + "|" + _boost;
                            while (_order.Count > 5) { string old = _order.First(o => o != cur && o != key); _order.Remove(old); _cache[old].Dispose(); _cache.Remove(old); }
                        }
                        if (Cur != null && Cur.Path + "|" + _boost == key) ShowCurrent();
                    }));
                }
                catch { if (b != null) b.Dispose(); }
            });
        }

        public bool Apply(bool ask)
        {
            var keep = _items.Where(i => i.Mark == 1).Select(i => i.Path).ToList(); var drop = _items.Where(i => i.Mark == 2).Select(i => i.Path).ToList(); if (keep.Count + drop.Count == 0) return true;
            var noBin = drop.Where(f => !Recycler.HasBin(f)).ToList();
            if (noBin.Count > 0)
            {
                NightBox.Show(this, noBin.Count + " of the frames to discard are on a drive that has no Recycle Bin, such as a network or USB drive. They will be left where they are, so they are not deleted for good.\n\nYou can delete them yourself in File Explorer.", "No Recycle Bin", MessageBoxButtons.OK, MessageBoxIcon.Information);
                drop = drop.Except(noBin).ToList(); foreach (var i in _items.Where(i => noBin.Contains(i.Path))) i.Mark = 0; Totals(); _list.Invalidate(); if (keep.Count + drop.Count == 0) return true;
            }
            int back = keep.Count(f => _keepTo(f) != null); var lines = new List<string>();
            if (back > 0) lines.Add("Move " + back + " frame(s) back into Frames, so they are used again."); if (keep.Count > back) lines.Add("Leave " + (keep.Count - back) + " kept frame(s) where they are."); if (drop.Count > 0) lines.Add("Send " + drop.Count + " frame(s) to the Recycle Bin.");
            if (ask && TestHook == null && NightBox.Show(this, string.Join("\n", lines) + "\n\nContinue?", "Apply My Choices", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return false;
            _pic.Show(null, "Working..."); Update();
            var done = new HashSet<string>(_apply(keep, drop), StringComparer.OrdinalIgnoreCase); int left = keep.Count + drop.Count - done.Count, at = _list.SelectedIndex;
            _items.RemoveAll(i => done.Contains(i.Path)); _list.BeginUpdate(); _list.Items.Clear(); foreach (var i in _items) _list.Items.Add(i); _list.EndUpdate();
            if (_items.Count > 0) _list.SelectedIndex = Math.Max(0, Math.Min(at, _items.Count - 1)); ShowCurrent(); Totals();
            if (left > 0 && TestHook == null) NightBox.Show(this, left + " frame(s) could not be changed. They are still in the list.", "Some Frames Were Left", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return left == 0;
        }
    }

    public class NightBar : Control
    {
        private int _v, _m = 100;
        public ProgressBarStyle Style { get; set; }
        public int Maximum { get { return _m; } set { _m = Math.Max(1, value); Invalidate(); } }
        public int Value { get { return _v; } set { _v = Math.Max(0, Math.Min(_m, value)); Invalidate(); } }
        public NightBar() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false; }
        protected override void OnPaint(PaintEventArgs e)
        {
            using (var b = new SolidBrush(Night.On ? Night.Input : Color.FromArgb(226, 229, 234))) e.Graphics.FillRectangle(b, ClientRectangle);
            using (var b = new SolidBrush(Night.On ? Color.FromArgb(150, 36, 36) : Color.FromArgb(6, 150, 70))) e.Graphics.FillRectangle(b, 0, 0, (int)((long)Width * _v / _m), Height);
            using (var p = new Pen(Night.On ? Night.Line : Color.FromArgb(190, 195, 202))) e.Graphics.DrawRectangle(p, 0, 0, Width - 1, Height - 1);
        }
    }

    // ==================== Blink & Grade: measuring ====================

    public class Trail { public float X1, Y1, X2, Y2; public double Angle, Rho, Strength; public bool Plane; }

    public class FrameGrade
    {
        public string Path, Error; public FrameSky Sky; public byte[] Thumb;
        public double Fwhm, Scale, Round = 1, Coherence; public int Measured; public List<Trail> Trails = new List<Trail>();
        public int Score = -1; public string Reason = "Not measured yet"; public bool Discard;
        public string Word { get { return Score < 0 ? "" : Score >= 85 ? "Excellent" : Score >= 70 ? "Good" : Score >= 50 ? "Fair" : "Poor"; } }
    }

    public static class Grader
    {
        public static Func<string, string> Damage; // says what is wrong with a damaged file, or null
        public static FrameGrade Measure(string path, bool red)
        {
            var g = new FrameGrade { Path = path };
            try
            {
                g.Sky = SkyCheck.Measure(path, (h, a, w, ht) => { using (var b = QuickView.FromPixels(h, a, w, ht, 0, red)) g.Thumb = Small(b, 1200); }, (h, a, w, ht, f) =>
                {
                    double? px = h.Number("XPIXSZ", "PIXSIZE1"), fl = h.Number("FOCALLEN"); if (px.HasValue && fl.HasValue && px.Value > 0 && fl.Value > 0) g.Scale = 206.265 * px.Value / fl.Value;
                    Shapes(a, w, ht, f, !string.IsNullOrWhiteSpace(h.Text("BAYERPAT", "COLORTYP")), g); g.Trails = FindTrails(a, w, ht); f.Spots = null;
                });
                if (g.Sky == null) g.Error = "This file could not be read";
                string bad = Damage == null ? null : Damage(path); if (bad != null) g.Error = "Damaged: " + bad;
            }
            catch (Exception ex) { g.Error = "This file could not be read: " + ex.Message; }
            return g;
        }

        // A smaller copy, kept in memory so blinking is fast
        private static byte[] Small(Bitmap b, int max)
        {
            double s = Math.Min(1, max / (double)Math.Max(b.Width, b.Height)); int w = Math.Max(1, (int)(b.Width * s)), h = Math.Max(1, (int)(b.Height * s));
            using (var t = new Bitmap(w, h, PixelFormat.Format24bppRgb)) using (var ms = new MemoryStream())
            {
                using (var g = Graphics.FromImage(t)) { g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic; g.DrawImage(b, new Rectangle(0, 0, w, h)); }
                var enc = ImageCodecInfo.GetImageEncoders().First(c => c.MimeType == "image/jpeg"); using (var ps = new EncoderParameters(1)) { ps.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 90L); t.Save(ms, enc, ps); }
                return ms.ToArray();
            }
        }

        // Size (FWHM) and roundness of the stars. Each star is matched with an oval bell shape.
        private static void Shapes(float[] a, int w, int h, FrameSky f, bool color, FrameGrade g)
        {
            float[] im = a; int iw = w, ih = h, k = 2, bw = w / 2; // k: from the half-size star list to this image
            if (color)
            {
                // Give the red, green and blue pixels the same weight, so the color pattern does not disturb the shape of the stars
                var sum = new double[4]; foreach (int s in f.Spots) { int x = (s % bw) * 2, y = (s / bw) * 2; if (x < 4 || y < 4 || x >= w - 6 || y >= h - 6) continue; for (int j = -4; j < 6; j++) for (int i = -4; i < 6; i++) sum[((y + j) & 1) * 2 + ((x + i) & 1)] += a[(y + j) * w + x + i]; }
                double mean = sum.Average(); if (sum.Min() <= mean * 0.05) return; im = new float[a.Length]; var gain = sum.Select(v => (float)Math.Min(4, mean / v)).ToArray();
                Parallel.For(0, h, y => { for (int x = 0; x < w; x++) im[y * w + x] = a[y * w + x] * gain[(y & 1) * 2 + (x & 1)]; });
            }
            const int R = 16; float top = 0; for (int i = 0; i < im.Length; i += 3) if (im[i] > top) top = im[i];
            float limit = top > 30000 ? top * 0.8f : float.MaxValue, floor = f.Noise * 4;
            var cand = new List<Tuple<float, int, int>>();
            foreach (int s in f.Spots)
            {
                int x = (s % bw) * k, y = (s / bw) * k; if (x < R + 3 || y < R + 3 || x >= iw - R - 3 || y >= ih - R - 3) continue;
                int bx = x, by = y; for (int j = -1; j <= 2; j++) for (int i = -1; i <= 2; i++) if (im[(y + j) * iw + x + i] > im[by * iw + bx]) { bx = x + i; by = y + j; }
                float v = im[by * iw + bx]; if (v < limit && v > floor) cand.Add(Tuple.Create(v, bx, by));
            }
            var fw = new List<double>(); var ro = new List<double>(); double c2 = 0, s2 = 0, wt = 0;
            foreach (var c in cand.OrderByDescending(t => t.Item1).Take(250))
            {
                double cx = c.Item2, cy = c.Item3, xx = 4, yy = 4, xy = 0; bool ok = false;
                for (int it = 0; it < 40; it++)
                {
                    double det = xx * yy - xy * xy; if (det < 0.02 || xx > 90 || yy > 90) break; double ix = yy / det, iy = xx / det, ixy = -xy / det, sw = 0, mx = 0, my = 0, sxx = 0, syy = 0, sxy = 0;
                    int r = Math.Min(R, (int)Math.Ceiling(3.2 * Math.Sqrt(Math.Max(xx, yy))) + 1), x0 = (int)Math.Round(cx), y0 = (int)Math.Round(cy); if (x0 < r || y0 < r || x0 >= iw - r || y0 >= ih - r) break;
                    for (int y = y0 - r; y <= y0 + r; y++) for (int x = x0 - r; x <= x0 + r; x++)
                    {
                        double dx = x - cx, dy = y - cy, e = ix * dx * dx + 2 * ixy * dx * dy + iy * dy * dy; if (e > 16) continue;
                        double q = Math.Exp(-0.5 * e) * im[y * iw + x]; sw += q; mx += q * dx; my += q * dy; sxx += q * dx * dx; syy += q * dy * dy; sxy += q * dx * dy;
                    }
                    if (sw <= 0) break; mx /= sw; my /= sw; double nx = 2 * (sxx / sw - mx * mx), ny = 2 * (syy / sw - my * my), nz = 2 * (sxy / sw - mx * my); cx += mx; cy += my;
                    if (Math.Abs(cx - c.Item2) > 4 || Math.Abs(cy - c.Item3) > 4 || nx <= 0.05 || ny <= 0.05) break;
                    double ch = Math.Abs(nx - xx) + Math.Abs(ny - yy) + Math.Abs(nz - xy); xx = nx; yy = ny; xy = nz; if (ch < 0.02) { ok = true; break; }
                }
                if (!ok) continue;
                double tr = (xx + yy) / 2, df = Math.Sqrt((xx - yy) * (xx - yy) / 4 + xy * xy), big = tr + df, small = tr - df; if (small <= 0.05) continue;
                fw.Add(2.3548 * Math.Sqrt(Math.Sqrt(big * small))); ro.Add(Math.Sqrt(small / big)); c2 += xx - yy == 0 && xy == 0 ? 0 : (xx - yy) / 2 / big; s2 += xy / big; wt += df / big;
            }
            g.Measured = fw.Count; if (fw.Count < 5) return; fw.Sort(); ro.Sort(); g.Fwhm = fw[fw.Count / 2]; g.Round = ro[ro.Count / 2]; g.Coherence = wt > 0 ? Math.Sqrt(c2 * c2 + s2 * s2) / wt : 0;
        }

        private static readonly Dictionary<string, float[]> Chords = new Dictionary<string, float[]>();
        private const int Angles = 360;

        // Long straight lines: satellites and airplanes
        private static List<Trail> FindTrails(float[] a, int w, int h)
        {
            int bf = Math.Max(1, (Math.Max(w, h) + 799) / 800), W = w / bf, H = h / bf; var b = new float[W * H];
            for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { float s = 0; for (int j = 0; j < bf; j++) for (int i = 0; i < bf; i++) s += Math.Min(a[(y * bf + j) * w + x * bf + i], 20000f); b[y * W + x] = s; }
            // Take away anything larger than a trail is wide, such as nebulae
            const int T = 14; int tw = W / T, th = H / T; if (tw < 6 || th < 6) return new List<Trail>(); var med = new float[tw * th]; var buf = new float[T * T];
            for (int ty = 0; ty < th; ty++) for (int tx = 0; tx < tw; tx++) { for (int j = 0; j < T; j++) Array.Copy(b, (ty * T + j) * W + tx * T, buf, j * T, T); Array.Sort(buf); med[ty * tw + tx] = buf[buf.Length / 2]; }
            for (int y = 0; y < H; y++) for (int x = 0; x < W; x++)
            {
                float gx = Math.Max(0, Math.Min(tw - 1.001f, (x + 0.5f) / T - 0.5f)), gy = Math.Max(0, Math.Min(th - 1.001f, (y + 0.5f) / T - 0.5f)); int ix = (int)gx, iy = (int)gy; float fx = gx - ix, fy = gy - iy;
                b[y * W + x] -= (med[iy * tw + ix] * (1 - fx) + med[iy * tw + ix + 1] * fx) * (1 - fy) + (med[(iy + 1) * tw + ix] * (1 - fx) + med[(iy + 1) * tw + ix + 1] * fx) * fy;
            }
            var sm = (float[])b.Clone(); Array.Sort(sm); float sig = Math.Max(1e-6f, (sm[(int)(sm.Length * 0.8)] - sm[(int)(sm.Length * 0.2)]) / 1.683f), mid = sm[sm.Length / 2];
            // Leave out stars: bright spots that are not long
            var used = new bool[W * H]; var seen = new bool[W * H]; var st = new Stack<int>(); var comp = new List<int>();
            for (int p0 = 0; p0 < b.Length; p0++)
            {
                if (seen[p0] || b[p0] - mid < 4 * sig) continue; comp.Clear(); st.Push(p0); seen[p0] = true; int xa = W, xb = 0, ya = H, yb = 0; float peak = 0;
                while (st.Count > 0) { int p = st.Pop(), x = p % W, y = p / W; comp.Add(p); if (b[p] > peak) peak = b[p]; xa = Math.Min(xa, x); xb = Math.Max(xb, x); ya = Math.Min(ya, y); yb = Math.Max(yb, y); for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) { int nx = x + i, ny = y + j, q = ny * W + nx; if (nx >= 0 && ny >= 0 && nx < W && ny < H && !seen[q] && b[q] - mid >= 4 * sig) { seen[q] = true; st.Push(q); } } }
                double len = Math.Sqrt((xb - xa) * (xb - xa) + (yb - ya) * (yb - ya)); if ((len > 45 && comp.Count < len * 9) || (len >= 12 && comp.Count < len * 3)) continue;
                int grow = peak > 60 * sig ? 4 : peak > 15 * sig ? 3 : 2; foreach (int p in comp) { int x = p % W, y = p / W; for (int j = Math.Max(0, y - grow); j <= Math.Min(H - 1, y + grow); j++) for (int i = Math.Max(0, x - grow); i <= Math.Min(W - 1, x + grow); i++) used[j * W + i] = true; }
            }
            var pts = new List<int>(); int open = 0; for (int y = 2; y < H - 2; y++) for (int x = 2; x < W - 2; x++) { int p = y * W + x; if (used[p]) continue; open++; if (b[p] - mid > 1.5f * sig) pts.Add(p); }
            double rate = pts.Count / (double)Math.Max(1, open); if (rate > 0.25) return new List<Trail>();
            var ct = new float[Angles]; var sn = new float[Angles]; for (int t = 0; t < Angles; t++) { ct[t] = (float)Math.Cos(t * Math.PI / Angles); sn[t] = (float)Math.Sin(t * Math.PI / Angles); }
            int D = (int)Math.Sqrt(W * W + H * H) + 2, NR = 2 * D + 1; float[] chord; string key = W + "x" + H;
            lock (Chords)
                if (!Chords.TryGetValue(key, out chord))
                {
                    chord = new float[Angles * NR]; var cc = chord;
                    Parallel.For(0, Angles, t => { for (int y = 2; y < H - 2; y++) for (int x = 2; x < W - 2; x++) cc[t * NR + D + (int)Math.Round(x * ct[t] + y * sn[t])]++; }); Chords[key] = chord;
                }
            var res = new List<Trail>(); var acc = new int[Angles * NR];
            for (int round = 0; round < 6; round++)
            {
                var P = pts; Parallel.For(0, Angles, t => { int o = t * NR + D; Array.Clear(acc, t * NR, NR); float c = ct[t], s = sn[t]; foreach (int p in P) acc[o + (int)Math.Round((p % W) * c + (p / W) * s)]++; });
                double best = 0; int bi = -1; for (int i = 0; i < acc.Length; i++) { float L = chord[i]; if (L < W * 0.25f) continue; double e = L * rate, z = (acc[i] - e) / Math.Sqrt(e + 1); if (z > best) { best = z; bi = i; } }
                if (best < 8.5) break;
                int bt = bi / NR; float rho = bi % NR - D, cs = ct[bt], sc = sn[bt];
                // Walk along the line: a real trail is there most of the way, and there is nothing beside it
                const int SEG = 24; var hit = new int[SEG]; var len2 = new int[SEG]; int inside = 0, beside = 0;
                Func<int, double> along = p => -(p % W) * sc + (p / W) * cs;
                double tx0 = double.MaxValue, tx1 = double.MinValue; for (int q = -2 * D; q <= 2 * D; q++) { double x = rho * cs - q * sc, y = rho * sc + q * cs; if (x >= 2 && y >= 2 && x < W - 2 && y < H - 2) { tx0 = Math.Min(tx0, q); tx1 = Math.Max(tx1, q); } }
                foreach (int p in pts) { double d = (p % W) * cs + (p / W) * sc - rho; if (Math.Abs(d) <= 1.6) { int s = Math.Max(0, Math.Min(SEG - 1, (int)((along(p) - tx0) / Math.Max(1, tx1 - tx0) * SEG))); hit[s]++; inside++; } else if (Math.Abs(d) >= 6 && Math.Abs(d) <= 9.2) beside++; }
                double segLen = (tx1 - tx0) / SEG, want = segLen * 3.2 * rate; int run = 0, gap = 0, start = 0, bs = 0, be = -1;
                for (int s = 0; s <= SEG; s++)
                {
                    bool on = s < SEG && hit[s] > want + 1.2 * Math.Sqrt(want + 1); if (on) { if (run == 0) start = s; run = s - start + 1; gap = 0; if (run > be - bs + 1) { bs = start; be = s; } } else if (run > 0 && ++gap > 2) { run = 0; gap = 0; }
                }
                double length = (be - bs + 1) * segLen, sideExcess = beside / 2.0 - (tx1 - tx0) * 3.2 * rate, midExcess = inside - (tx1 - tx0) * 3.2 * rate; int on2 = 0; for (int s = bs; s <= be; s++) if (hit[s] > want + 1.2 * Math.Sqrt(want + 1)) on2++;
                bool real = length > W * 0.3 && on2 >= 0.7 * (be - bs + 1) && sideExcess < 0.45 * midExcess;
                if (real)
                {
                    // The flashing lights of an airplane are evenly spaced along the line
                    int n = Math.Max(8, (int)((be - bs + 1) * segLen)); var prof = new float[n]; for (int i = 0; i < n; i++) { double q = tx0 + bs * segLen + i; float m = 0; for (int d = -1; d <= 1; d++) { int x = (int)Math.Round((rho + d) * cs - q * sc), y = (int)Math.Round((rho + d) * sc + q * cs); if (x >= 0 && y >= 0 && x < W && y < H) m = Math.Max(m, b[y * W + x] - mid); } prof[i] = m; }
                    var sp = prof.OrderBy(v => v).ToArray(); float cut = Math.Max(5 * sig, 2.5f * sp[n / 2]); var pk = new List<int>(); for (int i = 1; i < n - 1; i++) if (prof[i] > cut && prof[i] >= prof[i - 1] && prof[i] > prof[i + 1] && (pk.Count == 0 || i - pk[pk.Count - 1] > 8)) pk.Add(i);
                    bool flash = false; double chance = pk.Count * 5.0 / n;
                    if (pk.Count >= 5 && chance < 0.35) for (int k = 0; k < 3 && !flash; k++) for (double gap2 = 12; gap2 <= n / 5.5 && !flash; gap2 += 0.25)
                    {
                        int want2 = 0, got = 0; for (double q = pk[k]; q < n; q += gap2) { want2++; if (pk.Any(v => Math.Abs(v - q) <= 2)) got++; }
                        if (want2 >= 5 && got >= 5 && got >= 0.85 * want2 && pk[k] < 1.5 * gap2) flash = true;
                    }
                    double q0 = tx0 + bs * segLen, q1 = tx0 + (be + 1) * segLen; 
                    res.Add(new Trail { X1 = (float)((rho * cs - q0 * sc) / W), Y1 = (float)((rho * sc + q0 * cs) / H), X2 = (float)((rho * cs - q1 * sc) / W), Y2 = (float)((rho * sc + q1 * cs) / H), Angle = bt * 180.0 / Angles, Rho = rho / W, Strength = best, Plane = flash });
                }
                float r0 = rho; pts = pts.Where(p => Math.Abs((p % W) * cs + (p / W) * sc - r0) > 4).ToList();
                if (!real && round >= 3) break;
            }
            // Two lines side by side are the lights of one airplane
            for (int i = 0; i < res.Count; i++) for (int j = res.Count - 1; j > i; j--)
            {
                double da = Math.Abs(res[i].Angle - res[j].Angle), dr = Math.Abs(res[i].Rho - res[j].Rho); if (da > 90) { da = 180 - da; dr = Math.Abs(res[i].Rho + res[j].Rho); }
                if (da < 2 && dr < 0.06) { if (dr > 0.008) res[i].Plane = true; res.RemoveAt(j); }
            }
            return res;
        }

        // ---------- Scores ----------
        private static double Mid(IEnumerable<double> v, double q) { var l = v.OrderBy(x => x).ToList(); return l.Count == 0 ? 0 : l[(int)Math.Round(q * (l.Count - 1))]; }

        // Compares frames of the same target, filter, exposure and camera, and explains every point that is taken off
        public static void Score(List<FrameGrade> all)
        {
            foreach (var x in all.Where(x => x.Error != null)) { x.Score = 0; x.Reason = x.Error; }
            var by = all.Where(x => x.Error == null && x.Sky != null).ToDictionary(x => x.Sky);
            foreach (var grp in SkyCheck.Groups(by.Keys))
            {
                string note; bool judged = SkyCheck.Judge(grp, 1, out note); var fr = grp.Select(s => by[s]).ToList(); bool few = fr.Count < SkyCheck.MinFrames;
                // The same line in the same place in many frames is the camera, not a satellite
                foreach (var x in fr) x.Trails.RemoveAll(t => { int same = fr.Count(o => o != x && o.Trails.Any(u => Math.Min(Math.Abs(u.Angle - t.Angle), 180 - Math.Abs(u.Angle - t.Angle)) < 4 && Math.Abs(Math.Abs(u.Rho) - Math.Abs(t.Rho)) < 0.015)); return same >= 2 && same >= 0.08 * fr.Count; });
                double sharp = Mid(fr.Where(x => x.Measured >= 5 && !x.Sky.Bad).Select(x => x.Fwhm), 0.25), sky = Mid(fr.Where(x => !x.Sky.Bad).Select(x => (double)x.Sky.SkyLevel), 0.5);
                foreach (var x in fr)
                {
                    var why = new List<Tuple<double, string>>(); Action<double, string> off = (p, t) => { if (p >= 1) why.Add(Tuple.Create(p, t)); }; bool shape = x.Measured >= 5;
                    if (x.Sky.Bad) off(x.Sky.Level < 0.2 || x.Sky.Stars == 0 ? 90 : 60, char.ToLowerInvariant(x.Sky.Reason[0]) + x.Sky.Reason.Substring(1)); else if (judged) off(Math.Min(35, (0.88 - x.Sky.Level) * 90), "stars " + Math.Round((1 - x.Sky.Level) * 100) + "% dimmer than in your clear frames (thin clouds, or low in the sky)");
                    if (!shape && !x.Sky.Bad) off(50, "too few stars to measure");
                    if (shape && !few && sharp > 0) off(Math.Min(45, (x.Fwhm / sharp - 1.08) * 90), "stars " + Math.Round((x.Fwhm / sharp - 1) * 100) + "% larger than in your sharpest frames (focus or unsteady air)");
                    if (shape) off(Math.Min(45, (0.86 - x.Round) * 160), x.Coherence > 0.55 ? "stars stretched in one direction (guiding, wind or a bump)" : "stars not round (tilt, focus or optics)");
                    int pl = x.Trails.Count(t => t.Plane), sa = x.Trails.Count - pl; if (sa > 0) off(Math.Min(14, 4 + 3 * sa), sa == 1 ? "1 trail, probably a satellite" : sa + " trails, probably satellites"); if (pl > 0) off(Math.Min(24, 6 + 9 * pl), pl == 1 ? "1 trail, probably an airplane" : pl + " trails, probably airplanes");
                    if (sky > 0 && !few) off(Math.Min(20, (x.Sky.SkyLevel / sky - 1.25) * 40), "sky " + Math.Round((x.Sky.SkyLevel / sky - 1) * 100) + "% brighter than usual (moon, dawn or lights)");
                    x.Score = (int)Math.Max(0, Math.Round(100 - why.Sum(p => p.Item1))); string s = string.Join("; ", why.OrderByDescending(p => p.Item1).Select(p => p.Item2));
                    x.Reason = s == "" ? "Sharp, round stars and a clear sky" : char.ToUpperInvariant(s[0]) + s.Substring(1); if (few) x.Reason += ". Only " + fr.Count + " frame(s) like this, so sharpness and clouds were not compared";
                }
            }
        }
        public static string Size(FrameGrade g) { return g.Measured < 5 ? "-" : g.Scale > 0 ? (g.Fwhm * g.Scale).ToString("0.0") + "\"" : g.Fwhm.ToString("0.0") + " px"; }
    }

    // ==================== Blink & Grade: the window ====================
    public class BlinkDialog : AstroForm
    {
        // move(frames, folder, reasons) moves the discarded frames and returns the ones it moved. folder is null for the _Rejected folder of each object.
        private readonly Func<List<FrameGrade>, string, List<string>> _move; private readonly Func<string, string, string> _pick;
        private readonly List<FrameGrade> _all; private List<FrameGrade> _view = new List<FrameGrade>();
        private readonly DataGridView _grid; private readonly PictureCanvas _pic; private readonly TextBox _info, _folder; private readonly Label _sum, _state; private readonly ComboBox _show; private readonly NumericUpDown _speed, _below; private readonly Button _play, _go, _zoom; private readonly CheckBox _marks; private readonly RadioButton _toRejected, _toFolder; private readonly NightBar _bar;
        private readonly System.Windows.Forms.Timer _blink = new System.Windows.Forms.Timer(); private readonly System.Threading.CancellationTokenSource _stop = new System.Threading.CancellationTokenSource();
        private Bitmap _img; private int _done, _sort = -1; private bool _asc = true, _closed; private string _full;
        public static Action<BlinkDialog> TestHook; public static bool? TestAnswer; // used by automated tests
        public bool Finished; public List<FrameGrade> Frames { get { return _all; } }

        public BlinkDialog(List<string> files, string title, Func<List<FrameGrade>, string, List<string>> move, Func<string, string, string> pick)
        {
            _move = move; _pick = pick; _all = files.Select(f => new FrameGrade { Path = f }).ToList();
            Text = "Blink & Grade: " + title; ClientSize = new Size(1330, 780); MinimumSize = new Size(1180, 600); StartPosition = FormStartPosition.CenterParent; Font = new Font("Segoe UI", 9.5f); ShowInTaskbar = false; MinimizeBox = false; KeyPreview = true;
            var help = new Label { Text = "P: play / pause     Left / Right: previous / next     Space: discard or keep     D: discard, next     K: keep, next     Z: zoom     T: mark trails", Location = new Point(14, 10), Size = new Size(1300, 22), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, UseMnemonic = false };
            var l1 = new Label { Text = "Show:", Location = new Point(14, 42), AutoSize = true }; _show = new ComboBox { Location = new Point(62, 38), Size = new Size(170, 26), DropDownStyle = ComboBoxStyle.DropDownList }; _show.Items.Add("All frames"); _show.SelectedIndex = 0;
            var l2 = new Label { Text = "Check frames that score below", Location = new Point(250, 42), AutoSize = true, UseMnemonic = false }; _below = new NumericUpDown { Location = new Point(446, 39), Size = new Size(58, 25), Minimum = 1, Maximum = 100, Value = 50 };
            var chk = new Button { Text = "Check", Location = new Point(512, 37), Size = new Size(64, 28) }; var none = new Button { Text = "Uncheck All", Location = new Point(582, 37), Size = new Size(98, 28) };
            _grid = new DataGridView { Location = new Point(14, 74), Size = new Size(666, 546), Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right, Tag = "_darkOv_grid", VirtualMode = true, AllowUserToAddRows = false, AllowUserToDeleteRows = false, AllowUserToResizeRows = false, RowHeadersVisible = false, MultiSelect = true, SelectionMode = DataGridViewSelectionMode.FullRowSelect, BackgroundColor = Color.White, AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill, ScrollBars = ScrollBars.Vertical, ShowCellToolTips = true };
            _grid.Columns.Add(new DataGridViewCheckBoxColumn { HeaderText = "Discard", FillWeight = 52, SortMode = DataGridViewColumnSortMode.NotSortable });
            foreach (var c in new[] { Tuple.Create("Frame", 150), Tuple.Create("Filter", 42), Tuple.Create("Score", 46), Tuple.Create("FWHM", 50), Tuple.Create("Round", 46), Tuple.Create("Stars", 46), Tuple.Create("Trails", 44), Tuple.Create("Reason", 200) }) _grid.Columns.Add(new DataGridViewTextBoxColumn { HeaderText = c.Item1, FillWeight = c.Item2, ReadOnly = true, SortMode = DataGridViewColumnSortMode.Programmatic });
            _pic = new PictureCanvas { Location = new Point(690, 40), Size = new Size(626, 470), Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Right };
            int x = 690; Func<string, int, Button> add = (t, w) => { var b = new Button { Text = t, Location = new Point(x, 518), Size = new Size(w, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Right, TabStop = false }; x += w + 5; Controls.Add(b); return b; };
            add("Previous", 78).Click += (s, e) => { Pause(); Go(-1); }; _play = add("Play", 70); _play.Click += (s, e) => Play(); add("Next", 60).Click += (s, e) => { Pause(); Go(1); };
            var l3 = new Label { Text = "Images per second:", Location = new Point(x + 6, 524), AutoSize = true, Anchor = AnchorStyles.Bottom | AnchorStyles.Right }; _speed = new NumericUpDown { Location = new Point(x + 132, 521), Size = new Size(50, 25), Minimum = 1, Maximum = 10, Value = 3, Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            x += 192; _zoom = add("Zoom: Fit", 92); _zoom.Click += (s, e) => Zoom(); _marks = new CheckBox { Text = "Mark trails", Checked = true, Location = new Point(x + 4, 522), Size = new Size(100, 24), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            _info = new TextBox { Location = new Point(690, 556), Size = new Size(626, 102), Anchor = AnchorStyles.Bottom | AnchorStyles.Right, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, BackColor = Color.White, TabStop = false };
            _sum = new Label { Location = new Point(14, 628), Size = new Size(666, 22), Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right, UseMnemonic = false };
            _bar = new NightBar { Location = new Point(14, 656), Size = new Size(300, 14), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Maximum = Math.Max(1, _all.Count) }; _state = new Label { Location = new Point(322, 652), Size = new Size(358, 22), Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right, UseMnemonic = false };
            var l4 = new Label { Text = "Move the discarded frames to:", Location = new Point(14, 688), AutoSize = true, Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            _toRejected = new RadioButton { Text = "A \"" + SkyCheck.RejectedName + "\" folder inside the object folder", Checked = true, Location = new Point(214, 686), Size = new Size(330, 24), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            _toFolder = new RadioButton { Text = "This folder:", Location = new Point(550, 686), Size = new Size(100, 24), Anchor = AnchorStyles.Bottom | AnchorStyles.Left }; _folder = new TextBox { Location = new Point(652, 686), Size = new Size(560, 25), Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right, ReadOnly = true };
            var browse = new Button { Text = "Browse...", Location = new Point(1220, 684), Size = new Size(96, 28), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            var save = new Button { Text = "Save This List...", Location = new Point(14, 734), Size = new Size(130, 34), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            _go = new Button { Text = "Execute: Move Discarded Frames...", Location = new Point(950, 734), Size = new Size(250, 34), Anchor = AnchorStyles.Bottom | AnchorStyles.Right, BackColor = Color.FromArgb(0, 120, 215), ForeColor = Color.White, FlatStyle = FlatStyle.Flat, Enabled = false }; var close = new Button { Text = "Close", Location = new Point(1208, 734), Size = new Size(108, 34), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            _grid.CellValueNeeded += (s, e) => { if (e.RowIndex < _view.Count) e.Value = e.ColumnIndex == 0 ? (object)_view[e.RowIndex].Discard : Cell(_view[e.RowIndex], e.ColumnIndex); };
            _grid.CellValuePushed += (s, e) => { if (e.ColumnIndex == 0 && e.RowIndex < _view.Count) { _view[e.RowIndex].Discard = Convert.ToBoolean(e.Value); Totals(); } };
            _grid.CurrentCellDirtyStateChanged += (s, e) => { if (_grid.IsCurrentCellDirty) _grid.CommitEdit(DataGridViewDataErrorContexts.Commit); };
            _grid.CellToolTipTextNeeded += (s, e) => { if (e.RowIndex >= 0 && e.RowIndex < _view.Count && e.ColumnIndex > 0) e.ToolTipText = e.ColumnIndex == 1 ? Path.GetFileName(_view[e.RowIndex].Path) : Cell(_view[e.RowIndex], e.ColumnIndex); };
            _grid.CellFormatting += (s, e) => { if (e.ColumnIndex != 3 || e.RowIndex >= _view.Count || Night.On) return; int v = _view[e.RowIndex].Score; if (v >= 0) e.CellStyle.ForeColor = v >= 70 ? Color.FromArgb(16, 124, 16) : v >= 50 ? Color.FromArgb(157, 93, 0) : Color.FromArgb(196, 43, 28); };
            _grid.ColumnHeaderMouseClick += (s, e) => { if (e.ColumnIndex == 0) return; _asc = _sort != e.ColumnIndex || !_asc; _sort = e.ColumnIndex; Filter(); };
            _grid.SelectionChanged += (s, e) => ShowCurrent(); _show.SelectedIndexChanged += (s, e) => Filter(); _marks.CheckedChanged += (s, e) => ShowCurrent();
            chk.Click += (s, e) => { foreach (var f in _view) if (f.Score >= 0 && f.Score < _below.Value) f.Discard = true; _grid.Invalidate(); Totals(); }; none.Click += (s, e) => { foreach (var f in _view) f.Discard = false; _grid.Invalidate(); Totals(); };
            _blink.Tick += (s, e) => { if (_view.Count == 0) return; int r = Row; for (int i = 1; i <= _view.Count; i++) { int n = (r + i) % _view.Count; if (_view[n].Thumb != null) { Select(n); break; } } }; _speed.ValueChanged += (s, e) => _blink.Interval = 1000 / (int)_speed.Value; _blink.Interval = 333;
            browse.Click += (s, e) => Browse(); _toFolder.CheckedChanged += (s, e) => { if (_toFolder.Checked && _folder.Text == "") Browse(); }; save.Click += (s, e) => SaveList(); _go.Click += (s, e) => Execute(); close.Click += (s, e) => Close();
            FormClosing += (s, e) =>
            {
                if (_all.Any(f => f.Discard) && TestHook == null && NightBox.Show(this, "You have marked frames to discard, but they have not been moved.\n\nClose anyway?", "Blink & Grade", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) { e.Cancel = true; return; }
                _closed = true; _blink.Stop(); _stop.Cancel();
            };
            Disposed += (s, e) => { _pic.Show(null, ""); if (_img != null) _img.Dispose(); _blink.Dispose(); };
            Shown += (s, e) => { _grid.Focus(); ShowCurrent(); Measure(); if (TestHook != null) TestHook(this); };
            Controls.AddRange(new Control[] { help, l1, _show, l2, _below, chk, none, _grid, _pic, l3, _speed, _marks, _info, _sum, _bar, _state, l4, _toRejected, _toFolder, _folder, browse, save, _go, close });
            if (Night.On) DarkGrid(); Filter();
        }

        private void DarkGrid()
        {
            var g = _grid; g.EnableHeadersVisualStyles = false; g.BackgroundColor = Night.Back; g.GridColor = Color.FromArgb(60, 16, 16); g.BorderStyle = BorderStyle.None; g.ColumnHeadersBorderStyle = DataGridViewHeaderBorderStyle.Single;
            var h = g.ColumnHeadersDefaultCellStyle; h.BackColor = h.SelectionBackColor = Night.Button; h.ForeColor = h.SelectionForeColor = Night.Text; var d = g.DefaultCellStyle; d.BackColor = Night.Input; d.ForeColor = Night.Text; d.SelectionBackColor = Night.Hot; d.SelectionForeColor = Night.Bright;
            g.CellPainting += (s, e) =>
            {
                if (e.RowIndex < 0 || e.ColumnIndex != 0) return; bool sel = (e.State & DataGridViewElementStates.Selected) != 0, on = e.FormattedValue is bool && (bool)e.FormattedValue; var r = e.CellBounds;
                using (var b = new SolidBrush(sel ? Night.Hot : Night.Input)) e.Graphics.FillRectangle(b, r); using (var p = new Pen(g.GridColor)) { e.Graphics.DrawLine(p, r.Left, r.Bottom - 1, r.Right, r.Bottom - 1); e.Graphics.DrawLine(p, r.Right - 1, r.Top, r.Right - 1, r.Bottom); }
                int x = r.X + (r.Width - 13) / 2, y = r.Y + (r.Height - 13) / 2; using (var p = new Pen(Night.Text)) e.Graphics.DrawRectangle(p, x, y, 12, 12); if (on) using (var p = new Pen(Night.Bright, 2)) { e.Graphics.DrawLine(p, x + 3, y + 6, x + 5, y + 9); e.Graphics.DrawLine(p, x + 5, y + 9, x + 10, y + 3); } e.Handled = true;
            };
            foreach (Control c in g.Controls) if (c is ScrollBar) Night.ScrollBars(c);
        }

        // ---------- Measuring in the background ----------
        private void Measure()
        {
            var stop = _stop.Token; bool red = Night.On;
            Task.Run(() =>
            {
                try
                {
                    Parallel.For(0, _all.Count, new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, Math.Min(3, Environment.ProcessorCount / 2)), CancellationToken = stop }, i =>
                    {
                        var g = Grader.Measure(_all[i].Path, red); if (stop.IsCancellationRequested) return;
                        BeginInvoke(new Action(() => { if (_closed) return; var f = _all[i]; f.Thumb = g.Thumb; f.Sky = g.Sky; f.Error = g.Error; f.Fwhm = g.Fwhm; f.Scale = g.Scale; f.Round = g.Round; f.Coherence = g.Coherence; f.Measured = g.Measured; f.Trails = g.Trails; f.Reason = "Measured. The score comes when all frames are done"; _done++; Progress(); if (Cur == f) ShowCurrent(); }));
                    });
                }
                catch { }
            });
            Progress();
        }
        private void Progress()
        {
            _bar.Value = Math.Min(_bar.Maximum, _done); _grid.Invalidate(); if (_done < _all.Count) { _state.Text = "Measuring " + (_done + 1) + " of " + _all.Count + ". You can blink while it works."; return; }
            Grader.Score(_all); Finished = true; _state.Text = "All frames are measured and graded.";
            foreach (string n in _all.Select(f => Filt(f)).Distinct().OrderBy(n => n)) _show.Items.Add("Filter: " + n); foreach (string w in new[] { "Poor", "Fair", "Good", "Excellent" }) if (_all.Any(f => f.Word == w)) _show.Items.Add("Grade: " + w); if (_all.Any(f => f.Trails.Count > 0)) _show.Items.Add("With trails"); _show.Items.Add("Checked to discard");
            _grid.Invalidate(); Totals(); ShowCurrent();
        }

        // ---------- The list ----------
        private static string Filt(FrameGrade f) { return f.Sky == null || f.Sky.Filter == "" ? "none" : f.Sky.Filter; }
        private int Row { get { return _grid.CurrentCell == null ? -1 : _grid.CurrentCell.RowIndex; } }
        private FrameGrade Cur { get { int r = Row; return r >= 0 && r < _view.Count ? _view[r] : null; } }
        private static string Short(string f) { f = Path.GetFileNameWithoutExtension(f); return f.Length <= 26 ? f : "..." + f.Substring(f.Length - 24); }
        private static string Cell(FrameGrade f, int c)
        {
            bool m = f.Sky != null; return c == 1 ? Short(f.Path) : c == 2 ? (m ? Filt(f) : "") : c == 3 ? (f.Score < 0 ? "" : f.Score.ToString()) : c == 4 ? (m ? Grader.Size(f) : "") : c == 5 ? (m && f.Measured >= 5 ? f.Round.ToString("0.00") : "") : c == 6 ? (m ? f.Sky.Stars.ToString() : "") : c == 7 ? (m && f.Trails.Count > 0 ? f.Trails.Count.ToString() : "") : f.Reason;
        }
        private void Filter()
        {
            string k = Convert.ToString(_show.SelectedItem); var cur = Cur;
            var q = _all.Where(f => k.StartsWith("Filter: ") ? Filt(f) == k.Substring(8) : k.StartsWith("Grade: ") ? f.Word == k.Substring(7) : k == "With trails" ? f.Trails.Count > 0 : k == "Checked to discard" ? f.Discard : true);
            Func<FrameGrade, double> num = f => _sort == 3 ? f.Score : _sort == 4 ? (f.Measured < 5 ? 999 : f.Fwhm) : _sort == 5 ? f.Round : _sort == 6 ? (f.Sky == null ? 0 : f.Sky.Stars) : f.Trails.Count;
            if (_sort >= 3 && _sort <= 7) q = _asc ? q.OrderBy(num) : q.OrderByDescending(num); else if (_sort > 0) q = _asc ? q.OrderBy(f => Cell(f, _sort), StringComparer.OrdinalIgnoreCase) : q.OrderByDescending(f => Cell(f, _sort), StringComparer.OrdinalIgnoreCase);
            _view = q.ToList(); _grid.RowCount = 0; _grid.RowCount = _view.Count; int at = Math.Max(0, _view.IndexOf(cur)); if (_view.Count > 0) Select(at); _grid.Invalidate(); Totals(); ShowCurrent();
        }
        private void Select(int r) { if (r < 0 || r >= _view.Count) return; _grid.CurrentCell = _grid.Rows[r].Cells[1]; }
        private void Go(int d) { if (_view.Count > 0) Select(Math.Max(0, Math.Min(_view.Count - 1, Row + d))); }
        private void Mark(bool discard, bool next) { var c = Cur; if (c == null) return; c.Discard = discard; _grid.Invalidate(); Totals(); ShowCurrent(); if (next) { Pause(); Go(1); } }
        private void Totals()
        {
            int d = _all.Count(f => f.Discard); var ok = _all.Where(f => f.Score >= 0).ToList();
            _sum.Text = string.Format("{0} frame(s)     Keep {1}     Discard {2}", _all.Count, _all.Count - d, d) + (ok.Count > 0 ? "     Average score " + ok.Average(f => f.Score).ToString("0") : ""); _go.Enabled = d > 0;
        }

        // ---------- The picture ----------
        private void ShowCurrent()
        {
            var f = Cur; if (f == null) { _pic.Show(null, _all.Count == 0 ? "No frames." : "No frames match."); _info.Text = ""; return; }
            string text = Path.GetFileName(f.Path) + "\r\n" + (f.Score >= 0 ? "Score " + f.Score + " (" + f.Word + ")" : "Not graded yet") + (f.Discard ? "     DISCARD" : "") + "\r\n" + (f.Sky == null ? "" : "Star size (FWHM): " + Grader.Size(f) + (f.Scale > 0 && f.Measured >= 5 ? " = " + f.Fwhm.ToString("0.0") + " px" : "") + "     Roundness: " + (f.Measured >= 5 ? f.Round.ToString("0.00") : "-") + "     Stars: " + f.Sky.Stars + "     Trails: " + f.Trails.Count + "\r\n") + string.Join("\r\n", f.Reason.Split(new[] { "; " }, StringSplitOptions.None).Select(p => p.Length > 0 ? char.ToUpperInvariant(p[0]) + p.Substring(1) : p));
            if (_info.Text != text) _info.Text = text;
            _pic.Lines = _marks.Checked ? f.Trails.Select(t => new[] { t.X1, t.Y1, t.X2, t.Y2 }).ToList() : null;
            if (_pic.FullSize && !_blink.Enabled) { LoadFull(f); return; }
            Bitmap b = null; if (f.Thumb != null) try { using (var ms = new MemoryStream(f.Thumb)) using (var t = new Bitmap(ms)) b = new Bitmap(t); } catch { }
            _pic.Show(b, b == null ? (f.Error ?? "Measuring...") : ""); if (_img != null) _img.Dispose(); _img = b; _full = null;
        }
        private void LoadFull(FrameGrade f)
        {
            if (_full == f.Path) return; _full = f.Path; string p = f.Path; bool red = Night.On; _pic.Show(null, "Loading...");
            Task.Run(() => { System.Threading.Thread.Sleep(120); if (_full != p) return; Bitmap b = null; try { b = QuickView.Render(p, 0, red); } catch { } try { BeginInvoke(new Action(() => { if (_closed || _full != p) { if (b != null) b.Dispose(); return; } _pic.Show(b, b == null ? "This image can't be shown." : ""); if (_img != null) _img.Dispose(); _img = b; })); } catch { if (b != null) b.Dispose(); } });
        }
        private void Zoom() { Pause(); _pic.FullSize = !_pic.FullSize; _zoom.Text = _pic.FullSize ? "Zoom: 100%" : "Zoom: Fit"; _full = null; ShowCurrent(); }
        private void Play() { if (_blink.Enabled) { Pause(); return; } if (_pic.FullSize) { _pic.FullSize = false; _zoom.Text = "Zoom: Fit"; } _blink.Start(); _play.Text = "Pause"; }
        private void Pause() { _blink.Stop(); _play.Text = "Play"; }

        protected override bool ProcessCmdKey(ref Message msg, Keys k)
        {
            if (!_below.ContainsFocus && !_speed.ContainsFocus && !_show.DroppedDown)
                switch (k)
                {
                    case Keys.P: Play(); return true;
                    case Keys.Space: if (Cur != null) Mark(!Cur.Discard, false); return true;
                    case Keys.D: Mark(true, true); return true;
                    case Keys.K: Mark(false, true); return true;
                    case Keys.Left: case Keys.Up: Pause(); Go(-1); return true;
                    case Keys.Right: case Keys.Down: Pause(); Go(1); return true;
                    case Keys.Z: Zoom(); return true;
                    case Keys.T: _marks.Checked = !_marks.Checked; return true;
                    case Keys.Escape: Close(); return true;
                }
            return base.ProcessCmdKey(ref msg, k);
        }

        // ---------- Doing it ----------
        private void Browse() { string d = _pick("Select a Folder for the Discarded Frames", _folder.Text != "" ? _folder.Text : _all.Count > 0 ? Path.GetDirectoryName(_all[0].Path) : ""); if (d != null) { _folder.Text = d; _toFolder.Checked = true; } else if (_folder.Text == "") _toRejected.Checked = true; }
        public void Execute(string folder) { _folder.Text = folder; _toFolder.Checked = true; Execute(); }
        public void Execute()
        {
            Pause(); var c = _all.Where(f => f.Discard).ToList(); if (c.Count == 0) return; string to = _toFolder.Checked ? _folder.Text : null;
            if (to == "") { NightBox.Show(this, "Choose a folder first.", "Blink & Grade"); return; }
            string ask = "Move " + c.Count + " frame(s) to " + (to == null ? "the \"" + SkyCheck.RejectedName + "\" folder inside the object folder" : "this folder?\n\n" + to + "\n") + (to == null ? "?" : "") + "\n\nNothing is deleted. The other " + (_all.Count - c.Count) + " frame(s) stay where they are.";
            if ((TestAnswer.HasValue ? (TestAnswer.Value ? DialogResult.Yes : DialogResult.No) : NightBox.Show(this, ask, "Move Discarded Frames?", MessageBoxButtons.YesNo, MessageBoxIcon.Question)) != DialogResult.Yes) return;
            Cursor = Cursors.WaitCursor; HashSet<string> done; try { done = new HashSet<string>(_move(c, to), StringComparer.OrdinalIgnoreCase); } finally { Cursor = Cursors.Default; }
            int left = c.Count - done.Count; _all.RemoveAll(f => done.Contains(f.Path)); Filter(); _state.Text = done.Count + " frame(s) moved.";
            if (left > 0 && TestHook == null) NightBox.Show(this, left + " frame(s) could not be moved. They are still in the list, and the log shows why.", "Some Frames Were Left", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
        private void SaveList()
        {
            using (var d = new SaveFileDialog { Title = "Save This List", Filter = "Spreadsheet (*.csv)|*.csv", FileName = "Frame_grades_" + DateTime.Now.ToString("yyyyMMdd_HHmm") + ".csv" })
            {
                if (Night.File(d, this) != DialogResult.OK) return; Func<string, string> q = s => "\"" + (s ?? "").Replace("\"", "\"\"") + "\""; var ci = CultureInfo.InvariantCulture; var sb = new StringBuilder("File,Filter,Score,Grade,FWHM px,FWHM arcsec,Roundness,Stars,Trails,Discard,Reason\r\n");
                foreach (var f in _view) sb.Append(string.Join(",", new[] { q(f.Path), q(Filt(f)), f.Score.ToString(), f.Word, f.Fwhm.ToString("0.00", ci), f.Scale > 0 ? (f.Fwhm * f.Scale).ToString("0.00", ci) : "", f.Round.ToString("0.00", ci), f.Sky == null ? "" : f.Sky.Stars.ToString(), f.Trails.Count.ToString(), f.Discard ? "yes" : "no", q(f.Reason) })).Append("\r\n");
                try { File.WriteAllText(d.FileName, sb.ToString(), new UTF8Encoding(true)); } catch (Exception ex) { NightBox.Show(this, ex.Message, "Could Not Save"); }
            }
        }
    }

    // ==================== First launch: license and what's new ====================
    public class TextWindow : AstroForm
    {
        // accept: the user has to agree before the app can be used
        public TextWindow(string title, string intro, string body, bool accept)
        {
            Text = title; ClientSize = new Size(700, accept ? 580 : 560); FormBorderStyle = FormBorderStyle.FixedDialog; MaximizeBox = false; MinimizeBox = false; ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent; Font = new Font("Segoe UI", 9.5f);
            var top = new Label { Text = intro, Location = new Point(18, 14), Size = new Size(664, 40), UseMnemonic = false };
            var box = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Location = new Point(18, 58), Size = new Size(664, 440), BackColor = Color.White, Text = body.Replace("\r\n", "\n").Replace("\n", "\r\n"), TabStop = false };
            Shown += (s, e) => BeginInvoke(new Action(() => { box.SelectionStart = 0; box.SelectionLength = 0; box.ScrollToCaret(); }));
            Controls.AddRange(new Control[] { top, box });
            if (accept)
            {
                var agree = new CheckBox { Text = "I have read the license terms and I accept them", Location = new Point(18, 508), AutoSize = true };
                var yes = new Button { Text = "I Accept", Location = new Point(466, 536), Size = new Size(104, 32), Enabled = false, DialogResult = DialogResult.OK };
                var no = new Button { Text = "Decline", Location = new Point(578, 536), Size = new Size(104, 32), DialogResult = DialogResult.Cancel };
                agree.CheckedChanged += (s, e) => { yes.Enabled = agree.Checked; };
                AcceptButton = yes; CancelButton = no; Controls.AddRange(new Control[] { agree, yes, no }); ActiveControl = agree;
            }
            else
            {
                var ok = new Button { Text = "Got It", Location = new Point(578, 514), Size = new Size(104, 32), DialogResult = DialogResult.OK };
                AcceptButton = ok; CancelButton = ok; Controls.Add(ok); ActiveControl = ok;
            }
        }
    }

    public static class Launch
    {
        public const string Version = "1.2.1", Terms = "1";
        public static bool Skip; // used by automated tests

        public static bool ShowLicense(IWin32Window owner, bool accept)
        {
            using (var d = new TextWindow("AstroPull License Agreement", accept ? "Please read these terms before you use AstroPull. You only need to do this once." : "These are the terms you accepted for AstroPull.", Summary + "\n\n" + License, accept))
                return d.ShowDialog(owner) == DialogResult.OK;
        }
        public static void ShowNews(IWin32Window owner)
        {
            using (var d = new TextWindow("What's New in AstroPull v" + Version, "Thank you for using AstroPull. Here is what is new and what was fixed in this version.", News, false)) d.ShowDialog(owner);
        }

        private const string Summary = @"IN SHORT

AstroPull is free software, licensed under the MIT License.

- It comes with NO WARRANTY of any kind. You use it at your own risk.
- The author is NOT LIABLE for any loss or damage from using it, including lost, moved or damaged files.
- Always keep a backup of your images.

This short version is only a summary. The full license below is what applies.

________________________________________
";
        private const string License = @"MIT License

Copyright (c) 2026 Shady-Hill-AP

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the ""Software""), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED ""AS IS"", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.";
        private const string News = @"NEW IN v1.2.1
-------------
- Flats can be sorted By Night (Night_1, Night_2...). They get the same night number as the Lights from that night. Flats taken before noon count as the night before.

CHANGED IN v1.2.1
-----------------
- Same folders as AstroTidy: the PixInsight layout sorts lights by filter, night and exposure, such as H\Night_1\300s, and flats by filter and night.
- Devices that already use the PixInsight layout switch to this by themselves. Uncheck By Exposure or By Night to go back.
- Frames you already have stay where they are, and are not downloaded again. To move them into the new folders, click PixInsight (WBPP).
- Dark flats go in their own DarkFlats folder for every device, not only for N.I.N.A.
- Uneven exposures are shortened in folder names, such as 1.5333s.

FIXED IN v1.2.1
---------------
- If an object already has a folder, AstroPull uses it, even when it is spelled M1 instead of M 1.
- The PixInsight and Siril buttons no longer move masters or PixInsight projects that AstroTidy has put away.
- One frame in the wrong Night folder no longer affects where new frames go, and empty Night folders no longer use up night numbers.
- Switching a rig to Seestar mode and back keeps your folder options.


NEW IN v1.2.0
-----------
- Cloud and obstruction check: each new light frame is compared with your other frames of the same target and filter. Frames with clouds, or with something blocking the view, go to an ""_Obstructed"" folder inside the object folder and are left out of the live stack. Nothing is deleted. Change how strict it is, or turn it off, under Options.
- Blink & Grade: shows your light frames one after another, stretched, and gives each one a score from 0 to 100 with the reasons. It measures star size (FWHM), roundness, clouds and sky brightness, and finds satellite and airplane trails. Check the frames to discard, then move them to a ""_Rejected"" folder in the object folder or to a folder you choose.
- Review Bad Frames: shows the frames that were set aside, one at a time and stretched. Press Space to switch between keep and discard. Kept frames go back into Frames, and discarded ones go to the Recycle Bin.
- N.I.N.A. support: connect to a mini PC running N.I.N.A., with a setup window. Works with FITS and XISF files.
- Color view for mono cameras: combine filters as RGB, SHO or HOO.
- Red night mode for all windows, menus, tooltips and the user guide. You can keep the image preview in true color or turn the whole screen red.
- Black point and brightness sliders on the live preview, and a black point in Curves.
- Verify & Repair Damaged Files also finds scrambled files you already downloaded.
- Satellite trail and cosmic ray removal, and brightness matching between frames when stacking.
- Tooltips on every control and menu.
- User guide section on connecting an ASIAIR, Seestar or N.I.N.A. PC by hand, with troubleshooting tips.
- License agreement and What's New windows on first launch. Both can be opened again from the Help menu.


FIXED
-----
- Light frames no longer end up in two separate folders. All frames now go under ""Frames"" in every layout, and AstroPull offers to move older light frames there.
- Ghost images: files could be copied while the ASIAIR was still changing them. AstroPull now waits, checks each file and downloads it again if it is scrambled.
- The same error no longer repeats for one file. A file that is damaged on the device is reported once and skipped.
- The ""New ASIAIR detected"" message no longer appears by mistake, and its Ignore button works.
- The STF++ button label shows correctly.
- Color calibration no longer makes the sky background too dark.
- The histogram opens without changing the image.
- Overlapping buttons and labels.


IMPROVED
--------
- Background extraction is rewritten and no longer needs a separate star tool.
- Curves are smoother.
- Foraxx, green removal (SCNR) and saturation give better results.
- The preview redraws much faster.
- Saved JPG images have better quality.
- ""Open Session Folder in AstroTidy"" opens the newest AstroTidy version.
- Building a new version keeps your previous version as a backup.


CHANGED
-------
- Siril layout: lights, darks, flats, biases and process are now inside ""Frames"". Set Siril's working folder to the Frames folder.


REMOVED
-------
- The option to delete images from the device after downloading. AstroPull never deletes files from your ASIAIR, Seestar or N.I.N.A. PC.


GOOD TO KNOW
------------
- The cloud check needs at least 5 frames of the same target and filter before it can compare. Earlier frames are checked again once it can.
- If a whole night is equally cloudy, there is no clear frame to compare with, so those frames are not moved.
- Very out-of-focus frames can also be moved, because their stars look dim.";
    }

    // Reads files straight from the device. Windows keeps recently read network files in memory, and when the
    // ASIAIR rewrites a file it can keep handing out the old, half-changed copy. These reads skip that memory.
    public static class DirectFile
    {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] private static extern IntPtr CreateFileW(string name, uint access, uint share, IntPtr sec, uint mode, uint flags, IntPtr tpl);
        [DllImport("kernel32.dll", SetLastError = true)] private static extern bool ReadFile(IntPtr h, IntPtr buf, uint count, out uint read, IntPtr ov);
        [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll")] private static extern bool GetFileSizeEx(IntPtr h, out long size);
        [DllImport("kernel32.dll")] private static extern bool GetFileTime(IntPtr h, IntPtr c, IntPtr a, out long w);
        [DllImport("kernel32.dll")] private static extern bool SetFilePointerEx(IntPtr h, long dist, IntPtr np, uint method);
        [DllImport("kernel32.dll")] private static extern IntPtr VirtualAlloc(IntPtr a, UIntPtr size, uint type, uint protect);
        [DllImport("kernel32.dll")] private static extern bool VirtualFree(IntPtr a, UIntPtr size, uint type);
        private const int Chunk = 1048576;

        // Returns the requested part of the file. The start must be a multiple of 65536. count < 0 reads to the end.
        public static byte[] Read(string path, long start, long count, out long length, out long writeTime)
        {
            length = 0; writeTime = 0;
            if (Environment.OSVersion.Platform == PlatformID.Win32NT)
            {
                IntPtr h = CreateFileW(path, 0x80000000, 7, IntPtr.Zero, 3, 0x28000000, IntPtr.Zero);
                if (h != new IntPtr(-1) && h != IntPtr.Zero)
                {
                    IntPtr buf = VirtualAlloc(IntPtr.Zero, (UIntPtr)Chunk, 0x3000, 4);
                    try
                    {
                        if (buf != IntPtr.Zero && GetFileSizeEx(h, out length) && GetFileTime(h, IntPtr.Zero, IntPtr.Zero, out writeTime))
                        {
                            long want = Math.Max(0, count < 0 ? length - start : Math.Min(count, length - start));
                            var data = new byte[want];
                            bool ok = start == 0 || SetFilePointerEx(h, start, IntPtr.Zero, 0);
                            long off = 0;
                            while (ok && off < want)
                            {
                                uint n;
                                if (!ReadFile(h, buf, (uint)Chunk, out n, IntPtr.Zero)) { ok = false; break; }
                                if (n == 0) break;
                                int take = (int)Math.Min(n, want - off);
                                Marshal.Copy(buf, data, (int)off, take);
                                off += take;
                            }
                            if (ok && off == want) return data;
                        }
                    }
                    finally { if (buf != IntPtr.Zero) VirtualFree(buf, UIntPtr.Zero, 0x8000); CloseHandle(h); }
                }
            }
            using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1048576))
            {
                length = fs.Length; writeTime = File.GetLastWriteTimeUtc(path).Ticks;
                fs.Seek(start, SeekOrigin.Begin);
                var data = new byte[Math.Max(0, count < 0 ? length - start : Math.Min(count, length - start))];
                int off = 0, n;
                while (off < data.Length && (n = fs.Read(data, off, data.Length - off)) > 0) off += n;
                if (off < data.Length) throw new IOException("The file could not be read completely.");
                return data;
            }
        }
    }

    public static class FitsIntegrity
    {
        public static bool IsScrambled(byte[] b)
        {
            long h, d;
            return ReadLayout(b, out h, out d) && HasShiftedData(b, h, d);
        }

        // Returns header size (padded to 2880) and image data size, or false when the header is unreadable.
        public static bool ReadLayout(byte[] b, out long headerLen, out long dataLen)
        {
            headerLen = 0; dataLen = 0;
            int width = 0, height = 0, naxis = 0, naxis3 = 1, bitpix = 0;
            for (int p = 0; p + 80 <= b.Length && p < 288000; p += 80)
            {
                string line = Encoding.ASCII.GetString(b, p, 80);
                string key = line.Substring(0, 8).Trim();
                if (key == "END")
                {
                    headerLen = ((p + 80 + 2879) / 2880) * 2880L;
                    int planes = (naxis >= 3 && naxis3 == 3) ? 3 : 1;
                    dataLen = (long)width * height * planes * (Math.Abs(bitpix) / 8);
                    return dataLen > 0;
                }
                if (line[8] != '=') continue;
                string v = line.Substring(10);
                int sl = v.IndexOf('/');
                if (sl >= 0) v = v.Substring(0, sl);
                v = v.Trim();
                if (key == "NAXIS") int.TryParse(v, out naxis);
                else if (key == "NAXIS1") int.TryParse(v, out width);
                else if (key == "NAXIS2") int.TryParse(v, out height);
                else if (key == "NAXIS3") int.TryParse(v, out naxis3);
                else if (key == "BITPIX") int.TryParse(v, out bitpix);
            }
            return false;
        }

        // The ASIAIR rewrites each sub after saving it (plate-solve keywords), which slides the pixel data by
        // whole 2880-byte FITS blocks. A copy taken during that rewrite contains the same block twice in a row.
        // Real sensor noise never repeats like that, so finding one proves that the file is scrambled.
        public static bool HasShiftedData(byte[] b, long start, long length)
        {
            long end = Math.Min(b.Length, start + length);
            if (end - start < 2880 * 8) return false;

            bool blank = true;
            for (long i = start; i < start + 2880; i++) if (b[i] != 0x20) { blank = false; break; }
            if (blank) return true;

            for (int k = 1; k <= 4; k++)
            {
                long lag = 2880L * k;
                for (long p = start; p + lag + 8 <= end; p += 1440)
                {
                    bool same = true;
                    for (int i = 0; i < 8; i++) if (b[p + i] != b[p + lag + i]) { same = false; break; }
                    if (!same) continue;

                    long lo = p, hi = p + 8;
                    while (lo > start && p - lo < lag && b[lo - 1] == b[lo - 1 + lag]) lo--;
                    while (hi + lag < end && hi - p < lag && b[hi] == b[hi + lag]) hi++;
                    if (hi - lo < lag) continue;

                    // Ignore flat areas (saturated or zero-filled), which repeat naturally
                    var distinct = new HashSet<int>();
                    for (long i = lo; i + 1 < hi && distinct.Count <= 12; i += 2) distinct.Add((b[i] << 8) | b[i + 1]);
                    if (distinct.Count > 12) return true;
                }
            }
            return false;
        }

        public static bool IsScrambled(string path)
        {
            byte[] b;
            using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite, 1048576, FileOptions.SequentialScan))
            {
                if (fs.Length > 1500000000L) return false;
                b = new byte[fs.Length];
                int off = 0, n;
                while (off < b.Length && (n = fs.Read(b, off, b.Length - off)) > 0) off += n;
            }
            long h, d;
            if (!ReadLayout(b, out h, out d)) return false;
            return HasShiftedData(b, h, d);
        }

        // Size + modified time + start and end of the file. If any of it changes during a copy, the copy is discarded.
        public static string Signature(string path)
        {
            long len, time, len2, time2;
            byte[] head = DirectFile.Read(path, 0, 65536, out len, out time);
            byte[] tail = len > 131072 ? DirectFile.Read(path, (len - 65536) / 65536 * 65536, -1, out len2, out time2) : new byte[0];
            using (var sha = SHA256.Create())
                return len + "|" + time + "|" + Convert.ToBase64String(sha.ComputeHash(head)) + Convert.ToBase64String(sha.ComputeHash(tail));
        }
    }

    public static class FitsImageRenderer
    {
        public static bool StarlessPreview = false;
        public static float StarBlendAmount = 0.0f;
        public static float StarSaturation = 1.25f;
        public static string CachedStarSourceKey = "";
        public static FitsPlaneData CachedStarless = null;
        public static FitsPlaneData CachedStarsOnly = null;

        public static void SaveProcessedTiff16(string filePath, FitsPlaneData data, bool autoStretch, int boostLevel)
        {
            int outW = data.Width, outH = data.Height;
            bool color = data.IsColor && data.G != null && data.B != null;
            CurrentBoost = boostLevel;
            float[] rOut = new float[outW * outH];
            float[] gOut = color ? new float[outW * outH] : null;
            float[] bOut = color ? new float[outW * outH] : null;

            if (StarlessPreview && CachedStarless != null)
            {
                var recomb = RecombineStarlessAndStars(data, LastAutoShadowR, LastAutoMidtoneR, LastAutoShadowG, LastAutoMidtoneG, LastAutoShadowB, LastAutoMidtoneB, autoStretch);
                rOut = recomb.R; gOut = recomb.G; bOut = recomb.B;
            }
            else if (color)
            {
                float[] cleanR = data.Clean(0);
                float[] cleanG = data.Clean(1);
                float[] cleanB = data.Clean(2);
                float shR = 0f, mdR = 0.5f, shG = 0f, mdG = 0.5f, shB = 0f, mdB = 0.5f;
                if (autoStretch && (ActiveAdjust == null || (!ActiveAdjust.UseManualHist && !ActiveAdjust.Layers.Exists(l => l.UseHist))))
                {
                    ComputeStfParameters(cleanR, boostLevel, out shR, out mdR);
                    ComputeStfParameters(cleanG, boostLevel, out shG, out mdG);
                    ComputeStfParameters(cleanB, boostLevel, out shB, out mdB);
                }
                Parallel.For(0, outW * outH, i => {
                    float rv = cleanR[i], gv = cleanG[i], bv = cleanB[i];
                    ApplyAllLayersAndActive(ref rv, ref gv, ref bv, true, autoStretch, shR, mdR, shG, mdG, shB, mdB);
                    rOut[i] = rv; gOut[i] = gv; bOut[i] = bv;
                });
            }
            else
            {
                float[] cleanR = data.Clean(0);
                float sh = 0f, md = 0.5f;
                if (autoStretch && (ActiveAdjust == null || (!ActiveAdjust.UseManualHist && !ActiveAdjust.Layers.Exists(l => l.UseHist))))
                    ComputeStfParameters(cleanR, boostLevel, out sh, out md);
                Parallel.For(0, outW * outH, i => {
                    float v = cleanR[i], dg = 0f, db = 0f;
                    ApplyAllLayersAndActive(ref v, ref dg, ref db, false, autoStretch, sh, md, 0f, 0.5f, 0f, 0.5f);
                    rOut[i] = v;
                });
            }

            Parallel.For(0, outW * outH, i => { rOut[i] = ApplyView(rOut[i]); if (color) { gOut[i] = ApplyView(gOut[i]); bOut[i] = ApplyView(bOut[i]); } });
            var processedPlanes = new FitsPlaneData { Width = outW, Height = outH, FullWidth = outW, FullHeight = outH, IsColor = color, R = rOut, G = gOut, B = bOut };
            SavePlanesToTiff16(filePath, processedPlanes, false);
        }

        public static void SavePlanesToTiff16(string filePath, FitsPlaneData data, bool applyStf)
        {
            int w = data.Width, h = data.Height;
            bool color = data.IsColor && data.G != null && data.B != null;
            int spp = color ? 3 : 1;
            float shR = 0f, mdR = 0.5f, shG = 0f, mdG = 0.5f, shB = 0f, mdB = 0.5f;
            if (applyStf) {
                ComputeStfParameters(data.R, 0, out shR, out mdR);
                if (color) { ComputeStfParameters(data.G, 0, out shG, out mdG); ComputeStfParameters(data.B, 0, out shB, out mdB); }
            }
            int stripBytes = w * h * spp * 2;
            int ifdOffset = 8 + stripBytes;
            int numEntries = color ? 11 : 10;
            int extraOffset = ifdOffset + 2 + (numEntries * 12) + 4;

            using (var fs = new FileStream(filePath, FileMode.Create, FileAccess.Write, FileShare.None, 262144))
            using (var bw = new BinaryWriter(fs)) {
                bw.Write((ushort)0x4949); bw.Write((ushort)42); bw.Write((uint)8);
                byte[] imgBytes = new byte[stripBytes];
                Parallel.For(0, h, y => {
                    int row = y * w;
                    for (int x = 0; x < w; x++) {
                        int idx = row + x;
                        float rv = applyStf ? ApplyMtfWindow(data.R[idx], shR, mdR, 1f) : Clamp01(data.R[idx]);
                        ushort ur = (ushort)Math.Round(rv * 65535f);
                        if (!color) {
                            int p = idx * 2; imgBytes[p] = (byte)(ur & 0xFF); imgBytes[p + 1] = (byte)(ur >> 8);
                        } else {
                            float gv = applyStf ? ApplyMtfWindow(data.G[idx], shG, mdG, 1f) : Clamp01(data.G[idx]);
                            float bv = applyStf ? ApplyMtfWindow(data.B[idx], shB, mdB, 1f) : Clamp01(data.B[idx]);
                            ushort ug = (ushort)Math.Round(gv * 65535f), ub = (ushort)Math.Round(bv * 65535f);
                            int p = idx * 6;
                            imgBytes[p] = (byte)(ur & 0xFF); imgBytes[p + 1] = (byte)(ur >> 8);
                            imgBytes[p + 2] = (byte)(ug & 0xFF); imgBytes[p + 3] = (byte)(ug >> 8);
                            imgBytes[p + 4] = (byte)(ub & 0xFF); imgBytes[p + 5] = (byte)(ub >> 8);
                        }
                    }
                });
                bw.Write(imgBytes);
                bw.Write((ushort)numEntries);
                Action<ushort, ushort, uint, uint> tag = (id, typ, cnt, val) => { bw.Write(id); bw.Write(typ); bw.Write(cnt); bw.Write(val); };
                tag(256, 4, 1, (uint)w);
                tag(257, 4, 1, (uint)h);
                tag(258, 3, (uint)spp, color ? (uint)extraOffset : 16u);
                tag(259, 3, 1, 1);
                tag(262, 3, 1, color ? 2u : 1u);
                tag(273, 4, 1, 8);
                tag(277, 3, 1, (uint)spp);
                tag(278, 4, 1, (uint)h);
                tag(279, 4, 1, (uint)stripBytes);
                tag(284, 3, 1, 1);
                if (color) tag(339, 3, 3, (uint)(extraOffset + 6));
                bw.Write((uint)0);
                if (color) { bw.Write((ushort)16); bw.Write((ushort)16); bw.Write((ushort)16); bw.Write((ushort)1); bw.Write((ushort)1); bw.Write((ushort)1); }
            }
        }

        public static FitsPlaneData LoadTiff16Planes(string filePath, int w, int h, bool color)
        {
            byte[] all = File.ReadAllBytes(filePath);
            int spp = color ? 3 : 1;
            int expectedBytes = w * h * spp * 2;
            // Read strip offset from IFD or locate pixel data
            int offset = 8;
            int ifdPos = BitConverter.ToInt32(all, 4);
            if (ifdPos > 0 && ifdPos + 2 < all.Length) {
                int entries = BitConverter.ToUInt16(all, ifdPos);
                for (int i = 0; i < entries; i++) {
                    int ep = ifdPos + 2 + i * 12;
                    if (ep + 12 <= all.Length && BitConverter.ToUInt16(all, ep) == 273) {
                        int val = BitConverter.ToInt32(all, ep + 8);
                        if (val >= 8 && val + expectedBytes <= all.Length) offset = val;
                    }
                }
            }
            int len = w * h;
            float[] r = new float[len], g = color ? new float[len] : null, b = color ? new float[len] : null;
            Parallel.For(0, len, i => {
                if (!color) { int p = offset + i * 2; if (p + 1 < all.Length) r[i] = BitConverter.ToUInt16(all, p) / 65535f; }
                else { int p = offset + i * 6; if (p + 5 < all.Length) { r[i] = BitConverter.ToUInt16(all, p) / 65535f; g[i] = BitConverter.ToUInt16(all, p + 2) / 65535f; b[i] = BitConverter.ToUInt16(all, p + 4) / 65535f; } }
            });
            return new FitsPlaneData { Width = w, Height = h, FullWidth = w, FullHeight = h, IsColor = color, R = r, G = g, B = b, FileName = Path.GetFileName(filePath) };
        }

        public static void ClearStarCache() { CachedStarSourceKey = ""; CachedStarless = null; CachedStarsOnly = null; StarlessPreview = false; }

        public static FitsPlaneData RecombineStarlessAndStars(FitsPlaneData src, float autoShR, float autoMdR, float autoShG, float autoMdG, float autoShB, float autoMdB, bool autoStretch)
        {
            if (CachedStarless == null || CachedStarsOnly == null || CachedStarless.Width != src.Width || CachedStarless.Height != src.Height)
                return src;
            int len = src.Width * src.Height;
            bool color = src.IsColor;
            if (autoStretch && (ActiveAdjust == null || (!ActiveAdjust.UseManualHist && !ActiveAdjust.Layers.Exists(l => l.UseHist))))
            {
                ComputeStfParameters(CachedStarless.R, CurrentBoost, out autoShR, out autoMdR);
                if (color) { ComputeStfParameters(CachedStarless.G, CurrentBoost, out autoShG, out autoMdG); ComputeStfParameters(CachedStarless.B, CurrentBoost, out autoShB, out autoMdB); }
                else { autoShG = autoShB = autoShR; autoMdG = autoMdB = autoMdR; }
            }
            float[] outR = new float[len];
            float[] outG = color ? new float[len] : null;
            float[] outB = color ? new float[len] : null;
            float blend = Math.Max(0f, Math.Min(1.5f, StarBlendAmount));
            float sSat = StarSaturation;

            Parallel.For(0, len, i => {
                float nr = CachedStarless.R[i], ng = color ? CachedStarless.G[i] : 0f, nb = color ? CachedStarless.B[i] : 0f;
                ApplyAllLayersAndActive(ref nr, ref ng, ref nb, color, autoStretch, autoShR, autoMdR, autoShG, autoMdG, autoShB, autoMdB);

                if (blend > 0.002f) {
                    float starMid = Math.Max(0.0005f, Math.Min(0.45f, LastAutoMidtone * 1.6f));
                    float sr = ApplyMtfWindow(CachedStarsOnly.R[i], 0f, starMid, 1f);
                    float sg = color ? ApplyMtfWindow(CachedStarsOnly.G[i], 0f, starMid, 1f) : sr;
                    float sb = color ? ApplyMtfWindow(CachedStarsOnly.B[i], 0f, starMid, 1f) : sr;
                    if (color && Math.Abs(sSat - 1f) > 0.005f) {
                        float lum = 0.2126f * sr + 0.7152f * sg + 0.0722f * sb;
                        sr = Clamp01(lum + (sr - lum) * sSat);
                        sg = Clamp01(lum + (sg - lum) * sSat);
                        sb = Clamp01(lum + (sb - lum) * sSat);
                    }
                    sr = Clamp01(sr * blend); sg = Clamp01(sg * blend); sb = Clamp01(sb * blend);
                    nr = 1f - (1f - nr) * (1f - sr);
                    if (color) { ng = 1f - (1f - ng) * (1f - sg); nb = 1f - (1f - nb) * (1f - sb); }
                }
                outR[i] = Clamp01(nr);
                if (color) { outG[i] = Clamp01(ng); outB[i] = Clamp01(nb); }
            });

            return new FitsPlaneData {
                Width = src.Width, Height = src.Height, FullWidth = src.FullWidth, FullHeight = src.FullHeight,
                IsColor = color, BayerPattern = src.BayerPattern, Filter = src.Filter,
                ObjectName = src.ObjectName, ExposureSec = src.ExposureSec,
                R = outR, G = outG, B = outB,
                FileName = src.FileName + (blend <= 0.002f ? " [StarNet Starless]" : string.Format(" [Stars:{0:0}%]", blend * 100f))
            };
        }

        public static ImageAdjustParams ActiveAdjust = new ImageAdjustParams();
        public static float LastAutoShadow = 0f, LastAutoShadowR = 0f, LastAutoShadowG = 0f, LastAutoShadowB = 0f;
        public static float LastAutoMidtone = 0.25f, LastAutoMidtoneR = 0.25f, LastAutoMidtoneG = 0.25f, LastAutoMidtoneB = 0.25f;

        public static string ApplyBuiltInBackgroundExtraction(FitsPlaneData data, float smoothing, bool divide = false)
        {
            if (data == null || data.R == null) return "No image data.";
            ExtractChannelGradient(data.R, data.Width, data.Height, smoothing, divide);
            if (data.IsColor && data.G != null && data.B != null)
            {
                ExtractChannelGradient(data.G, data.Width, data.Height, smoothing, divide);
                ExtractChannelGradient(data.B, data.Width, data.Height, smoothing, divide);
            }
            data.Touch();
            return "Gradient removed. Stars and nebula were left out of the sky model.";
        }

        // Fits one smooth surface to the empty sky. Stars and nebula are rejected step by step, and because the
        // surface is a low-order polynomial it cannot leave blotches, seams or dark halos around the target.
        private static void ExtractChannelGradient(float[] ch, int w, int h, float smoothing, bool divide)
        {
            int degree = smoothing < 0.25f ? 4 : (smoothing < 0.6f ? 3 : 2);
            const int G = 32;
            var px = new List<double>(); var py = new List<double>(); var pv = new List<double>();
            for (int gy = 0; gy < G; gy++)
                for (int gx = 0; gx < G; gx++)
                {
                    int x0 = gx * w / G, x1 = (gx + 1) * w / G, y0 = gy * h / G, y1 = (gy + 1) * h / G;
                    int step = Math.Max(1, (int)Math.Sqrt((x1 - x0) * (double)(y1 - y0) / 1500.0));
                    var s = new List<float>();
                    for (int y = y0; y < y1; y += step) for (int x = x0; x < x1; x += step) { float v = ch[y * w + x]; if (v > 0f && v < 0.95f) s.Add(v); }
                    if (s.Count < 30) continue;
                    s.Sort();
                    int hi = s.Count;
                    for (int it = 0; it < 4; it++)
                    {
                        float m = s[hi / 2], sg = (m - s[(int)(hi * 0.16)]) + 1e-7f;
                        int k = hi; while (k > 10 && s[k - 1] > m + 2.5f * sg) k--;
                        if (k == hi) break; hi = k;
                    }
                    px.Add((x0 + x1 - 1.0) / (w - 1) - 1.0); py.Add((y0 + y1 - 1.0) / (h - 1) - 1.0); pv.Add(s[hi / 2]);
                }
            int terms = (degree + 1) * (degree + 2) / 2;
            if (pv.Count < terms * 3) return;

            var use = new bool[pv.Count]; for (int i = 0; i < use.Length; i++) use[i] = true;
            double[] c = null;
            for (int it = 0; it < 12; it++)
            {
                int d = Math.Min(degree, 1 + it / 3);
                var fit = FitSurface(px, py, pv, use, d);
                if (fit == null) break;
                c = fit;
                var res = new double[pv.Count]; var used = new List<double>();
                for (int i = 0; i < res.Length; i++) { res[i] = pv[i] - EvalSurface(c, d, px[i], py[i]); if (use[i]) used.Add(res[i]); }
                used.Sort(); double med = used[used.Count / 2];
                var dev = used.ConvertAll(q => Math.Abs(q - med)); dev.Sort();
                double sig = Math.Max(1e-6, dev[dev.Count / 2] * 1.4826);
                int n = 0; var next = new bool[use.Length];
                for (int i = 0; i < res.Length; i++) { next[i] = res[i] - med < 2.0 * sig && res[i] - med > -3.5 * sig; if (next[i]) n++; }
                if (n < Math.Max(terms * 2, pv.Count / 5)) { if (d < degree) continue; break; }
                use = next;
            }
            if (c == null) return;
            int deg = degree; while ((deg + 1) * (deg + 2) / 2 != c.Length) deg--;
            double mean = 0; int cnt = 0;
            for (int i = 0; i < use.Length; i++) if (use[i]) { mean += EvalSurface(c, deg, px[i], py[i]); cnt++; }
            mean /= Math.Max(1, cnt);

            Parallel.For(0, h, y =>
            {
                double v = 2.0 * y / (h - 1) - 1.0;
                for (int x = 0; x < w; x++)
                {
                    double bg = EvalSurface(c, deg, 2.0 * x / (w - 1) - 1.0, v);
                    int i = y * w + x;
                    ch[i] = Clamp01((float)(divide ? ch[i] * mean / Math.Max(bg, mean * 0.05) : ch[i] - bg + mean));
                }
            });
        }

        private static double EvalSurface(double[] c, int d, double x, double y)
        {
            double s = 0, xp = 1; int k = 0;
            for (int i = 0; i <= d; i++) { double yp = 1; for (int j = 0; j <= d - i; j++) { s += c[k++] * xp * yp; yp *= y; } xp *= x; }
            return s;
        }

        private static double[] FitSurface(List<double> px, List<double> py, List<double> pv, bool[] use, int d)
        {
            int n = (d + 1) * (d + 2) / 2;
            var A = new double[n, n + 1]; var t = new double[n];
            for (int q = 0; q < pv.Count; q++)
            {
                if (!use[q]) continue;
                int k = 0; double xp = 1;
                for (int i = 0; i <= d; i++) { double yp = 1; for (int j = 0; j <= d - i; j++) { t[k++] = xp * yp; yp *= py[q]; } xp *= px[q]; }
                for (int i = 0; i < n; i++) { for (int j = 0; j < n; j++) A[i, j] += t[i] * t[j]; A[i, n] += t[i] * pv[q]; }
            }
            for (int i = 0; i < n; i++)
            {
                int piv = i; for (int r = i + 1; r < n; r++) if (Math.Abs(A[r, i]) > Math.Abs(A[piv, i])) piv = r;
                if (Math.Abs(A[piv, i]) < 1e-12) return null;
                if (piv != i) for (int j = i; j <= n; j++) { double tmp = A[i, j]; A[i, j] = A[piv, j]; A[piv, j] = tmp; }
                for (int r = 0; r < n; r++) if (r != i) { double f = A[r, i] / A[i, i]; if (f != 0) for (int j = i; j <= n; j++) A[r, j] -= f * A[i, j]; }
            }
            var c = new double[n]; for (int i = 0; i < n; i++) c[i] = A[i, n] / A[i, i];
            return c;
        }

        public static string ApplyPhotometricColorCalibration(FitsPlaneData data, int sensorProfile, bool neutralizeBg)
        {
            if (data == null || !data.IsColor || data.R == null || data.G == null || data.B == null)
                return "SPCC requires an RGB / OSC color image.";

            int w = data.Width, h = data.Height, len = w * h;
            float medR = ComputeChannelMedian(data.R), medG = ComputeChannelMedian(data.G), medB = ComputeChannelMedian(data.B);

            // Detect unsaturated stars in green channel for aperture photometry
            int stride = Math.Max(1, len / 25000);
            var samp = new List<float>(len / stride + 1);
            for (int i = 0; i < len; i += stride) if (data.G[i] > 0f && data.G[i] < 0.95f) samp.Add(data.G[i]);
            samp.Sort();
            float gMed = samp.Count > 0 ? samp[samp.Count / 2] : medG;
            var devs = new List<float>(samp.Count);
            for (int i = 0; i < samp.Count; i++) devs.Add(Math.Abs(samp[i] - gMed));
            devs.Sort();
            float sigma = devs.Count > 0 ? devs[devs.Count / 2] * 1.4826f : 0.001f;
            float thresh = gMed + Math.Max(6.0f * sigma, 0.005f);

            var ratiosR = new List<float>();
            var ratiosB = new List<float>();
            object gate = new object();
            Parallel.For(8, h - 8, y => {
                int row = y * w;
                for (int x = 8; x < w - 8; x++) {
                    float c = data.G[row + x];
                    if (c < thresh || c > 0.80f) continue;
                    bool isPeak = true;
                    for (int dy = -3; dy <= 3 && isPeak; dy++)
                        for (int dx = -3; dx <= 3; dx++) {
                            if (dx == 0 && dy == 0) continue;
                            float q = data.G[(y + dy) * w + x + dx];
                            if (q > c || (q == c && (dy < 0 || (dy == 0 && dx < 0)))) { isPeak = false; break; }
                        }
                    if (!isPeak || data.R[row + x] > 0.85f || data.B[row + x] > 0.85f) continue;
                    // A hot pixel has dark neighbors, a star does not
                    if (0.25f * (data.G[row + x - 1] + data.G[row + x + 1] + data.G[row - w + x] + data.G[row + w + x]) - gMed < 0.2f * (c - gMed)) continue;

                    // Sky level measured in a ring right around the star, so nebula and gradients do not tint the result
                    var kr = new List<float>(); var kg = new List<float>(); var kb = new List<float>();
                    for (int dy = -8; dy <= 8; dy++) for (int dx = -8; dx <= 8; dx++) {
                        int d2 = dx * dx + dy * dy; if (d2 < 42 || d2 > 64) continue;
                        int idx = (y + dy) * w + x + dx; kr.Add(data.R[idx]); kg.Add(data.G[idx]); kb.Add(data.B[idx]);
                    }
                    kr.Sort(); kg.Sort(); kb.Sort();
                    float br = kr[kr.Count / 2], bg = kg[kg.Count / 2], bb = kb[kb.Count / 2], sumR = 0f, sumG = 0f, sumB = 0f;
                    for (int dy = -4; dy <= 4; dy++) for (int dx = -4; dx <= 4; dx++) {
                        if (dx * dx + dy * dy > 18) continue;
                        int idx = (y + dy) * w + x + dx; sumR += data.R[idx] - br; sumG += data.G[idx] - bg; sumB += data.B[idx] - bb;
                    }
                    float need = 12f * sigma;
                    if (sumR > need && sumG > need && sumB > need) lock (gate) { ratiosR.Add(sumG / sumR); ratiosB.Add(sumG / sumB); }
                }
            });

            float kR = 1.0f, kG = 1.0f, kB = 1.0f;
            if (ratiosR.Count >= 5) {
                ratiosR.Sort(); ratiosB.Sort();
                kR = Math.Max(0.4f, Math.Min(2.5f, ratiosR[ratiosR.Count / 2]));
                kB = Math.Max(0.4f, Math.Min(2.5f, ratiosB[ratiosB.Count / 2]));
            }
            // Sensor white-reference trim: 0=Broadband OSC/G2V, 1=Dual-Band Ha/OIII, 2=Warm/Galaxies
            if (sensorProfile == 1) { kR *= 0.92f; kB *= 1.08f; }
            else if (sensorProfile == 2) { kR *= 1.06f; kB *= 0.95f; }

            // Keep a small pedestal, so faint noise below the sky level is not cut off to solid black
            float targetBg = neutralizeBg ? Math.Max(Math.Min(medR, Math.Min(medG, medB)), 6f * sigma * Math.Max(kR, Math.Max(1f, kB))) : 0f;
            Parallel.For(0, len, i => {
                float r = neutralizeBg ? ((data.R[i] - medR) * kR + targetBg) : (data.R[i] * kR);
                float g = neutralizeBg ? ((data.G[i] - medG) * kG + targetBg) : (data.G[i] * kG);
                float b = neutralizeBg ? ((data.B[i] - medB) * kB + targetBg) : (data.B[i] * kB);
                data.R[i] = Clamp01(r); data.G[i] = Clamp01(g); data.B[i] = Clamp01(b);
            });

            data.Touch();
            if (ratiosR.Count < 5) return "Only " + ratiosR.Count + " usable stars, so the star colors were left as they are.";
            return string.Format("Calibrated on {0} stars | R x{1:0.000}  G x1.000  B x{2:0.000}", ratiosR.Count, kR, kB);
        }

        private static float ComputeChannelMedian(float[] ch)
        {
            int stride = Math.Max(1, ch.Length / 25000);
            var list = new List<float>(ch.Length / stride + 1);
            for (int i = 0; i < ch.Length; i += stride) if (ch[i] > 0f && ch[i] < 0.99f) list.Add(ch[i]);
            if (list.Count == 0) return 0f;
            list.Sort();
            return list[list.Count / 2];
        }

        public static void ApplyHubblePalettePixel(ref float r, ref float g, ref float b, int mode, float goldShift, float oiiiBoost, float amount)
        {
            if (amount <= 0.001f) return;
            float origR = r, origG = g, origB = b;
            float ha = r;
            float oiii = Clamp01((0.65f * b + 0.35f * g) * oiiiBoost);
            float sii = Clamp01(0.82f * r + 0.18f * g);

            float outR = origR, outG = origG, outB = origB;
            if (mode == 0) // Classic SHO with Ha -> Gold shift
            {
                outR = Clamp01(sii * (1f - 0.35f * goldShift) + ha * (0.45f * goldShift));
                outG = Clamp01(ha * (1f - 0.35f * goldShift) + oiii * (0.20f * goldShift));
                outB = oiii;
            }
            else if (mode == 1) // Foraxx Dynamic SHO
            {
                float wO = oiii <= 0f ? 0f : (float)Math.Pow(oiii, 1f - oiii);
                float ho = ha * oiii, wH = ho <= 0f ? 0f : (float)Math.Pow(ho, 1f - ho);
                outR = Clamp01(wO * sii + (1f - wO) * ha);
                outG = Clamp01(wH * ha + (1f - wH) * oiii);
                outB = oiii;
            }
            else if (mode == 2) // Bicolor HOO
            {
                outR = ha;
                outG = Clamp01(0.85f * oiii + 0.15f * ha);
                outB = oiii;
            }
            else // HSO
            {
                outR = ha;
                outG = sii;
                outB = oiii;
            }

            r = Clamp01(origR * (1f - amount) + outR * amount);
            g = Clamp01(origG * (1f - amount) + outG * amount);
            b = Clamp01(origB * (1f - amount) + outB * amount);
        }

        public static void ApplyScnrPixel(ref float r, ref float g, ref float b, int colorIdx, int method, float amount)
        {
            if (amount <= 0.001f) return;
            float target = (colorIdx == 0) ? r : (colorIdx == 1 ? g : b);
            float o1 = (colorIdx == 0) ? g : r;
            float o2 = (colorIdx == 2) ? g : b;
            float res;
            if (method == 2) { float mk = Math.Min(1f, o1 + o2); res = target * (1f - amount) * (1f - mk) + mk * target; }
            else { float m = method == 1 ? Math.Max(o1, o2) : 0.5f * (o1 + o2); res = target * (1f - amount) + Math.Min(target, m) * amount; }
            float lum0 = 0.2126f * r + 0.7152f * g + 0.0722f * b;
            if (colorIdx == 0) r = res; else if (colorIdx == 1) g = res; else b = res;
            // Keep the brightness of the pixel, so removing a color cast does not darken the nebula
            float lum1 = 0.2126f * r + 0.7152f * g + 0.0722f * b, mx = Math.Max(r, Math.Max(g, b));
            if (lum1 > 1e-5f && mx > 1e-5f) { float k = Math.Min(lum0 / lum1, 1f / mx); if (k > 1f) { r *= k; g *= k; b *= k; } }
        }

        public static void ApplyAllLayersAndActive(ref float rv, ref float gv, ref float bv, bool isColor, bool autoStretch, float shR, float mdR, float shG, float mdG, float shB, float mdB)
        {
            var adj = ActiveAdjust;
            bool hasLayers = adj != null && adj.Layers.Count > 0;
            bool hasManualHist = adj != null && adj.UseManualHist;
            bool anyHistLayer = false;
            if (hasLayers) { for (int i = 0; i < adj.Layers.Count; i++) if (adj.Layers[i].UseHist) { anyHistLayer = true; break; } }

            if (!anyHistLayer && !hasManualHist && autoStretch)
            {
                rv = ApplyMtfWindow(rv, shR, mdR, 1f);
                if (isColor) { gv = ApplyMtfWindow(gv, shG, mdG, 1f); bv = ApplyMtfWindow(bv, shB, mdB, 1f); }
            }

            ApplyLayers(ref rv, ref gv, ref bv, isColor);

            rv = ApplyToneAndCurves(rv, 0f, 0.5f, 1f, 1);
            if (isColor) {
                gv = ApplyToneAndCurves(gv, 0f, 0.5f, 1f, 2);
                bv = ApplyToneAndCurves(bv, 0f, 0.5f, 1f, 3);
                if (adj != null && adj.HasSatChange) ApplySaturation(ref rv, ref gv, ref bv, adj.EvalHueSat(rv, gv, bv));
                if (adj != null && adj.HasHubble) ApplyHubblePalettePixel(ref rv, ref gv, ref bv, adj.HubbleMode, adj.HubbleGoldShift, adj.HubbleOiiiBoost, adj.HubbleAmount);
                if (adj != null && adj.HasScnr) ApplyScnrPixel(ref rv, ref gv, ref bv, adj.ScnrColor, adj.ScnrMethod, adj.ScnrAmount);
            }
        }

        // Black point and brightness of the live preview. Applied last, after every other tool.
        public static float ApplyView(float v)
        {
            var adj = ActiveAdjust;
            if (adj == null) return v;
            if (adj.ViewBlack > 0f) v = v <= adj.ViewBlack ? 0f : (v - adj.ViewBlack) / (1f - adj.ViewBlack);
            if (adj.ViewBright != 0f) v = ApplyMtfWindow(v, 0f, 0.5f - 0.42f * adj.ViewBright, 1f);
            return Clamp01(v);
        }

        // Saturation that leaves the dark sky alone (less color noise) and never clips a channel (no hue shifts)
        public static void ApplySaturation(ref float r, ref float g, ref float b, float s)
        {
            float lum = 0.2126f * r + 0.7152f * g + 0.0722f * b;
            if (s > 1f)
            {
                float t = Math.Max(0f, Math.Min(1f, (lum - 0.08f) / 0.25f));
                s = 1f + (s - 1f) * (0.25f + 0.75f * t * t * (3f - 2f * t));
                float mx = Math.Max(r, Math.Max(g, b)) - lum, mn = lum - Math.Min(r, Math.Min(g, b));
                if (mx > 1e-6f) s = Math.Min(s, Math.Max(1f, (1f - lum) / mx));
                if (mn > 1e-6f) s = Math.Min(s, Math.Max(1f, lum / mn));
            }
            r = Clamp01(lum + (r - lum) * s); g = Clamp01(lum + (g - lum) * s); b = Clamp01(lum + (b - lum) * s);
        }

        public static void ApplyLayers(ref float rv, ref float gv, ref float bv, bool isColor)
        {
            var adj = ActiveAdjust;
            if (adj != null)
            {
                for (int li = 0; li < adj.Layers.Count; li++)
                {
                    var L = adj.Layers[li]; if (L.IsInvertLayer) { rv = 1f - rv; if (isColor) { gv = 1f - gv; bv = 1f - bv; } continue; }
                    if (L.UseHist) {
                        rv = ApplyMtfWindow(ApplyMtfWindow(rv, L.Shadow[1], L.Midtone[1], L.Highlight[1]), L.Shadow[0], L.Midtone[0], L.Highlight[0]);
                        if (isColor) {
                            gv = ApplyMtfWindow(ApplyMtfWindow(gv, L.Shadow[2], L.Midtone[2], L.Highlight[2]), L.Shadow[0], L.Midtone[0], L.Highlight[0]);
                            bv = ApplyMtfWindow(ApplyMtfWindow(bv, L.Shadow[3], L.Midtone[3], L.Highlight[3]), L.Shadow[0], L.Midtone[0], L.Highlight[0]);
                        }
                    }
                    if (L.HasCurve) {
                        rv = ImageAdjustParams.Lookup(L.LutR, ImageAdjustParams.Lookup(L.LutK, rv));
                        if (isColor) {
                            gv = ImageAdjustParams.Lookup(L.LutG, ImageAdjustParams.Lookup(L.LutK, gv));
                            bv = ImageAdjustParams.Lookup(L.LutB, ImageAdjustParams.Lookup(L.LutK, bv));
                        }
                    }
                    if (isColor && L.HasSat) {
                        float mx = Math.Max(rv, Math.Max(gv, bv)), mn = Math.Min(rv, Math.Min(gv, bv)), d = mx - mn;
                        float s = L.GlobalSat;
                        if (d >= 1e-5f) { float h = (mx == rv) ? ((gv - bv) / d + (gv < bv ? 6f : 0f)) : (mx == gv) ? ((bv - rv) / d + 2f) : ((rv - gv) / d + 4f); int i0 = ((int)Math.Floor(h)) % 6; float f = h - (float)Math.Floor(h); s *= (L.HueSatGain[i0] * (1f - f) + L.HueSatGain[i0 + 1] * f); }
                        ApplySaturation(ref rv, ref gv, ref bv, s);
                    }
                    if (isColor && L.HasHubble) ApplyHubblePalettePixel(ref rv, ref gv, ref bv, L.HubbleMode, L.HubbleGoldShift, L.HubbleOiiiBoost, L.HubbleAmount); if (isColor && L.HasScnr) ApplyScnrPixel(ref rv, ref gv, ref bv, L.ScnrColor, L.ScnrMethod, L.ScnrAmount);
                }
            }
        }

        public static float ApplyMtfWindow(float v, float sh, float mid, float hi)
        {
            if (hi <= sh + 1e-5f) hi = sh + 1e-5f;
            float x = (v - sh) / (hi - sh);
            if (x <= 0f) return 0f; if (x >= 1f) return 1f;
            float m = Math.Max(0.0001f, Math.Min(0.9999f, mid));
            float denom = ((2f * m - 1f) * x) - m;
            return Math.Abs(denom) > 1e-7f ? Clamp01(((m - 1f) * x) / denom) : x;
        }

        public static float ApplyToneAndCurves(float v, float sh, float mid, float hi, int ch = 0)
        {
            var adj = ActiveAdjust;
            if (adj != null && adj.UseManualHist)
            {
                if (ch >= 1 && ch <= 3) v = ApplyMtfWindow(v, adj.Shadow[ch], adj.Midtone[ch], adj.Highlight[ch]);
                v = ApplyMtfWindow(v, adj.Shadow[0], adj.Midtone[0], adj.Highlight[0]);
            }
            else v = ApplyMtfWindow(v, sh, mid, hi);

            if (adj != null && adj.HasCustomCurve)
            {
                v = ImageAdjustParams.Lookup(adj.CurveLutK, v);
                if (ch == 1) v = ImageAdjustParams.Lookup(adj.CurveLutR, v);
                else if (ch == 2) v = ImageAdjustParams.Lookup(adj.CurveLutG, v);
                else if (ch == 3) v = ImageAdjustParams.Lookup(adj.CurveLutB, v);
            }
            return Clamp01(v);
        }
        public class RenderResult
        {
            public Bitmap Image { get; set; }
            public string Summary { get; set; }
        }


        public static FitsPlaneData LoadFitsPlanes(string filePath)
        {
            if (XisfImageLoader.IsXisf(filePath)) return XisfImageLoader.LoadXisfPlanes(filePath);
            using (var fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            {
                int width = 0, height = 0, naxis = 0, naxis3 = 1, bitpix = 16;
                double bzero = 0.0, bscale = 1.0;
                string bayerPat = "", filterName = "", objName = "";
                double expSec = 0;

                byte[] card = new byte[80];
                long bytesReadTotal = 0;
                bool endFound = false;

                while (!endFound)
                {
                    int read = fs.Read(card, 0, 80);
                    if (read < 80) break;
                    bytesReadTotal += 80;
                    string line = Encoding.ASCII.GetString(card);
                    string key = line.Substring(0, 8).Trim();
                    if (key == "END")
                    {
                        endFound = true;
                    }
                    else if (line.Length > 10 && line[8] == '=')
                    {
                        string valPart = line.Substring(10);
                        int slashIdx = valPart.IndexOf('/');
                        if (slashIdx >= 0 && !valPart.TrimStart().StartsWith("'"))
                            valPart = valPart.Substring(0, slashIdx);
                        valPart = valPart.Trim();

                        if (key == "NAXIS") int.TryParse(valPart, out naxis);
                        else if (key == "NAXIS1") int.TryParse(valPart, out width);
                        else if (key == "NAXIS2") int.TryParse(valPart, out height);
                        else if (key == "NAXIS3") int.TryParse(valPart, out naxis3);
                        else if (key == "BITPIX") int.TryParse(valPart, out bitpix);
                        else if (key == "BZERO") double.TryParse(valPart, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out bzero);
                        else if (key == "BSCALE") double.TryParse(valPart, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out bscale);
                        else if (key == "BAYERPAT") bayerPat = ExtractFitsString(line);
                        else if (key == "FILTER" || key == "FILTER1") { if (string.IsNullOrEmpty(filterName)) filterName = ExtractFitsString(line); }
                        else if (key == "OBJECT" || key == "OBJNAME" || key == "TARGET") { if (string.IsNullOrEmpty(objName)) objName = ExtractFitsString(line); }
                        else if (key == "EXPTIME" || key == "EXPOSURE") double.TryParse(valPart, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out expSec);
                    }
                }

                long remainder = bytesReadTotal % 2880;
                if (remainder != 0)
                    fs.Seek(2880 - remainder, SeekOrigin.Current);

                if (width <= 0 || height <= 0)
                    throw new Exception("Invalid FITS dimensions.");

                int bytesPerSample = Math.Abs(bitpix) / 8;
                int planes = (naxis >= 3 && naxis3 == 3) ? 3 : 1;
                long totalSamples = (long)width * height * planes;
                long dataBytesLen = totalSamples * bytesPerSample;

                if (fs.Length - fs.Position < dataBytesLen)
                    throw new Exception("FITS file data incomplete.");

                byte[] raw = new byte[dataBytesLen];
                int offset = 0;
                while (offset < raw.Length)
                {
                    int r = fs.Read(raw, offset, raw.Length - offset);
                    if (r <= 0) break;
                    offset += r;
                }

                bool scrambled = FitsIntegrity.HasShiftedData(raw, 0, raw.Length);

                int outW = width;
                int outH = height;
                int totalPixels = outW * outH;

                bool isColor = (planes == 3) || !string.IsNullOrWhiteSpace(bayerPat);
                string pat = (bayerPat ?? "").Trim().ToUpperInvariant();

                float[] rBuf = new float[totalPixels];
                float[] gBuf = isColor ? new float[totalPixels] : null;
                float[] bBuf = isColor ? new float[totalPixels] : null;

                if (planes == 3)
                {
                    Parallel.For(0, outH, y =>
                    {
                        int rowOff = y * outW;
                        for (int x = 0; x < outW; x++)
                        {
                            int idx = rowOff + x;
                            rBuf[idx] = ReadPixelNormalized(raw, idx, bitpix, bzero, bscale);
                            gBuf[idx] = ReadPixelNormalized(raw, totalPixels + idx, bitpix, bzero, bscale);
                            bBuf[idx] = ReadPixelNormalized(raw, (totalPixels * 2) + idx, bitpix, bzero, bscale);
                        }
                    });
                }
                else if (!string.IsNullOrWhiteSpace(pat) && pat.Length >= 4)
                {
                    float[] cfa = new float[totalPixels];
                    Parallel.For(0, totalPixels, i =>
                    {
                        cfa[i] = ReadPixelNormalized(raw, i, bitpix, bzero, bscale);
                    });
                    DebayerFromFloatBuffer(cfa, outW, outH, pat, rBuf, gBuf, bBuf);
                }
                else
                {
                    Parallel.For(0, totalPixels, i =>
                    {
                        rBuf[i] = ReadPixelNormalized(raw, i, bitpix, bzero, bscale);
                    });
                }

                return new FitsPlaneData
                {
                    Width = outW,
                    Height = outH,
                    FullWidth = width,
                    FullHeight = height,
                    IsColor = isColor,
                    BayerPattern = pat,
                    Filter = filterName,
                    ObjectName = objName,
                    ExposureSec = expSec,
                    R = rBuf,
                    G = gBuf,
                    B = bBuf,
                    IsScrambled = scrambled,
                    FileName = Path.GetFileName(filePath)
                };
            }
        }
        public static int CurrentBoost = 0;

        public static RenderResult RenderPlanes(FitsPlaneData data, bool autoStretch, int boostLevel, string customPrefix)
        {
            int outW = data.Width, outH = data.Height;
            CurrentBoost = boostLevel;
            bool color = data.IsColor && data.G != null && data.B != null;
            bool auto = autoStretch && (ActiveAdjust == null || (!ActiveAdjust.UseManualHist && !ActiveAdjust.Layers.Exists(l => l.UseHist)));
            float[] cr = data.Clean(0), cg = color ? data.Clean(1) : null, cb = color ? data.Clean(2) : null;
            float shR = 0f, mdR = 0.5f, shG = 0f, mdG = 0.5f, shB = 0f, mdB = 0.5f;
            float aR, bR, aG, bG, aB, bB;
            ComputeStfParameters(cr, boostLevel, out aR, out bR); aG = aB = aR; bG = bB = bR;
            if (color) { ComputeStfParameters(cg, boostLevel, out aG, out bG); ComputeStfParameters(cb, boostLevel, out aB, out bB); }
            LastAutoShadow = aG; LastAutoMidtone = bG;
            LastAutoShadowR = aR; LastAutoMidtoneR = bR; LastAutoShadowG = aG; LastAutoMidtoneG = bG; LastAutoShadowB = aB; LastAutoMidtoneB = bB;
            if (auto) { shR = aR; mdR = bR; shG = aG; mdG = bG; shB = aB; mdB = bB; }

            FitsPlaneData recomb = null;
            if (StarlessPreview && CachedStarless != null) recomb = RecombineStarlessAndStars(data, shR, mdR, shG, mdG, shB, mdB, autoStretch);
            if (recomb == data) recomb = null;

            Bitmap bmp = new Bitmap(outW, outH, PixelFormat.Format24bppRgb);
            BitmapData bmpData = bmp.LockBits(new Rectangle(0, 0, outW, outH), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
            try
            {
                int stride = bmpData.Stride;
                IntPtr scan0 = bmpData.Scan0;
                Parallel.For(0, outH, () => new byte[stride], (y, st, line) =>
                {
                    int bo = y * outW;
                    for (int x = 0; x < outW; x++)
                    {
                        float rv, gv = 0f, bv = 0f;
                        if (recomb != null) { rv = recomb.R[bo + x]; if (color) { gv = recomb.G[bo + x]; bv = recomb.B[bo + x]; } }
                        else
                        {
                            rv = cr[bo + x]; if (color) { gv = cg[bo + x]; bv = cb[bo + x]; }
                            ApplyAllLayersAndActive(ref rv, ref gv, ref bv, color, autoStretch, shR, mdR, shG, mdG, shB, mdB);
                        }
                        rv = ApplyView(rv);
                        if (color) { gv = ApplyView(gv); bv = ApplyView(bv); } else { gv = rv; bv = rv; }
                        line[x * 3] = (byte)(bv * 255f + 0.5f);
                        line[x * 3 + 1] = (byte)(gv * 255f + 0.5f);
                        line[x * 3 + 2] = (byte)(rv * 255f + 0.5f);
                    }
                    Marshal.Copy(line, 0, new IntPtr(scan0.ToInt64() + (long)y * stride), outW * 3);
                    return line;
                }, line => { });
            }
            finally
            {
                bmp.UnlockBits(bmpData);
            }

            string modeStr = data.IsColor ? (string.IsNullOrWhiteSpace(data.BayerPattern) ? "RGB" : "OSC " + data.BayerPattern) : "Mono";
            string head = string.IsNullOrWhiteSpace(customPrefix) ? data.FileName : customPrefix;
            string dimStr = (data.Width < data.FullWidth || data.Height < data.FullHeight)
                ? string.Format("{0}x{1} (crop {2}x{3})", data.FullWidth, data.FullHeight, data.Width, data.Height)
                : string.Format("{0}x{1}", data.FullWidth, data.FullHeight);
            string info = string.Format("{0} | {1} | {2}", head, dimStr, modeStr);
            if (!string.IsNullOrWhiteSpace(data.Filter)) info += " | Filter: " + data.Filter;
            if (data.ExposureSec > 0) info += string.Format(" | {0}s", data.ExposureSec);
            info += CalibrationCache.LastCalibrationStatus;

            return new RenderResult { Image = bmp, Summary = info };
        }

        private static readonly object _singleGate = new object();
        private static string _singleKey;
        private static FitsPlaneData _singlePlanes;

        public static RenderResult RenderFile(string filePath, bool autoStretch, int boostLevel, string masterDarkPath, string masterFlatPath)
        {
            string ext = Path.GetExtension(filePath).ToLowerInvariant();
            if (ext == ".jpg" || ext == ".jpeg" || ext == ".png")
            {
                using (var fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                using (var temp = Image.FromStream(fs))
                {
                    return new RenderResult
                    {
                        Image = new Bitmap(temp),
                        Summary = string.Format("{0} ({1}x{2})", Path.GetFileName(filePath), temp.Width, temp.Height)
                    };
                }
            }

            string key = filePath + "|" + File.GetLastWriteTimeUtc(filePath).Ticks + "|" + masterDarkPath + "|" + masterFlatPath;
            FitsPlaneData planes;
            lock (_singleGate) { planes = _singleKey == key ? _singlePlanes : null; }
            if (planes == null)
            {
                planes = LoadFitsPlanes(filePath);
                CalibrationCache.ApplyCalibration(planes, masterDarkPath, masterFlatPath);
                lock (_singleGate) { _singleKey = key; _singlePlanes = planes; }
            }
            return RenderPlanes(planes, autoStretch, boostLevel, null);
        }

        private static string ExtractFitsString(string cardLine)
        {
            int q1 = cardLine.IndexOf('\'');
            if (q1 < 0) return "";
            int q2 = cardLine.IndexOf('\'', q1 + 1);
            if (q2 < 0) return cardLine.Substring(q1 + 1).Trim();
            return cardLine.Substring(q1 + 1, q2 - q1 - 1).Trim();
        }

        private static float ReadPixelNormalized(byte[] raw, int index, int bitpix, double bzero, double bscale)
        {
            if (bitpix == 16)
            {
                int pos = index * 2;
                if (pos + 1 >= raw.Length) return 0f;
                short signedVal = (short)((raw[pos] << 8) | raw[pos + 1]);
                double phys = signedVal * bscale + bzero;
                return (float)Math.Max(0.0, Math.Min(1.0, phys / 65535.0));
            }
            if (bitpix == 8)
            {
                if (index >= raw.Length) return 0f;
                double phys = raw[index] * bscale + bzero;
                return (float)Math.Max(0.0, Math.Min(1.0, phys / 255.0));
            }
            if (bitpix == 32)
            {
                int pos = index * 4;
                if (pos + 3 >= raw.Length) return 0f;
                int iv = (raw[pos] << 24) | (raw[pos + 1] << 16) | (raw[pos + 2] << 8) | raw[pos + 3];
                double phys = iv * bscale + bzero;
                return (float)Math.Max(0.0, Math.Min(1.0, phys / 4294967295.0));
            }
            if (bitpix == -32)
            {
                int pos = index * 4;
                if (pos + 3 >= raw.Length) return 0f;
                byte[] b = new byte[] { raw[pos + 3], raw[pos + 2], raw[pos + 1], raw[pos] };
                float fv = BitConverter.ToSingle(b, 0);
                if (float.IsNaN(fv) || float.IsInfinity(fv)) return 0f;
                return Clamp01(fv);
            }
            return 0f;
        }

        private static void ComputeStfParameters(float[] channel, int boostLevel, out float shadow, out float midtone)
        {
            int sampleStride = Math.Max(1, channel.Length / 40000);
            var samples = new List<float>(channel.Length / sampleStride + 1);
            for (int i = 0; i < channel.Length; i += sampleStride)
            {
                float v = channel[i];
                if (v > 0f && v < 1f) samples.Add(v);
            }

            if (samples.Count < 16)
            {
                shadow = 0f;
                midtone = 0.5f;
                return;
            }

            samples.Sort();
            float median = samples[samples.Count / 2];

            var devs = new List<float>(samples.Count);
            for (int i = 0; i < samples.Count; i++)
                devs.Add(Math.Abs(samples[i] - median));
            devs.Sort();
            float mad = devs[devs.Count / 2] * 1.4826f;

            // Boost 0 = PixInsight standard (0.25 / -2.8s), 1 = Faint Halo Boost (0.34 / -3.5s), 2 = Deep Shell (0.43 / -4.2s)
            float targetBg = boostLevel == 2 ? 0.43f : (boostLevel == 1 ? 0.34f : 0.25f);
            float shadowsClip = boostLevel == 2 ? -4.2f : (boostLevel == 1 ? -3.5f : -2.8f);

            if (mad < 1e-7f)
            {
                shadow = Math.Max(0f, median * 0.5f);
                float mFallback = Math.Max(1e-5f, median - shadow);
                midtone = (mFallback * (targetBg - 1f)) / ((2f * targetBg - 1f) * mFallback - targetBg);
                midtone = Math.Max(0.0002f, Math.Min(0.9995f, midtone));
                return;
            }

            shadow = Math.Max(0f, Math.Min(median + shadowsClip * mad, median * 0.96f));
            float m = median - shadow;
            if (m <= 1e-7f)
            {
                midtone = 0.25f;
                return;
            }

            midtone = (m * (targetBg - 1f)) / ((2f * targetBg - 1f) * m - targetBg);
            midtone = Math.Max(0.0002f, Math.Min(0.9995f, midtone));
        }

        private static float ApplyMtf(float x, float shadow, float m)
        {
            if (x <= shadow) return 0f;
            if (x >= 1f) return 1f;
            float xn = (x - shadow) / (1f - shadow);
            if (xn <= 0f) return 0f;
            if (xn >= 1f) return 1f;
            float denom = ((2f * m - 1f) * xn) - m;
            if (Math.Abs(denom) < 1e-7f) return xn;
            return Clamp01(((m - 1f) * xn) / denom);
        }

        public static void DespecklePlanes(FitsPlaneData data)
        {
            if (data == null || data.R == null) return;
            data.R = CleanHotPixels(data.R, data.Width, data.Height);
            if (data.IsColor)
            {
                if (data.G != null) data.G = CleanHotPixels(data.G, data.Width, data.Height);
                if (data.B != null) data.B = CleanHotPixels(data.B, data.Width, data.Height);
            }
        }

        public static void DebayerFromFloatBuffer(float[] cfa, int w, int h, string bayerPat, float[] rOut, float[] gOut, float[] bOut)
        {
            string pat = (bayerPat ?? "RGGB").Trim().ToUpperInvariant();
            // 0 = R, 1 = G, 2 = B for parity (x & 1, y & 1)
            int c00 = 0, c10 = 1, c01 = 1, c11 = 2; // RGGB
            if (pat == "BGGR") { c00 = 2; c10 = 1; c01 = 1; c11 = 0; }
            else if (pat == "GRBG") { c00 = 1; c10 = 0; c01 = 2; c11 = 1; }
            else if (pat == "GBRG") { c00 = 1; c10 = 2; c01 = 0; c11 = 1; }

            Parallel.For(0, h, y =>
            {
                int row = y * w;
                int ym = y > 0 ? y - 1 : (h > 1 ? 1 : 0);
                int yp = y + 1 < h ? y + 1 : (h > 1 ? h - 2 : 0);
                int rowM = ym * w;
                int rowP = yp * w;
                int py = y & 1;

                for (int x = 0; x < w; x++)
                {
                    int xm = x > 0 ? x - 1 : (w > 1 ? 1 : 0);
                    int xp = x + 1 < w ? x + 1 : (w > 1 ? w - 2 : 0);
                    int idx = row + x;
                    int px = x & 1;
                    int color = (py == 0) ? (px == 0 ? c00 : c10) : (px == 0 ? c01 : c11);

                    float cVal = cfa[idx];
                    if (color == 0) // Red site
                    {
                        rOut[idx] = cVal;
                        gOut[idx] = 0.25f * (cfa[row + xm] + cfa[row + xp] + cfa[rowM + x] + cfa[rowP + x]);
                        bOut[idx] = 0.25f * (cfa[rowM + xm] + cfa[rowM + xp] + cfa[rowP + xm] + cfa[rowP + xp]);
                    }
                    else if (color == 2) // Blue site
                    {
                        bOut[idx] = cVal;
                        gOut[idx] = 0.25f * (cfa[row + xm] + cfa[row + xp] + cfa[rowM + x] + cfa[rowP + x]);
                        rOut[idx] = 0.25f * (cfa[rowM + xm] + cfa[rowM + xp] + cfa[rowP + xm] + cfa[rowP + xp]);
                    }
                    else // Green site
                    {
                        gOut[idx] = cVal;
                        int horizColor = (py == 0) ? ((px ^ 1) == 0 ? c00 : c10) : ((px ^ 1) == 0 ? c01 : c11);
                        float hAvg = 0.5f * (cfa[row + xm] + cfa[row + xp]);
                        float vAvg = 0.5f * (cfa[rowM + x] + cfa[rowP + x]);
                        if (horizColor == 0) { rOut[idx] = hAvg; bOut[idx] = vAvg; }
                        else { bOut[idx] = hAvg; rOut[idx] = vAvg; }
                    }
                }
            });
        }

        public static float[] CleanHotPixels(float[] src, int w, int h)
        {
            float[] dst = (float[])src.Clone();
            Parallel.For(1, h - 1, y =>
            {
                float[] nb = new float[8];
                int row = y * w;
                for (int x = 1; x < w - 1; x++)
                {
                    int idx = row + x;
                    float c = src[idx];
                    nb[0] = src[idx - w - 1]; nb[1] = src[idx - w]; nb[2] = src[idx - w + 1];
                    nb[3] = src[idx - 1];                         nb[4] = src[idx + 1];
                    nb[5] = src[idx + w - 1]; nb[6] = src[idx + w]; nb[7] = src[idx + w + 1];
                    Array.Sort(nb);
                    float med = (nb[3] + nb[4]) * 0.5f;
                    float spread = Math.Max(0.001f, nb[6] - nb[1]);
                    if ((c <= 1e-6f && med > 0.0005f) || c < nb[1] - 1.5f * spread || c > nb[6] + 3.0f * spread)
                        dst[idx] = med;
                }
            });
            return dst;
        }

        public static void SavePlanesToFits16(string filePath, FitsPlaneData data, int frameCount)
        {
            if (data == null || data.R == null)
                throw new Exception("No FITS plane data available to save.");

            int w = data.Width;
            int h = data.Height;
            bool color = data.IsColor && data.G != null && data.B != null;
            int planes = color ? 3 : 1;

            var cards = new List<string>();
            cards.Add(FormatFitsCard("SIMPLE", "T", "Standard FITS format"));
            cards.Add(FormatFitsCard("BITPIX", "16", "16-bit unsigned integer via BZERO"));
            cards.Add(FormatFitsCard("NAXIS", color ? "3" : "2", "Number of axes"));
            cards.Add(FormatFitsCard("NAXIS1", w.ToString(), "Width in pixels"));
            cards.Add(FormatFitsCard("NAXIS2", h.ToString(), "Height in pixels"));
            if (color)
                cards.Add(FormatFitsCard("NAXIS3", "3", "RGB color planes"));
            cards.Add(FormatFitsCard("BZERO", "32768.0", "Offset for unsigned 16-bit data"));
            cards.Add(FormatFitsCard("BSCALE", "1.0", "Linear scale factor"));
            if (!string.IsNullOrWhiteSpace(data.ObjectName))
                cards.Add(FormatFitsStringCard("OBJECT", data.ObjectName, "Target name"));
            if (!string.IsNullOrWhiteSpace(data.Filter))
                cards.Add(FormatFitsStringCard("FILTER", data.Filter, "Filter name"));
            if (data.ExposureSec > 0)
                cards.Add(FormatFitsCard("EXPTIME", data.ExposureSec.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture), "Total integration time (s)"));
            if (frameCount > 0)
                cards.Add(FormatFitsCard("STACKCNT", frameCount.ToString(), "Number of stacked frames"));
            cards.Add(FormatFitsStringCard("CREATOR", "ASIAIR & Seestar Live Stacker", "Software"));
            cards.Add("END".PadRight(80, ' '));

            int headerBytesRaw = cards.Count * 80;
            int headerBlocks = (headerBytesRaw + 2879) / 2880;
            byte[] headerBuf = new byte[headerBlocks * 2880];
            for (int i = 0; i < headerBuf.Length; i++) headerBuf[i] = 0x20;

            for (int i = 0; i < cards.Count; i++)
            {
                byte[] cb = Encoding.ASCII.GetBytes(cards[i]);
                Array.Copy(cb, 0, headerBuf, i * 80, Math.Min(80, cb.Length));
            }

            int planePixels = w * h;
            long totalSamples = (long)planePixels * planes;
            byte[] dataBuf = new byte[totalSamples * 2];

            WritePlaneToBigEndianU16(data.R, dataBuf, 0, planePixels);
            if (color)
            {
                WritePlaneToBigEndianU16(data.G, dataBuf, planePixels * 2, planePixels);
                WritePlaneToBigEndianU16(data.B, dataBuf, planePixels * 4, planePixels);
            }

            int dataRemainder = dataBuf.Length % 2880;
            int padLen = dataRemainder == 0 ? 0 : (2880 - dataRemainder);

            using (var fs = new FileStream(filePath, FileMode.Create, FileAccess.Write, FileShare.None, 262144))
            {
                fs.Write(headerBuf, 0, headerBuf.Length);
                fs.Write(dataBuf, 0, dataBuf.Length);
                if (padLen > 0)
                {
                    byte[] pad = new byte[padLen];
                    fs.Write(pad, 0, pad.Length);
                }
                fs.Flush(true);
            }
        }

        private static void WritePlaneToBigEndianU16(float[] src, byte[] dst, int byteOffset, int count)
        {
            Parallel.For(0, count, i =>
            {
                float v = src[i];
                if (v < 0f) v = 0f;
                else if (v > 1f) v = 1f;
                int u16 = (int)Math.Round(v * 65535.0);
                short s16 = unchecked((short)(u16 - 32768));
                int pos = byteOffset + (i * 2);
                dst[pos] = (byte)((s16 >> 8) & 0xFF);
                dst[pos + 1] = (byte)(s16 & 0xFF);
            });
        }

        private static string FormatFitsCard(string key, string value, string comment)
        {
            string k = key.PadRight(8).Substring(0, 8);
            string v = value.PadLeft(20);
            string card = string.Format("{0}= {1} / {2}", k, v, comment);
            return card.Length >= 80 ? card.Substring(0, 80) : card.PadRight(80, ' ');
        }

        private static string FormatFitsStringCard(string key, string value, string comment)
        {
            string k = key.PadRight(8).Substring(0, 8);
            string clean = (value ?? "").Replace("'", "''");
            string quoted = "'" + clean.PadRight(8) + "'";
            string card = string.Format("{0}= {1} / {2}", k, quoted, comment);
            return card.Length >= 80 ? card.Substring(0, 80) : card.PadRight(80, ' ');
        }

        private static float Clamp01(float v)
        {
            if (v < 0f) return 0f;
            if (v > 1f) return 1f;
            return v;
        }
    }

    public class StarPoint
    {
        public double X;
        public double Y;
        public double Flux;
    }

    public class LiveStackSession
    {
        public string Key;
        public int Width;
        public int Height;
        public int FullWidth;
        public int FullHeight;
        public bool IsColor;
        public string BayerPattern;
        public string Filter;
        public string ObjectName;
        public double TotalExposureSec;
        public int FrameCount;
        public List<string> FilePaths = new List<string>();
        public List<StarPoint> RefStars;
        public float[] SumR;
        public float[] SumG;
        public float[] SumB;
        public int[] Weight;
        // Squared differences from the sky level per pixel, used to spot satellites, planes and cosmic rays
        public float[][] Dev;
        public float[] Pivot, Noise;
        public List<double[]> Transforms = new List<double[]>();
        public bool CollectOnly;

        public FitsPlaneData GetAveragedPlanes(bool autoCrop, out int alignedCount)
        {
            alignedCount = FrameCount;
            int minX = 0, minY = 0, maxX = Width - 1, maxY = Height - 1;

            // Find the clean overlapping region where all frames contribute (eliminates drift/dither edge bands)
            if (autoCrop && FrameCount > 1)
            {
                int minReq = FrameCount;
                int x0 = Width, x1 = -1, y0 = Height, y1 = -1;
                for (int y = 0; y < Height; y++)
                {
                    int row = y * Width;
                    for (int x = 0; x < Width; x++)
                    {
                        if (Weight[row + x] >= minReq)
                        {
                            if (x < x0) x0 = x;
                            if (x > x1) x1 = x;
                            if (y < y0) y0 = y;
                            if (y > y1) y1 = y;
                        }
                    }
                }

                // Apply a 2px safety margin for bilinear edge interpolation, provided a valid region remains
                if (x1 - x0 > 64 && y1 - y0 > 64)
                {
                    minX = Math.Min(Width - 1, x0 + 2);
                    maxX = Math.Max(minX + 1, x1 - 2);
                    minY = Math.Min(Height - 1, y0 + 2);
                    maxY = Math.Max(minY + 1, y1 - 2);
                }
            }

            int cropW = maxX - minX + 1;
            int cropH = maxY - minY + 1;
            int cropLen = cropW * cropH;

            var outR = new float[cropLen];
            var outG = IsColor ? new float[cropLen] : null;
            var outB = IsColor ? new float[cropLen] : null;

            for (int y = 0; y < cropH; y++)
            {
                int srcRow = (minY + y) * Width + minX;
                int dstRow = y * cropW;
                for (int x = 0; x < cropW; x++)
                {
                    int srcIdx = srcRow + x;
                    int dstIdx = dstRow + x;
                    int w = Weight[srcIdx];
                    if (w > 0)
                    {
                        outR[dstIdx] = SumR[srcIdx] / w;
                        if (IsColor)
                        {
                            outG[dstIdx] = SumG[srcIdx] / w;
                            outB[dstIdx] = SumB[srcIdx] / w;
                        }
                    }
                }
            }

            return new FitsPlaneData
            {
                Width = cropW,
                Height = cropH,
                FullWidth = FullWidth,
                FullHeight = FullHeight,
                IsColor = IsColor,
                BayerPattern = BayerPattern,
                Filter = Filter,
                ObjectName = ObjectName,
                ExposureSec = TotalExposureSec,
                R = outR,
                G = outG,
                B = outB,
                FileName = string.Format("LiveStack ({0} frames, {1:0.#}s)", FrameCount, TotalExposureSec)
            };
        }
    }

    public static class LiveStackerEngine
    {
        private static readonly Dictionary<string, LiveStackSession> _sessions = new Dictionary<string, LiveStackSession>(StringComparer.OrdinalIgnoreCase);

        public static void ResetAll()
        {
            lock (_sessions) { _sessions.Clear(); }
        }

        public static void ResetKey(string key)
        {
            if (string.IsNullOrEmpty(key)) return;
            lock (_sessions) { _sessions.Remove(key); }
        }

        public static FitsPlaneData GetSessionPlanes(string key, bool autoCrop)
        {
            if (string.IsNullOrEmpty(key)) return null;
            lock (_sessions)
            {
                LiveStackSession sess;
                int cnt;
                return _sessions.TryGetValue(key, out sess) ? sess.GetAveragedPlanes(autoCrop, out cnt) : null;
            }
        }

        // ---- Color from mono filters ----
        public static string FilterClass(string name)
        {
            string s = Regex.Replace(name ?? "", "[^A-Za-z0-9]", "").ToUpperInvariant();
            if (s == "H" || s.StartsWith("HA")) return "H";
            if (s == "O" || s.StartsWith("OIII") || s.StartsWith("O3")) return "O";
            if (s == "S" || s.StartsWith("SII") || s.StartsWith("S2")) return "S";
            if (s == "R" || s == "RED") return "R";
            if (s == "G" || s == "GREEN") return "G";
            if (s == "B" || s == "BLUE") return "B";
            return "";
        }

        public static string[] ColorChannels(string mode)
        {
            if (mode == "RGB") return new[] { "R", "G", "B" };
            if (mode == "SHO") return new[] { "S", "H", "O" };
            if (mode == "HOO") return new[] { "H", "O", "O" };
            return null;
        }

        public static List<string> MissingFilters(string prefix, string mode)
        {
            var missing = new List<string>();
            foreach (string c in ColorChannels(mode))
                if (!missing.Contains(c) && FindMono(prefix, c) == null) missing.Add(c);
            return missing;
        }

        private static LiveStackSession FindMono(string prefix, string filterClass)
        {
            lock (_sessions)
            {
                LiveStackSession best = null;
                foreach (var kv in _sessions)
                {
                    if (!kv.Key.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) || kv.Value.IsColor) continue;
                    if (FilterClass(kv.Key.Substring(prefix.Length)) != filterClass) continue;
                    if (best == null || kv.Value.FrameCount > best.FrameCount) best = kv.Value;
                }
                return best;
            }
        }

        // Aligns the separate filter stacks to each other by their stars and maps them to red, green and blue
        public static FitsPlaneData BuildColor(string prefix, string mode, bool autoCrop, out string note)
        {
            note = "";
            lock (_sessions)
            {
                string[] want = ColorChannels(mode);
                var ch = new LiveStackSession[3];
                for (int i = 0; i < 3; i++)
                {
                    ch[i] = FindMono(prefix, want[i]);
                    if (ch[i] == null) { note = mode + " needs a stack for filter " + want[i]; return null; }
                }
                var refS = ch[1];
                int w = refS.Width, h = refS.Height;
                var planes = new float[3][];
                var valid = new bool[w * h];
                for (int i = 0; i < valid.Length; i++) valid[i] = refS.Weight[i] >= refS.FrameCount;

                for (int c = 0; c < 3; c++)
                {
                    if (c == 2 && ch[2] == ch[1]) { planes[2] = planes[1]; continue; }
                    var s = ch[c];
                    if (s.Width != w || s.Height != h) { note = mode + ": the filters have different image sizes"; return null; }
                    double a = 1, b = 0, tx = 0, ty = 0;
                    if (s != refS)
                    {
                        int pairs = SolveSimilarityTransform(refS.RefStars, s.RefStars, out a, out b, out tx, out ty);
                        if (pairs < 4) { note = string.Format("{0}: could not align filter {1} to filter {2} (too few matching stars)", mode, want[c], want[1]); return null; }
                    }
                    var dst = new float[w * h];
                    bool identity = (s == refS);
                    Parallel.For(0, h, y =>
                    {
                        double dy = y - ty;
                        for (int x = 0; x < w; x++)
                        {
                            int di = y * w + x;
                            if (identity) { if (s.Weight[di] > 0) dst[di] = s.SumR[di] / s.Weight[di]; continue; }
                            double dx = x - tx;
                            double sx = a * dx + b * dy, sy = -b * dx + a * dy;
                            int x0 = (int)Math.Floor(sx), y0 = (int)Math.Floor(sy);
                            if (x0 < 0 || y0 < 0 || x0 + 1 >= w || y0 + 1 >= h) { valid[di] = false; continue; }
                            float fx = (float)(sx - x0), fy = (float)(sy - y0), sum = 0f;
                            bool full = true;
                            for (int k = 0; k < 4; k++)
                            {
                                int si = (y0 + (k >> 1)) * w + x0 + (k & 1);
                                int wt = s.Weight[si];
                                if (wt < s.FrameCount) full = false;
                                if (wt > 0) sum += s.SumR[si] / wt * ((k & 1) == 1 ? fx : 1f - fx) * ((k >> 1) == 1 ? fy : 1f - fy);
                            }
                            dst[di] = sum;
                            if (!full) valid[di] = false;
                        }
                    });
                    planes[c] = dst;
                }

                int minX = 0, minY = 0, maxX = w - 1, maxY = h - 1;
                if (autoCrop)
                {
                    // Trim edge rows/columns until each edge is covered by every filter
                    bool changed = true;
                    while (changed && maxX - minX > w / 2 && maxY - minY > h / 2)
                    {
                        int l = 0, rr = 0, tp = 0, bt = 0;
                        for (int y = minY; y <= maxY; y++) { if (!valid[y * w + minX]) l++; if (!valid[y * w + maxX]) rr++; }
                        for (int x = minX; x <= maxX; x++) { if (!valid[minY * w + x]) tp++; if (!valid[maxY * w + x]) bt++; }
                        double fl = l / (double)(maxY - minY + 1), fr = rr / (double)(maxY - minY + 1), ft = tp / (double)(maxX - minX + 1), fb = bt / (double)(maxX - minX + 1);
                        double worst = Math.Max(Math.Max(fl, fr), Math.Max(ft, fb));
                        changed = worst > 0;
                        if (!changed) break;
                        if (worst == fl) minX++; else if (worst == fr) maxX--; else if (worst == ft) minY++; else maxY--;
                    }
                }
                int cw = maxX - minX + 1, chh = maxY - minY + 1;
                var o = new float[3][];
                for (int c = 0; c < 3; c++)
                {
                    o[c] = new float[cw * chh];
                    for (int y = 0; y < chh; y++) Array.Copy(planes[c], (minY + y) * w + minX, o[c], y * cw, cw);
                }

                double exp = 0;
                var parts = new List<string>();
                for (int c = 0; c < 3; c++)
                {
                    if (c == 2 && ch[2] == ch[1]) continue;
                    exp += ch[c].TotalExposureSec;
                    parts.Add(want[c] + " x" + ch[c].FrameCount);
                }
                note = "Color " + mode + ": " + string.Join(", ", parts);
                return new FitsPlaneData
                {
                    Width = cw, Height = chh, FullWidth = refS.FullWidth, FullHeight = refS.FullHeight,
                    IsColor = true, BayerPattern = "", Filter = mode, ObjectName = refS.ObjectName, ExposureSec = exp,
                    R = o[0], G = o[1], B = o[2], FileName = "LiveStack " + mode
                };
            }
        }

        public static List<string> GetSessionFiles(string key)
        {
            if (string.IsNullOrEmpty(key)) return new List<string>();
            lock (_sessions)
            {
                LiveStackSession sess;
                return _sessions.TryGetValue(key, out sess) ? new List<string>(sess.FilePaths) : new List<string>();
            }
        }

        public static FitsPlaneData AddFrameAndGetStack(string key, string filePath, FitsPlaneData frame, bool autoCrop, out int frameCount, out string alignNote)
        {
            frameCount = 1;
            alignNote = "Ref Frame";
            if (frame == null) return null;

            lock (_sessions)
            {
                LiveStackSession sess;
                if (frame.IsScrambled)
                {
                    alignNote = "Skipped frame (scrambled copy - run Tools > Verify & Repair to replace it)";
                    frameCount = 0;
                    return _sessions.TryGetValue(key, out sess) ? sess.GetAveragedPlanes(autoCrop, out frameCount) : null;
                }
                if (!_sessions.TryGetValue(key, out sess) ||
                    sess.Width != frame.Width ||
                    sess.Height != frame.Height ||
                    sess.IsColor != frame.IsColor)
                {
                    int len = frame.Width * frame.Height;
                    sess = new LiveStackSession
                    {
                        Key = key,
                        Width = frame.Width,
                        Height = frame.Height,
                        FullWidth = frame.FullWidth,
                        FullHeight = frame.FullHeight,
                        IsColor = frame.IsColor,
                        BayerPattern = frame.BayerPattern,
                        Filter = frame.Filter,
                        ObjectName = frame.ObjectName,
                        TotalExposureSec = frame.ExposureSec,
                        FrameCount = 1,
                        RefStars = DetectStars(frame),
                        SumR = (float[])frame.R.Clone(),
                        SumG = frame.IsColor ? (float[])frame.G.Clone() : null,
                        SumB = frame.IsColor ? (float[])frame.B.Clone() : null,
                        Weight = new int[len]
                    };
                    for (int i = 0; i < len; i++) sess.Weight[i] = 1;
                    if (!string.IsNullOrEmpty(filePath)) { sess.FilePaths.Add(filePath); sess.Transforms.Add(new[] { 1.0, 0.0, 0.0, 0.0 }); }
                    sess.CollectOnly = _twoPass.Remove(key);
                    int nc = frame.IsColor ? 3 : 1;
                    sess.Pivot = new float[nc]; sess.Noise = new float[nc]; sess.Dev = new float[nc][];
                    for (int c = 0; c < nc; c++)
                    {
                        float[] src = c == 0 ? frame.R : (c == 1 ? frame.G : frame.B);
                        LevelAndNoise(src, out sess.Pivot[c], out sess.Noise[c]);
                        var dv = new float[len]; float pv = sess.Pivot[c];
                        Parallel.For(0, frame.Height, y => { for (int i = y * frame.Width, e = i + frame.Width; i < e; i++) { float d = src[i] - pv; dv[i] = d * d; } });
                        sess.Dev[c] = dv;
                    }
                    _sessions[key] = sess;
                    frameCount = 1;
                    alignNote = string.Format("Stack: 1 frame ({0} stars)", sess.RefStars.Count);
                    return sess.GetAveragedPlanes(autoCrop, out frameCount);
                }

                if (HasHorizontalTear(frame))
                {
                    alignNote = "Skipped frame (USB horizontal readout tear detected)";
                    return sess.GetAveragedPlanes(autoCrop, out frameCount);
                }

                var curStars = DetectStars(frame);
                double a = 1.0, b = 0.0, tx = 0.0, ty = 0.0;
                int matchedPairs = SolveSimilarityTransform(sess.RefStars, curStars, out a, out b, out tx, out ty);

                double shiftDist = Math.Sqrt(tx * tx + ty * ty);
                double maxAllowedShift = Math.Max(sess.Width, sess.Height) * 0.15;
                bool isFlipped = Math.Abs(Math.Atan2(b, a) * (180.0 / Math.PI)) > 15.0;

                if (matchedPairs < 4 || (!isFlipped && shiftDist > maxAllowedShift))
                {
                    alignNote = string.Format("Skipped alignment ({0}/{1} stars, shift {2:0.0}px)", matchedPairs, curStars.Count, shiftDist);
                    return sess.GetAveragedPlanes(autoCrop, out frameCount);
                }

                AccumulateWarped(sess, frame, a, b, tx, ty);
                sess.FrameCount++;
                sess.TotalExposureSec += frame.ExposureSec;
                if (!string.IsNullOrEmpty(filePath) && !sess.FilePaths.Contains(filePath))
                {
                    sess.FilePaths.Add(filePath);
                    sess.Transforms.Add(new[] { a, b, tx, ty });
                }

                double rotDeg = Math.Atan2(b, a) * (180.0 / Math.PI);
                alignNote = string.Format("Stack: {0} frames | {1} stars | dX:{2:0.0} dY:{3:0.0} Rot:{4:0.00} ",
                    sess.FrameCount, matchedPairs, tx, ty, rotDeg);

                return sess.GetAveragedPlanes(autoCrop, out frameCount);
            }
        }

        private static bool HasHorizontalTear(FitsPlaneData frame)
        {
            int w = frame.Width;
            int h = frame.Height;
            if (w < 64 || h < 64 || frame.R == null) return false;

            float[] rowMed = new float[h];
            float[] rowLRDiff = new float[h];
            int stepX = Math.Max(1, w / 128);
            int halfW = w / 2;
            var leftSamples = new List<float>(w / (2 * stepX) + 1);
            var rightSamples = new List<float>(w / (2 * stepX) + 1);

            for (int y = 0; y < h; y++)
            {
                leftSamples.Clear();
                rightSamples.Clear();
                int rowOff = y * w;
                for (int x = 8; x < halfW - 4; x += stepX)
                {
                    float v = frame.R[rowOff + x];
                    if (v > 0f && v < 0.99f) leftSamples.Add(v);
                }
                for (int x = halfW + 4; x < w - 8; x += stepX)
                {
                    float v = frame.R[rowOff + x];
                    if (v > 0f && v < 0.99f) rightSamples.Add(v);
                }
                if (leftSamples.Count > 3 && rightSamples.Count > 3)
                {
                    leftSamples.Sort();
                    rightSamples.Sort();
                    float lMed = leftSamples[leftSamples.Count / 2];
                    float rMed = rightSamples[rightSamples.Count / 2];
                    rowMed[y] = (lMed + rMed) * 0.5f;
                    rowLRDiff[y] = lMed - rMed;
                }
            }

            var diffs = new List<float>(h);
            var lrDiffs = new List<float>(h);
            for (int y = 12; y < h - 12; y++)
            {
                diffs.Add(Math.Abs(rowMed[y] - rowMed[y - 1]));
                lrDiffs.Add(Math.Abs(rowLRDiff[y] - rowLRDiff[y - 1]));
            }
            if (diffs.Count < 20) return false;

            diffs.Sort();
            lrDiffs.Sort();
            float typicalDiff = Math.Max(diffs[diffs.Count / 2], 1e-5f);
            float maxJump = diffs[diffs.Count - 1];

            float typicalLR = Math.Max(lrDiffs[lrDiffs.Count / 2], 1e-5f);
            float maxLRJump = lrDiffs[lrDiffs.Count - 1];

            return (maxJump > typicalDiff * 14.0f && maxJump > 0.003f) ||
                   (maxLRJump > typicalLR * 14.0f && maxLRJump > 0.003f);
        }

        private static List<StarPoint> DetectStars(FitsPlaneData frame)
        {
            int fullW = frame.Width;
            int fullH = frame.Height;
            int scale = 1;
            while ((fullW / scale) > 1200 || (fullH / scale) > 1200)
                scale *= 2;

            int w = fullW / scale;
            int h = fullH / scale;
            float[] lum = new float[w * h];

            if (scale == 1)
            {
                if (frame.IsColor)
                {
                    for (int i = 0; i < lum.Length; i++)
                        lum[i] = 0.299f * frame.R[i] + 0.587f * frame.G[i] + 0.114f * frame.B[i];
                }
                else
                {
                    Array.Copy(frame.R, lum, lum.Length);
                }
            }
            else
            {
                float inv = 1f / (scale * scale);
                Parallel.For(0, h, y =>
                {
                    int sy0 = y * scale;
                    int dstRow = y * w;
                    for (int x = 0; x < w; x++)
                    {
                        int sx0 = x * scale;
                        float sum = 0f;
                        for (int dy = 0; dy < scale; dy++)
                        {
                            int srcRow = (sy0 + dy) * fullW + sx0;
                            for (int dx = 0; dx < scale; dx++)
                            {
                                int sIdx = srcRow + dx;
                                sum += frame.IsColor
                                    ? (0.299f * frame.R[sIdx] + 0.587f * frame.G[sIdx] + 0.114f * frame.B[sIdx])
                                    : frame.R[sIdx];
                            }
                        }
                        lum[dstRow + x] = sum * inv;
                    }
                });
            }

            int step = Math.Max(1, lum.Length / 15000);
            var samples = new List<float>(lum.Length / step + 1);
            for (int i = 0; i < lum.Length; i += step)
            {
                if (lum[i] > 0f && lum[i] < 0.99f) samples.Add(lum[i]);
            }
            if (samples.Count < 20) return new List<StarPoint>();

            samples.Sort();
            float med = samples[samples.Count / 2];
            var devs = new List<float>(samples.Count);
            for (int i = 0; i < samples.Count; i++) devs.Add(Math.Abs(samples[i] - med));
            devs.Sort();
            float sigma = devs[devs.Count / 2] * 1.4826f;
            float thresh = med + Math.Max(3.5f * sigma, 0.0015f);

            var candidates = new List<StarPoint>();
            int border = 12;

            for (int y = border; y < h - border; y += 2)
            {
                int row = y * w;
                for (int x = border; x < w - border; x += 2)
                {
                    float val = lum[row + x];
                    if (val < thresh || val > 0.995f) continue;

                    int px = x, py = y;
                    float peak = val;
                    for (int dy = -1; dy <= 1; dy++)
                    {
                        for (int dx = -1; dx <= 1; dx++)
                        {
                            float nv = lum[(y + dy) * w + (x + dx)];
                            if (nv > peak) { peak = nv; px = x + dx; py = y + dy; }
                        }
                    }

                    float neighborThresh = med + 2.0f * sigma;
                    if (lum[(py - 1) * w + px] < neighborThresh ||
                        lum[(py + 1) * w + px] < neighborThresh ||
                        lum[py * w + (px - 1)] < neighborThresh ||
                        lum[py * w + (px + 1)] < neighborThresh)
                        continue;

                    bool isMax = true;
                    for (int dy = -3; dy <= 3 && isMax; dy++)
                    {
                        for (int dx = -3; dx <= 3; dx++)
                        {
                            if (dx == 0 && dy == 0) continue;
                            if (lum[(py + dy) * w + (px + dx)] > peak) { isMax = false; break; }
                        }
                    }
                    if (!isMax) continue;

                    double sumW = 0, sumX = 0, sumY = 0;
                    for (int dy = -3; dy <= 3; dy++)
                    {
                        for (int dx = -3; dx <= 3; dx++)
                        {
                            double wgt = Math.Max(0.0, lum[(py + dy) * w + (px + dx)] - med);
                            sumW += wgt;
                            sumX += (px + dx) * wgt;
                            sumY += (py + dy) * wgt;
                        }
                    }

                    if (sumW > 0)
                        candidates.Add(new StarPoint { X = sumX / sumW, Y = sumY / sumW, Flux = sumW });
                }
            }

            candidates.Sort((p1, p2) => p2.Flux.CompareTo(p1.Flux));

            var filtered = new List<StarPoint>();
            foreach (var c in candidates)
            {
                bool tooClose = false;
                foreach (var kept in filtered)
                {
                    double dx = c.X - kept.X;
                    double dy = c.Y - kept.Y;
                    if (dx * dx + dy * dy < 36.0) { tooClose = true; break; }
                }
                if (!tooClose)
                {
                    filtered.Add(c);
                    if (filtered.Count >= 45) break;
                }
            }

            if (scale > 1)
            {
                double offset = (scale - 1) * 0.5;
                foreach (var sp in filtered)
                {
                    sp.X = sp.X * scale + offset;
                    sp.Y = sp.Y * scale + offset;
                }
            }
            return filtered;
        }

        private struct StarTriangle
        {
            public int I0, I1, I2;
            public double Ratio1;
            public double Ratio2;
            public double Perimeter;
        }

        private static List<StarTriangle> BuildTriangles(List<StarPoint> stars, int maxStars)
        {
            int n = Math.Min(stars.Count, maxStars);
            var tris = new List<StarTriangle>();
            for (int i = 0; i < n - 2; i++)
            {
                for (int j = i + 1; j < n - 1; j++)
                {
                    double dij = Dist(stars[i], stars[j]);
                    if (dij < 14.0) continue;
                    for (int k = j + 1; k < n; k++)
                    {
                        double dik = Dist(stars[i], stars[k]);
                        double djk = Dist(stars[j], stars[k]);
                        if (dik < 14.0 || djk < 14.0) continue;

                        int a = i, b = j, c = k;
                        double dab = dij, dac = dik, dbc = djk;

                        // Sort sides so side opposite 'a' (dbc) is longest, opposite 'c' (dab) is shortest
                        if (dab > dac) { Swap(ref b, ref c); Swap(ref dab, ref dac); }
                        if (dac > dbc) { Swap(ref a, ref b); Swap(ref dac, ref dbc); }
                        if (dab > dac) { Swap(ref b, ref c); Swap(ref dab, ref dac); }

                        if (dbc < 28.0) continue;
                        tris.Add(new StarTriangle
                        {
                            I0 = a,
                            I1 = b,
                            I2 = c,
                            Ratio1 = dac / dbc,
                            Ratio2 = dab / dbc,
                            Perimeter = dab + dac + dbc
                        });
                    }
                }
            }
            return tris;
        }

        private static int SolveSimilarityTransform(List<StarPoint> refStars, List<StarPoint> curStars, out double bestA, out double bestB, out double bestTx, out double bestTy)
        {
            bestA = 1.0; bestB = 0.0; bestTx = 0.0; bestTy = 0.0;
            if (refStars == null || curStars == null || refStars.Count < 4 || curStars.Count < 4)
                return 0;

            var refTris = BuildTriangles(refStars, 22);
            var curTris = BuildTriangles(curStars, 22);
            if (refTris.Count == 0 || curTris.Count == 0) return 0;

            int bestInliers = 0;
            double candA = 1.0, candB = 0.0, candTx = 0.0, candTy = 0.0;

            foreach (var rt in refTris)
            {
                foreach (var ct in curTris)
                {
                    if (Math.Abs(rt.Ratio1 - ct.Ratio1) > 0.006 || Math.Abs(rt.Ratio2 - ct.Ratio2) > 0.006)
                        continue;
                    if (Math.Abs(rt.Perimeter - ct.Perimeter) / rt.Perimeter > 0.015)
                        continue;

                    var rPts = new[] { refStars[rt.I0], refStars[rt.I1], refStars[rt.I2] };
                    var cPts = new[] { curStars[ct.I0], curStars[ct.I1], curStars[ct.I2] };

                    double a, b, tx, ty;
                    if (!FitRigid2D(cPts, rPts, out a, out b, out tx, out ty))
                        continue;

                    int inliers = CountInliers(curStars, refStars, a, b, tx, ty, 3.5);
                    if (inliers > bestInliers)
                    {
                        bestInliers = inliers;
                        candA = a; candB = b; candTx = tx; candTy = ty;
                    }
                }
            }

            if (bestInliers < 4) return 0;

            // Refine transform using all matched inlier star pairs
            var matchedCur = new List<StarPoint>();
            var matchedRef = new List<StarPoint>();
            foreach (var cp in curStars)
            {
                double px = candA * cp.X - candB * cp.Y + candTx;
                double py = candB * cp.X + candA * cp.Y + candTy;
                StarPoint nearest = null;
                double minD2 = 9.0;
                foreach (var rp in refStars)
                {
                    double dx = px - rp.X;
                    double dy = py - rp.Y;
                    double d2 = dx * dx + dy * dy;
                    if (d2 < minD2) { minD2 = d2; nearest = rp; }
                }
                if (nearest != null)
                {
                    matchedCur.Add(cp);
                    matchedRef.Add(nearest);
                }
            }

            if (matchedCur.Count >= 3)
            {
                double refA, refB, refTx, refTy;
                if (FitRigid2D(matchedCur.ToArray(), matchedRef.ToArray(), out refA, out refB, out refTx, out refTy))
                {
                    bestA = refA; bestB = refB; bestTx = refTx; bestTy = refTy;
                    return CountInliers(curStars, refStars, bestA, bestB, bestTx, bestTy, 3.5);
                }
            }

            bestA = candA; bestB = candB; bestTx = candTx; bestTy = candTy;
            return bestInliers;
        }

        private static bool FitRigid2D(StarPoint[] src, StarPoint[] dst, out double a, out double b, out double tx, out double ty)
        {
            a = 1.0; b = 0.0; tx = 0.0; ty = 0.0;
            int n = src.Length;
            if (n < 2) return false;

            double cxSrc = 0, cySrc = 0, cxDst = 0, cyDst = 0;
            for (int i = 0; i < n; i++)
            {
                cxSrc += src[i].X; cySrc += src[i].Y;
                cxDst += dst[i].X; cyDst += dst[i].Y;
            }
            cxSrc /= n; cySrc /= n; cxDst /= n; cyDst /= n;

            double numA = 0, numB = 0, den = 0;
            for (int i = 0; i < n; i++)
            {
                double sx = src[i].X - cxSrc;
                double sy = src[i].Y - cySrc;
                double dx = dst[i].X - cxDst;
                double dy = dst[i].Y - cyDst;
                numA += sx * dx + sy * dy;
                numB += sx * dy - sy * dx;
                den += sx * sx + sy * sy;
            }
            if (den < 1e-6) return false;

            double rawA = numA / den;
            double rawB = numB / den;
            double scale = Math.Sqrt(rawA * rawA + rawB * rawB);
            if (scale < 0.96 || scale > 1.04) return false;

            // Normalize to pure rotation + translation (scale = 1.0)
            a = rawA / scale;
            b = rawB / scale;

            // Allow full 360-degree field rotation so alt-az mounts (Seestar S50/S30) align across long sessions

            tx = cxDst - (a * cxSrc - b * cySrc);
            ty = cyDst - (b * cxSrc + a * cySrc);
            return true;
        }

        private static int CountInliers(List<StarPoint> curStars, List<StarPoint> refStars, double a, double b, double tx, double ty, double tolPx)
        {
            double tol2 = tolPx * tolPx;
            int count = 0;
            foreach (var cp in curStars)
            {
                double px = a * cp.X - b * cp.Y + tx;
                double py = b * cp.X + a * cp.Y + ty;
                foreach (var rp in refStars)
                {
                    double dx = px - rp.X;
                    double dy = py - rp.Y;
                    if (dx * dx + dy * dy <= tol2)
                    {
                        count++;
                        break;
                    }
                }
            }
            return count;
        }

        private static readonly HashSet<string> _twoPass = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        // Call before re-stacking a set of files, then call RefineStack after the last one
        public static void BeginTwoPass(string key) { lock (_sessions) { _twoPass.Add(key); } }

        private static void LevelAndNoise(float[] ch, out float level, out float noise)
        {
            int step = Math.Max(1, ch.Length / 40000);
            var s = new List<float>(ch.Length / step + 1);
            for (int i = 0; i < ch.Length; i += step) if (ch[i] > 0f && ch[i] < 0.99f) s.Add(ch[i]);
            if (s.Count < 16) { level = 0f; noise = 0.001f; return; }
            s.Sort(); float m = s[s.Count / 2];
            var d = s.ConvertAll(v => Math.Abs(v - m)); d.Sort();
            level = m; noise = Math.Max(1e-5f, d[d.Count / 2] * 1.4826f);
        }

        // Returns v, or the average of the other frames when v does not belong (satellite trail, plane, cosmic ray)
        private static float Clip(float v, float sum, float dev, int n, float pivot, float noise)
        {
            float mean = sum / n, d = mean - pivot;
            float sd = (float)Math.Sqrt(Math.Max(0f, dev / n - d * d) * n / (n - 1));
            float lim = 4f * Math.Max(sd, noise) + 0.3f * Math.Max(0f, d);
            return Math.Abs(v - mean) > lim ? mean : v;
        }

        private static void AccumulateWarped(LiveStackSession sess, FitsPlaneData frame, double a, double b, double tx, double ty)
        {
            WarpInto(sess, frame, a, b, tx, ty, new[] { sess.SumR, sess.SumG, sess.SumB }, sess.Dev, sess.Weight, null, null, null, !sess.CollectOnly);
        }

        // Adds one aligned frame to sum/dev/weight. With reference totals (second pass), every pixel is judged
        // against all the other frames; otherwise it is judged against the frames that came before it.
        private static void WarpInto(LiveStackSession sess, FitsPlaneData frame, double a, double b, double tx, double ty,
            float[][] sum, float[][] dev, int[] weight, float[][] refSum, float[][] refDev, int[] refWeight, bool clip)
        {
            int w = sess.Width, h = sess.Height, nc = sess.IsColor ? 3 : 1;
            var src = new[] { frame.R, frame.G, frame.B };
            var off = new float[nc];
            for (int c = 0; c < nc; c++) { float lv, ns; LevelAndNoise(src[c], out lv, out ns); off[c] = lv > 0f ? sess.Pivot[c] - lv : 0f; }
            bool exact = a == 1.0 && b == 0.0 && tx == 0.0 && ty == 0.0;

            Parallel.For(0, h, ry =>
            {
                double dy = ry - ty;
                for (int rx = 0; rx < w; rx++)
                {
                    int di = ry * w + rx, i00 = di;
                    float fx = 0f, fy = 0f;
                    if (!exact)
                    {
                        double dx = rx - tx, sx = a * dx + b * dy, sy = -b * dx + a * dy;
                        int x0 = (int)Math.Floor(sx), y0 = (int)Math.Floor(sy);
                        if (x0 < 0 || y0 < 0 || x0 + 1 >= w || y0 + 1 >= h) continue;
                        fx = (float)(sx - x0); fy = (float)(sy - y0); i00 = y0 * w + x0;
                    }
                    for (int c = 0; c < nc; c++)
                    {
                        float[] s = src[c];
                        float v = exact ? s[i00] : (s[i00] * (1f - fx) + s[i00 + 1] * fx) * (1f - fy) + (s[i00 + w] * (1f - fx) + s[i00 + w + 1] * fx) * fy;
                        v += off[c];
                        float pv = sess.Pivot[c];
                        if (refSum != null)
                        {
                            int n = refWeight[di];
                            if (n >= 4) v = Clip(v, refSum[c][di] - v, refDev[c][di] - (v - pv) * (v - pv), n - 1, pv, sess.Noise[c]);
                        }
                        else if (clip && weight[di] >= 3) v = Clip(v, sum[c][di], dev[c][di], weight[di], pv, sess.Noise[c]);
                        sum[c][di] += v;
                        dev[c][di] += (v - pv) * (v - pv);
                    }
                    weight[di]++;
                }
            });
        }

        // Second pass over the same files: rejects satellites, planes and cosmic rays using the whole set
        public static FitsPlaneData RefineStack(string key, bool autoCrop, Func<string, FitsPlaneData> load, Action<int, int> progress)
        {
            LiveStackSession sess;
            string[] files; double[][] tf; int count;
            lock (_sessions)
            {
                _twoPass.Remove(key);
                if (!_sessions.TryGetValue(key, out sess)) return null;
                sess.CollectOnly = false;
                files = sess.FilePaths.ToArray(); tf = sess.Transforms.ToArray(); count = sess.FrameCount;
            }
            int dummy;
            if (count < 4 || files.Length != count || tf.Length != count) return GetSessionPlanes(key, autoCrop);
            int nc = sess.IsColor ? 3 : 1, len = sess.Width * sess.Height;
            var sum = new float[3][]; var dev = new float[nc][]; var wt = new int[len];
            for (int c = 0; c < nc; c++) { sum[c] = new float[len]; dev[c] = new float[len]; }
            var refSum = new[] { sess.SumR, sess.SumG, sess.SumB };
            for (int i = 0; i < files.Length; i++)
            {
                if (progress != null) progress(i + 1, files.Length);
                var f = load(files[i]);
                WarpInto(sess, f, tf[i][0], tf[i][1], tf[i][2], tf[i][3], sum, dev, wt, refSum, sess.Dev, sess.Weight, true);
            }
            lock (_sessions)
            {
                LiveStackSession now;
                if (_sessions.TryGetValue(key, out now) && now == sess && sess.FrameCount == count)
                { sess.SumR = sum[0]; sess.SumG = sum[1]; sess.SumB = sum[2]; sess.Dev = dev; sess.Weight = wt; }
                return sess.GetAveragedPlanes(autoCrop, out dummy);
            }
        }

        private static double Dist(StarPoint p1, StarPoint p2)
        {
            double dx = p1.X - p2.X;
            double dy = p1.Y - p2.Y;
            return Math.Sqrt(dx * dx + dy * dy);
        }

        private static void Swap<T>(ref T lhs, ref T rhs)
        {
            T temp = lhs;
            lhs = rhs;
            rhs = temp;
        }
    }

        public class AstroDarkColorTable : ProfessionalColorTable
    {
        public override Color MenuItemSelected { get { return Color.FromArgb(75, 22, 22); } }
        public override Color MenuItemSelectedGradientBegin { get { return Color.FromArgb(75, 22, 22); } }
        public override Color MenuItemSelectedGradientEnd { get { return Color.FromArgb(75, 22, 22); } }
        public override Color MenuItemBorder { get { return Color.FromArgb(140, 45, 45); } }
        public override Color MenuBorder { get { return Color.FromArgb(95, 30, 30); } }
        public override Color MenuItemPressedGradientBegin { get { return Color.FromArgb(55, 16, 16); } }
        public override Color MenuItemPressedGradientEnd { get { return Color.FromArgb(55, 16, 16); } }
        public override Color ToolStripDropDownBackground { get { return Color.FromArgb(24, 10, 10); } }
        public override Color ImageMarginGradientBegin { get { return Color.FromArgb(24, 10, 10); } }
        public override Color ImageMarginGradientMiddle { get { return Color.FromArgb(24, 10, 10); } }
        public override Color SeparatorDark { get { return Color.FromArgb(95, 24, 24); } }
        public override Color SeparatorLight { get { return Color.FromArgb(24, 10, 10); } }
        public override Color MenuItemPressedGradientMiddle { get { return Color.FromArgb(55, 16, 16); } }
        public override Color MenuStripGradientBegin { get { return Color.FromArgb(24, 7, 7); } }
        public override Color MenuStripGradientEnd { get { return Color.FromArgb(24, 7, 7); } }
        public override Color ToolStripGradientBegin { get { return Color.FromArgb(24, 7, 7); } }
        public override Color ToolStripGradientMiddle { get { return Color.FromArgb(24, 7, 7); } }
        public override Color ToolStripGradientEnd { get { return Color.FromArgb(24, 7, 7); } }
        public override Color ToolStripBorder { get { return Color.FromArgb(60, 16, 16); } }
        public override Color CheckBackground { get { return Color.FromArgb(75, 22, 22); } }
        public override Color CheckSelectedBackground { get { return Color.FromArgb(95, 28, 28); } }
        public override Color CheckPressedBackground { get { return Color.FromArgb(95, 28, 28); } }
        public override Color ButtonSelectedBorder { get { return Color.FromArgb(140, 45, 45); } }
        public override Color ButtonSelectedHighlight { get { return Color.FromArgb(75, 22, 22); } }
        public override Color ButtonSelectedGradientBegin { get { return Color.FromArgb(75, 22, 22); } }
        public override Color ButtonSelectedGradientMiddle { get { return Color.FromArgb(75, 22, 22); } }
        public override Color ButtonSelectedGradientEnd { get { return Color.FromArgb(75, 22, 22); } }
        public override Color ButtonPressedBorder { get { return Color.FromArgb(140, 45, 45); } }
        public override Color ButtonPressedGradientBegin { get { return Color.FromArgb(55, 16, 16); } }
        public override Color ButtonPressedGradientMiddle { get { return Color.FromArgb(55, 16, 16); } }
        public override Color ButtonPressedGradientEnd { get { return Color.FromArgb(55, 16, 16); } }
        public override Color ButtonCheckedHighlight { get { return Color.FromArgb(75, 22, 22); } }
        public override Color ImageMarginGradientEnd { get { return Color.FromArgb(24, 10, 10); } }
    }

    // Menu drawing for night mode: red check marks and arrows, no light edges
    public class NightMenuRenderer : ToolStripProfessionalRenderer
    {
        public NightMenuRenderer() : base(new AstroDarkColorTable()) { RoundedEdges = false; }
        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) { e.TextColor = e.Item.Enabled ? Night.Text : Night.Dim; base.OnRenderItemText(e); }
        protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = Night.Text; base.OnRenderArrow(e); }
        protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) { using (var b = new SolidBrush(Color.FromArgb(24, 7, 7))) e.Graphics.FillRectangle(b, new Rectangle(0, 0, e.ToolStrip.Width, e.ToolStrip.Height)); }
        protected override void OnRenderImageMargin(ToolStripRenderEventArgs e) { }
        protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e) { using (var p = new Pen(Night.Line)) e.Graphics.DrawLine(p, 6, e.Item.Height / 2, e.Item.Width - 6, e.Item.Height / 2); }
        protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e)
        {
            if (e.ToolStrip is ToolStripDropDown) using (var p = new Pen(Night.Line)) e.Graphics.DrawRectangle(p, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1);
        }
        protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e)
        {
            var r = e.ImageRectangle; int cx = r.X + r.Width / 2 - 6, cy = r.Y + r.Height / 2 - 6;
            using (var p = new Pen(Night.Bright, 2f)) { e.Graphics.DrawLine(p, cx + 2, cy + 6, cx + 5, cy + 9); e.Graphics.DrawLine(p, cx + 5, cy + 9, cx + 10, cy + 2); }
        }
    }

    public class GuidedTourDialog : AstroForm
    {
        private readonly MainForm _owner;
        private readonly List<Tuple<string, string, Control>> _steps;
        private int _index = 0;
        private Label lblStepCount, lblTitle, lblBody;
        private Button btnPrev, btnNext, btnSkip;
        private Control _highlighted;
        private Color _origBack;

        public GuidedTourDialog(MainForm owner, List<Tuple<string, string, Control>> steps)
        {
            _owner = owner; _steps = steps;
            Text = "Welcome - Quick Guided Tour";
            ClientSize = new Size(490, 250);
            StartPosition = FormStartPosition.Manual;
            Location = new Point(owner.Left + owner.Width - 520, owner.Top + 110);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false; MinimizeBox = false; TopMost = true;
            Font = new Font("Segoe UI", 9.5f);

            lblStepCount = new Label { Location = new Point(18, 14), AutoSize = true, ForeColor = Color.FromArgb(0, 120, 215), Font = new Font("Segoe UI", 8.75f, FontStyle.Bold) };
            lblTitle = new Label { Location = new Point(18, 34), Size = new Size(454, 26), Font = new Font("Segoe UI", 11.5f, FontStyle.Bold) };
            lblBody = new Label { Location = new Point(18, 66), Size = new Size(454, 124), Font = new Font("Segoe UI", 9.5f) };

            btnSkip = new Button { Text = "Skip Tour", Location = new Point(18, 204), Size = new Size(92, 30), DialogResult = DialogResult.Cancel };
            btnPrev = new Button { Text = "< Back", Location = new Point(282, 204), Size = new Size(88, 30) };
            btnNext = new Button { Text = "Next >", Location = new Point(378, 204), Size = new Size(94, 30), BackColor = Color.FromArgb(0, 120, 215), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };

            btnPrev.Click += (s, e) => { if (_index > 0) { _index--; ShowStep(); } };
            btnNext.Click += (s, e) => { if (_index < _steps.Count - 1) { _index++; ShowStep(); } else { DialogResult = DialogResult.OK; Close(); } };
            FormClosed += (s, e) => ClearHighlight();

            Controls.AddRange(new Control[] { lblStepCount, lblTitle, lblBody, btnSkip, btnPrev, btnNext });
            ShowStep();
        }

        private void ClearHighlight()
        {
            if (_highlighted != null) { _highlighted.BackColor = _origBack; _highlighted = null; }
        }

        private void ShowStep()
        {
            ClearHighlight();
            var st = _steps[_index];
            lblStepCount.Text = string.Format("STEP {0} OF {1}", _index + 1, _steps.Count);
            lblTitle.Text = st.Item1;
            lblBody.Text = st.Item2;
            btnPrev.Enabled = (_index > 0);
            btnNext.Text = (_index == _steps.Count - 1) ? "Finish" : "Next >";
            if (st.Item3 != null && st.Item3.Visible) {
                _highlighted = st.Item3;
                _origBack = _highlighted.BackColor;
                _highlighted.BackColor = Night.On ? Color.FromArgb(84, 16, 16) : Color.FromArgb(255, 255, 51);
            }
        }
    }

    public class MainForm : Form, IMessageFilter
    {
        private const string CurrentAppVersion = "1.2.1";
        private const string VersionCheckUrl = "https://" + "raw." + "githubusercontent.com" + "/Shady-Hill-AP/AstroPull/main/version.json";
        private class RemoteVersionInfo { public string version { get; set; } public string url { get; set; } public string notes { get; set; } }

        [DllImport("shell32.dll", CharSet = CharSet.Auto)]
        private static extern int ExtractIconEx(string file, int index, out IntPtr large, out IntPtr small, int nIcons);

        [DllImport("kernel32.dll")]
        private static extern uint SetThreadExecutionState(uint esFlags); [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

        private readonly string _settingsFile;
        private AppSettings _settings;
        private bool _isLoadingUI = false;
        private NightTip _toolTip;
        private MenuStrip menuMain;
        private ToolStripMenuItem mnuNightColor, mnuNightScreen;
        private ToolStripMenuItem mnuAddNina, mnuVerifyRepair, mnuFetchLogs, mnuOptFetchLogsStop, mnuOptAutoSaveLog, mnuOptDarkMode; private ToolStripButton btnTopDarkMode, btnTopHelp;
        private Panel pnlNewDeviceBanner;
        private Label lblNewDeviceText;
        private Button btnJoinNewDevice, btnIgnoreNewDevice;
        private DiscoveredDevice _pendingDiscoveredDevice;
        private readonly HashSet<string> _dismissedHosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        private DateTime _lastBackgroundScanUtc = DateTime.MinValue;

        private ComboBox cmbRigs;
        private Button btnAddRig;
                               private RadioButton rbAsiairMode;
        private RadioButton rbSeestarMode;
        private RadioButton rbNinaMode;

        private GroupBox grpPaths;
        private GroupBox grpCal;
        private GroupBox grpCapture;
        private GroupBox grpFolders;
        private Label lblPoll;
        private Label lblSec;
        private TextBox txtNetworkPath;
        private Button btnLoginConnect;
        private Button btnBrowseSource;
        private TextBox txtDestPath;
        private Button btnBrowseDest;
        private CheckBox chkUseTelescope;
        private TextBox txtTelescopeName;
        private TextBox txtMasterDark;
        private Button btnBrowseDark;
        private Button btnClearDark;
        private TextBox txtMasterFlat;
        private Button btnBrowseFlatFile;
        private Button btnBrowseFlatDir;
        private Button btnClearFlat;
        private CheckBox chkDownloadSubs;
        private CheckBox chkDownloadStacked;
        private CheckBox chkDownloadJpg;
        private CheckBox chkIncludeExisting;
        private CheckBox chkFetchLogsOnStop;
        private Button btnReviewBad, btnBlink, btnPresetSiril;
        private Button btnPresetPixInsight;
                private CheckBox chkObjFolder;
        private CheckBox chkProjTree;
        private CheckBox chkSirilLayout;
        private CheckBox chkGroupByNight;
        private CheckBox chkMakeLights;
        private CheckBox chkLightsFilter;
        private CheckBox chkLightsExp;
        private CheckBox chkMakeFlats;
        private CheckBox chkFlatsFilter;
        private CheckBox chkFlatsNight;
        private CheckBox chkMakeDarks;
        private CheckBox chkDarksExp;
        private CheckBox chkMakeBiases;

        private NumericUpDown numPoll;
        private CheckBox chkAutoSaveAppLog;
        private Button btnStart;
        private Button btnStop;
                
        private Label lblStatus;
        private ListBox lstLog;

        private ComboBox cmbViewerFeed;
        private CheckBox chkLiveStackMode;
        private ComboBox cmbColorMode;
        private Label lblColor, lblViewBlack, lblViewBright;
        private AstroSlider trkViewBlack, trkViewBright;
        private Button btnViewReset;
        private string _lastMonoKey = "";
        private bool _colorRebuilding;
        private CheckBox chkAutoCrop;
        private Button btnResetStack;
        private Button btnRestack;
        private ContextMenuStrip mnuRestack;
        private CheckBox chkAutoStretch;
        private Button btnStretchBoost;
        private Button btnZoomToggle;
        private Button btnOpenExternal;
        private Button btnSavePreview;
        private Label lblImageInfo;
        private Panel pnlImageHost;
        private PictureBox picPreview;
        private bool _isMonitoring = false;
        private bool _isPolling = false;

        private System.Windows.Forms.Timer _pollTimer;
        private readonly Dictionary<int, HashSet<string>> _seenFilesByRig = new Dictionary<int, HashSet<string>>();
        private readonly Dictionary<int, HashSet<string>> _existingDestNamesByRig = new Dictionary<int, HashSet<string>>();
        private readonly Dictionary<int, HashSet<string>> _touchedObjectsByRig = new Dictionary<int, HashSet<string>>();
        private readonly Dictionary<string, DateTime> _incompleteFileFirstSeen = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<string, int> _copyFailures = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        private readonly HashSet<string> _incompleteFileWarned = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        private readonly Dictionary<int, string> _latestImageByRig = new Dictionary<int, string>();
        private readonly Dictionary<string, FitsPlaneData> _latestStacksByKey = new Dictionary<string, FitsPlaneData>(StringComparer.OrdinalIgnoreCase);
        private string _currentlyDisplayedFile = "";
        private int _currentlyDisplayedRigIndex = -1;
        private string _currentStackKey = "";
              private bool _fitToWindow = true;
        private float _zoomLevel = 1.0f;
        private bool _isPanning = false;
        private Point _panStartMouse;
        private Point _panStartScroll;
        private int _totalDownloaded = 0;


        public static MainForm Instance;

        public MainForm()
        {
            Instance = this;
            _settingsFile = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "settings.json");
            LoadSettings();
            Night.On = _settings.DarkMode;
            InitializeUI();
            foreach (Control ctrl in Controls) { if (ctrl != menuMain && ctrl != pnlNewDeviceBanner) { ctrl.Top += 26; if (ctrl == lstLog || ctrl.Text.StartsWith("Live Calibrated")) ctrl.Height -= 26; } }
            BindRigList();
            LoadSelectedRigToUI(); ApplyTheme();
            Application.AddMessageFilter(this);
                        Shown += async (s, e) => { ApplyTheme(); if (!Welcome()) return; await CheckForUpdatesAsync(false);
                if (!_settings.HasCompletedGuidedTour) {
                    try {
                        string desk = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                        string lnk = Path.Combine(desk, "AstroPull.lnk");
                        if (!File.Exists(lnk)) {
                            Type t = Type.GetTypeFromProgID("WScript.Shell");
                            dynamic sh = Activator.CreateInstance(t);
                            var sc = sh.CreateShortcut(lnk);
                            sc.TargetPath = Application.ExecutablePath;
                            sc.WorkingDirectory = AppDomain.CurrentDomain.BaseDirectory;
                            sc.IconLocation = Application.ExecutablePath + ",0";
                            sc.Save();
                        }
                    } catch { }
                    RunGuidedTour(true);
                } else if (_settings.Rigs.Count == 0 && NightBox.Show(this, "No rigs are configured yet.\n\nScan your network now to auto-discover ASIAIR or Seestar devices?", "Welcome - Auto-Discover Rigs", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) {
                    await RunNetworkDiscoveryWizardAsync();
                }
            };
        }

        public bool PreFilterMessage(ref Message m)
        {
            if (m.Msg == 0x020A && picPreview != null && picPreview.Image != null && pnlImageHost != null && pnlImageHost.IsHandleCreated)
            {
                Point hostPt = pnlImageHost.PointToClient(Cursor.Position);
                if (pnlImageHost.ClientRectangle.Contains(hostPt))
                {
                    int delta = (short)((m.WParam.ToInt64() >> 16) & 0xFFFF);
                    float current = _fitToWindow
                        ? Math.Min((float)pnlImageHost.ClientSize.Width / picPreview.Image.Width,
                                   (float)pnlImageHost.ClientSize.Height / picPreview.Image.Height)
                        : _zoomLevel;

                    float factor = delta > 0 ? 1.25f : (1.0f / 1.25f);
                    ApplyViewerZoom(current * factor, hostPt);
                    return true;
                }
            }
            return false;
        }


        private void ApplyViewerZoom(float newZoom, Point? mousePosInHost = null)
        {
            if (picPreview.Image == null) return;

            int imgW = picPreview.Image.Width;
            int imgH = picPreview.Image.Height;
            int hostW = pnlImageHost.ClientSize.Width;
            int hostH = pnlImageHost.ClientSize.Height;

            float fitScale = Math.Min((float)hostW / imgW, (float)hostH / imgH);
            if (fitScale <= 0f) fitScale = 1.0f;

            // Clamp zoom between Fit-to-Window and 800%
            newZoom = Math.Max(fitScale, Math.Min(8.0f, newZoom));

            if (Math.Abs(newZoom - fitScale) < 0.005f)
            {
                _fitToWindow = true;
                _zoomLevel = fitScale;
                btnZoomToggle.Text = "Fit";
                pnlImageHost.AutoScroll = false;
                picPreview.SizeMode = PictureBoxSizeMode.Zoom;
                picPreview.Location = new Point(0, 0);
                picPreview.Size = new Size(hostW, hostH);
                return;
            }

            Point cursor = mousePosInHost ?? new Point(hostW / 2, hostH / 2);
            Point oldScroll = pnlImageHost.AutoScrollPosition;
            float oldScale = _fitToWindow ? fitScale : _zoomLevel;

            // Image pixel coordinate currently under the mouse
            float imgX = (cursor.X - oldScroll.X) / oldScale;
            float imgY = (cursor.Y - oldScroll.Y) / oldScale;

            _fitToWindow = false;
            _zoomLevel = newZoom;
            btnZoomToggle.Text = string.Format("{0:0}%", _zoomLevel * 100f);

            int newW = Math.Max(1, (int)(imgW * _zoomLevel));
            int newH = Math.Max(1, (int)(imgH * _zoomLevel));

            pnlImageHost.AutoScroll = true;
            picPreview.SizeMode = PictureBoxSizeMode.StretchImage;
            picPreview.Size = new Size(newW, newH);

            int targetScrollX = (int)(imgX * _zoomLevel - cursor.X);
            int targetScrollY = (int)(imgY * _zoomLevel - cursor.Y);
            pnlImageHost.AutoScrollPosition = new Point(Math.Max(0, targetScrollX), Math.Max(0, targetScrollY));
        }


        private RigProfile CurrentRig
        {
            get
            {
                if (_settings.Rigs == null || _settings.Rigs.Count == 0)
                    return null;
                int idx = Math.Max(0, Math.Min(_settings.SelectedRigIndex, _settings.Rigs.Count - 1));
                return _settings.Rigs[idx];
            }
        }

                              private void InitializeUI()
        {
            Text = "AstroPull v1.2.1";
            ClientSize = new Size(1360, 815);
            MinimumSize = new Size(1376, 854);
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.Sizable;
            MaximizeBox = true;
            Font = new Font("Segoe UI", 9.25f);

            IntPtr largeIcon, smallIcon;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            menuMain = new MenuStrip { Dock = DockStyle.Top, Font = new Font("Segoe UI", 9.25f) };
            var mFile = new ToolStripMenuItem("&File", null,
                new ToolStripMenuItem("&Open FITS / Image...", null, (s, e) => btnOpenExternal.PerformClick()) { ShortcutKeys = Keys.Control | Keys.O },
                new ToolStripMenuItem("&Save Stack FITS / Preview...", null, (s, e) => btnSavePreview.PerformClick()) { ShortcutKeys = Keys.Control | Keys.S },
                new ToolStripSeparator(),
                new ToolStripMenuItem("Save &App Log...", null, (s, e) => SaveAppLogInteractive()),
                new ToolStripSeparator(),
                new ToolStripMenuItem("E&xit", null, (s, e) => Close()));
            var mRigs = new ToolStripMenuItem("&Rigs", null,
                new ToolStripMenuItem("&Auto-Discover Devices on Network...", null, async (s, e) => await RunNetworkDiscoveryWizardAsync()) { ShortcutKeys = Keys.Control | Keys.D },
                new ToolStripSeparator(),
                new ToolStripMenuItem("&Add New Rig...", null, (s, e) => btnAddRig.PerformClick()),
                (mnuAddNina = new ToolStripMenuItem("Add &N.I.N.A. PC...", null, (s, e) => AddNinaRig())),
                new ToolStripMenuItem("&Rename Selected Rig...", null, (s, e) => { var r = CurrentRig; if (r == null) return; string n = PromptForText("Rename Rig Profile", "Enter new name for this rig:", r.ProfileName); if (!string.IsNullOrWhiteSpace(n)) { r.ProfileName = n.Trim(); BindRigList(); SaveSettings(); } }),
                new ToolStripMenuItem("Re&move Selected Rig", null, (s, e) => { if (CurrentRig != null && NightBox.Show("Remove rig profile '" + CurrentRig.ProfileName + "'?", "Confirm Remove", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes) { _settings.Rigs.RemoveAt(_settings.SelectedRigIndex); _settings.SelectedRigIndex = Math.Max(0, _settings.SelectedRigIndex - 1); BindRigList(); LoadSelectedRigToUI(); ApplyTheme(); SaveSettings(); } }),
                new ToolStripSeparator(),
                new ToolStripMenuItem("&Login / Connect to Rig...", null, (s, e) => btnLoginConnect.PerformClick()) { ShortcutKeys = Keys.Control | Keys.L },
                (mnuFetchLogs = new ToolStripMenuItem("&Fetch Device Session Logs Now", null, (s, e) => FetchAllDeviceLogs())));
            var mTools = new ToolStripMenuItem("&Tools", null, new ToolStripMenuItem("&Blink && Grade...", null, async (s, e) => await PickAndBlinkAsync()) { ShortcutKeys = Keys.Control | Keys.Shift | Keys.B }, new ToolStripMenuItem("&Review Bad Frames...", null, (s, e) => ShowReviewFrames()) { ShortcutKeys = Keys.Control | Keys.Shift | Keys.R },
                (mnuVerifyRepair = new ToolStripMenuItem("&Verify && Repair Damaged Files...", null, async (s, e) => await VerifyAndRepairTruncatedFilesAsync()) { ShortcutKeys = Keys.Control | Keys.T }), new ToolStripMenuItem("Open Session Folder in &AstroTidy...", null, (s, e) => LaunchAstroTidyHandoff()) { ShortcutKeys = Keys.Control | Keys.Shift | Keys.A },
                new ToolStripSeparator(),
                new ToolStripMenuItem("Sort Existing Folder by &Night...", null, async (s, e) => { string sd = (CurrentRig != null && !string.IsNullOrWhiteSpace(CurrentRig.DestPath)) ? CurrentRig.DestPath : ""; string fld = SelectExplorerFolder("Select Folder to Organize into Night_1, Night_2...", sd); if (!string.IsNullOrEmpty(fld)) { int mv = await Task.Run(() => OrganizeFolderByNightNoonToNoon(fld)); AddLog(string.Format("Organized {0} Light(s) into Night folders inside: {1}", mv, fld), null, "", -1); PromptAndCleanEmptyDirs(fld); } }),
                new ToolStripMenuItem("Apply &Siril Ready Preset...", null, (s, e) => btnPresetSiril.PerformClick()),
                new ToolStripMenuItem("Apply &PixInsight (WBPP) Preset...", null, (s, e) => btnPresetPixInsight.PerformClick()));
            var mStack = new ToolStripMenuItem("&Stacker", null,
                new ToolStripMenuItem("Re-stack &Current Session", null, async (s, e) => await RestackAsync(false)),
                new ToolStripMenuItem("Re-stack &All Object Sessions", null, async (s, e) => await RestackAsync(true)),
                new ToolStripMenuItem("Stack &Folder...", null, async (s, e) => await StackFolderAsync()), new ToolStripSeparator(), new ToolStripMenuItem("&GraXpert / Background Extraction...", null, (s, e) => OpenGraXpertTool()) { ShortcutKeys = Keys.Control | Keys.E }, new ToolStripMenuItem("&Photometric Color Calibration...", null, (s, e) => OpenSpccTool()) { ShortcutKeys = Keys.Control | Keys.P }, new ToolStripMenuItem("&Histogram Transformation...", null, (s, e) => OpenHistogramTool()) { ShortcutKeys = Keys.Control | Keys.H }, new ToolStripMenuItem("&Curves Transformation...", null, (s, e) => OpenCurvesTool()) { ShortcutKeys = Keys.Control | Keys.U }, new ToolStripMenuItem("Color &Saturation...", null, (s, e) => OpenSaturationTool()) { ShortcutKeys = Keys.Control | Keys.Shift | Keys.S }, new ToolStripMenuItem("False &Hubble Palette (SHO / HOO / Foraxx)...", null, (s, e) => OpenHubbleTool()) { ShortcutKeys = Keys.Control | Keys.Shift | Keys.H }, new ToolStripMenuItem("SC&NR (Remove Green/Color Cast)...", null, (s, e) => OpenScnrTool()) { ShortcutKeys = Keys.Control | Keys.G }, new ToolStripMenuItem("&Invert Image (Commit Layer)", null, (s, e) => { FitsImageRenderer.ActiveAdjust.CommitInvertLayer(); RefreshViewerWithAdjustments(); }) { ShortcutKeys = Keys.Control | Keys.I },                 new ToolStripMenuItem("Reset All &Image Adjustments", null, (s, e) => { FitsImageRenderer.ActiveAdjust.ResetAll(); RefreshViewerWithAdjustments(); }),
                new ToolStripMenuItem("&BlurXTerminator (Deconvolution)...", null, (s, e) => OpenBxtTool()) { ShortcutKeys = Keys.Control | Keys.B }, new ToolStripMenuItem("&NoiseXTerminator (Denoise)...", null, (s, e) => OpenNxtTool()) { ShortcutKeys = Keys.Control | Keys.Shift | Keys.N }, new ToolStripMenuItem("Star &Separation && Recombination...", null, (s, e) => OpenStarBlendTool()) { ShortcutKeys = Keys.Control | Keys.R },
                new ToolStripSeparator(),
                new ToolStripMenuItem("Cycle Stretch (&STF / STF+ / STF++)", null, (s, e) => btnStretchBoost.PerformClick()) { ShortcutKeys = Keys.F5 },
                new ToolStripMenuItem("&Reset Live Stack Buffer", null, (s, e) => btnResetStack.PerformClick()));
            mnuOptFetchLogsStop = new ToolStripMenuItem("Download ASIAIR/Seestar session logs on Stop") { CheckOnClick = true };
            mnuOptAutoSaveLog = new ToolStripMenuItem("Auto-save App Log to object Logs folder on Stop") { CheckOnClick = true, Checked = _settings.AutoSaveAppLogOnStop };
            mnuOptFetchLogsStop.CheckedChanged += (s, e) => { if (!_isLoadingUI) chkFetchLogsOnStop.Checked = mnuOptFetchLogsStop.Checked; };
            mnuNightColor = new ToolStripMenuItem("Night: show preview in true color") { CheckOnClick = true, Checked = _settings.NightTrueColor };
            mnuNightScreen = new ToolStripMenuItem("Night: turn the whole screen red") { CheckOnClick = true, Checked = _settings.NightWholeScreen };
            mnuNightColor.CheckedChanged += (s, e) => { _settings.NightTrueColor = mnuNightColor.Checked; SaveSettings(); ShowViewerImage(); };
            mnuNightScreen.CheckedChanged += (s, e) => { _settings.NightWholeScreen = mnuNightScreen.Checked; SaveSettings(); Night.WholeScreen = mnuNightScreen.Checked; };
            Night.WholeScreen = _settings.NightWholeScreen;
            mnuOptAutoSaveLog.CheckedChanged += (s, e) => { if (!_isLoadingUI) chkAutoSaveAppLog.Checked = mnuOptAutoSaveLog.Checked; };
                        var mOpts = new ToolStripMenuItem("&Options", null, mnuOptFetchLogsStop, mnuOptAutoSaveLog, new ToolStripSeparator(), mnuNightColor, mnuNightScreen);
            mOpts.DropDownItems.Add(new ToolStripSeparator());
            var mSky = new ToolStripMenuItem("&Clouds and Obstructions"); mOpts.DropDownItems.Add(mSky);
            string[] skyNames = { "Off", "Relaxed: only frames that are almost lost", "Normal (recommended)", "Strict: thin clouds too" };
            for (int k = 0; k < skyNames.Length; k++)
            {
                int kk = k; var it = new ToolStripMenuItem(skyNames[k]) { Checked = _settings.SkyCheckLevel == k };
                it.Click += (s, e) => { _settings.SkyCheckLevel = kk; SaveSettings(); for (int q = 0; q < mSky.DropDownItems.Count; q++) ((ToolStripMenuItem)mSky.DropDownItems[q]).Checked = q == kk; };
                mSky.DropDownItems.Add(it);
            }
            var mHelp = new ToolStripMenuItem("&Help", null,
                new ToolStripMenuItem("Open Complete &User Guide...", null, (s, e) => ShowUserGuide("overview")) { ShortcutKeys = Keys.F1 }, new ToolStripMenuItem("Run Interactive &Guided Tour...", null, (s, e) => RunGuidedTour(false)),
                new ToolStripMenuItem("&Tips && Tricks (ASIAIR, Seestar, Siril && PixInsight)...", null, (s, e) => ShowTipsAndTricksDialog()),
                new ToolStripMenuItem("&Keyboard Shortcuts && Controls...", null, (s, e) => ShowShortcutsDialog()),
                new ToolStripSeparator(),
                new ToolStripMenuItem("What's &New...", null, (s, e) => Launch.ShowNews(this)), new ToolStripMenuItem("&License Agreement...", null, (s, e) => Launch.ShowLicense(this, false)),
                new ToolStripMenuItem("Check for &Updates...", null, async (s, e) => await CheckForUpdatesAsync(true)),
                new ToolStripMenuItem("&About AstroPull", null, (s, e) => NightBox.Show(this, "AstroPull v1.2.1\nFor ASIAIR, Seestar and N.I.N.A.\n\n  Simultaneous multi-rig live SMB downloader\n  Real-time Dark/Flat calibration & full-resolution star-aligned live stacking\n  Automatic FITS integrity verification & 16-bit linear FITS export", "About", MessageBoxButtons.OK, MessageBoxIcon.Information)));

                        btnTopDarkMode = new ToolStripButton(_settings.DarkMode ? "Day Mode" : "Night Mode") { Alignment = ToolStripItemAlignment.Right, DisplayStyle = ToolStripItemDisplayStyle.Text, Padding = new Padding(4, 0, 8, 0), Font = new Font("Segoe UI", 9.0f, FontStyle.Bold) };
            btnTopDarkMode.Click += (s, e) => SetDarkMode(!_settings.DarkMode);
                        var bmpHelp = HelpIcon(_settings.DarkMode);
            btnTopHelp = new ToolStripButton(bmpHelp) { Alignment = ToolStripItemAlignment.Right, DisplayStyle = ToolStripItemDisplayStyle.Image, ToolTipText = "Open Complete User Guide & Reference (F1)", Margin = new Padding(4, 1, 4, 1) };
            btnTopHelp.Click += (s, e) => ShowUserGuide("overview");
            menuMain.Items.AddRange(new ToolStripItem[] { mFile, mRigs, mTools, mStack, mOpts, mHelp, btnTopHelp, btnTopDarkMode });
            MainMenuStrip = menuMain;
            Controls.Add(menuMain);

            pnlNewDeviceBanner = new Panel { Dock = DockStyle.Top, Height = 32, BackColor = Color.FromArgb(225, 245, 228), Visible = false };
            lblNewDeviceText = new Label { Location = new Point(12, 7), AutoSize = true, Font = new Font("Segoe UI", 9.25f, FontStyle.Bold), ForeColor = Color.FromArgb(20, 90, 35) };
            btnJoinNewDevice = new Button { Text = "+ Join Live Session", Size = new Size(134, 24), BackColor = Color.FromArgb(30, 140, 55), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
            btnIgnoreNewDevice = new Button { Text = "Ignore", Size = new Size(64, 24) };
            pnlNewDeviceBanner.Resize += (s, e) => {
                btnIgnoreNewDevice.Location = new Point(pnlNewDeviceBanner.Width - 74, 4);
                btnJoinNewDevice.Location = new Point(pnlNewDeviceBanner.Width - 214, 4);
            };
            btnJoinNewDevice.Click += async (s, e) => { if (_pendingDiscoveredDevice != null) await HotAddRigToLiveSessionAsync(_pendingDiscoveredDevice); };
            btnIgnoreNewDevice.Click += (s, e) => { if (_pendingDiscoveredDevice != null) { _dismissedHosts.Add(_pendingDiscoveredDevice.Address); _dismissedHosts.Add(SmbConnector.GetServerRoot(_pendingDiscoveredDevice.SharePath).TrimStart('\\')); } ShowBanner(false); };
            pnlNewDeviceBanner.Controls.AddRange(new Control[] { lblNewDeviceText, btnJoinNewDevice, btnIgnoreNewDevice });
            Controls.Add(pnlNewDeviceBanner);

            var grpRigSelect = new GroupBox
            {
                Text = "Active Rig / Device Profile && Mode (All configured rigs run simultaneously on Start)",
                Location = new Point(14, 10),
                Size = new Size(595, 84)
            };

            cmbRigs = new ComboBox
            {
                Location = new Point(12, 21),
                Size = new Size(285, 25),
                DropDownStyle = ComboBoxStyle.DropDownList
            };
            btnAddRig = new Button { Text = "+ Add Rig", Location = new Point(485, 19), Size = new Size(96, 28) };
            
            

            var lblMode = new Label { Text = "Device Mode:", Location = new Point(12, 55), AutoSize = true };
            rbAsiairMode = new RadioButton { Text = "ASIAIR Mode", Location = new Point(108, 53), AutoSize = true, Checked = true };
            rbSeestarMode = new RadioButton { Text = "Seestar Mode", Location = new Point(235, 53), AutoSize = true };
            rbNinaMode = new RadioButton { Text = "N.I.N.A. PC", Location = new Point(366, 53), AutoSize = true };

            grpRigSelect.Controls.AddRange(new Control[] { cmbRigs, btnAddRig, lblMode, rbAsiairMode, rbSeestarMode, rbNinaMode });
            Controls.Add(grpRigSelect);

            grpPaths = new GroupBox
            {
                Text = "Selected Rig Paths, Login && Telescope Name",
                Location = new Point(14, 98),
                Size = new Size(595, 148)
            };

            var lblSrc = new Label { Text = "Device Network Path (e.g., \\\\ASIAIR, \\\\Seestar or a N.I.N.A. PC):", Location = new Point(12, 20), AutoSize = true };
            txtNetworkPath = new TextBox { Location = new Point(12, 39), Size = new Size(355, 24) };
            btnLoginConnect = new Button { Text = "Login / Connect...", Location = new Point(373, 37), Size = new Size(122, 27) };
            btnBrowseSource = new Button { Text = "Browse...", Location = new Point(501, 37), Size = new Size(80, 27) };

            var lblDst = new Label { Text = "Destination Folder for This Rig:", Location = new Point(12, 70), AutoSize = true };
            txtDestPath = new TextBox { Location = new Point(12, 89), Size = new Size(483, 24) };
            btnBrowseDest = new Button { Text = "Folder...", Location = new Point(501, 87), Size = new Size(80, 27) };

            chkUseTelescope = new CheckBox { Text = "Categorize under custom Telescope / Rig subfolder:", Location = new Point(12, 120), AutoSize = true };
            txtTelescopeName = new TextBox { Location = new Point(345, 117), Size = new Size(236, 24) };

            grpPaths.Controls.AddRange(new Control[]
            {
                lblSrc, txtNetworkPath, btnLoginConnect, btnBrowseSource,
                lblDst, txtDestPath, btnBrowseDest,
                chkUseTelescope, txtTelescopeName
            });
            Controls.Add(grpPaths);

            grpCal = new GroupBox
            {
                Text = "Live Preview Calibration (Optional - Raw FITS remain untouched for PixInsight)",
                Location = new Point(14, 250),
                Size = new Size(595, 82)
            };

            var lblDark = new Label { Text = "Master Dark:", Location = new Point(12, 24), AutoSize = true };
            txtMasterDark = new TextBox { Location = new Point(98, 21), Size = new Size(375, 24), ReadOnly = true };
            btnBrowseDark = new Button { Text = "File...", Location = new Point(479, 19), Size = new Size(64, 27) };
            btnClearDark = new Button { Text = "X", Location = new Point(547, 19), Size = new Size(34, 27) };

            var lblFlat = new Label { Text = "Master Flat:", Location = new Point(12, 53), AutoSize = true };
            txtMasterFlat = new TextBox { Location = new Point(98, 50), Size = new Size(305, 24), ReadOnly = true };
            btnBrowseFlatFile = new Button { Text = "File...", Location = new Point(409, 48), Size = new Size(64, 27) };
            btnBrowseFlatDir = new Button { Text = "Folder...", Location = new Point(477, 48), Size = new Size(66, 27) };
            btnClearFlat = new Button { Text = "X", Location = new Point(547, 48), Size = new Size(34, 27) };

            grpCal.Controls.AddRange(new Control[]
            {
                lblDark, txtMasterDark, btnBrowseDark, btnClearDark,
                lblFlat, txtMasterFlat, btnBrowseFlatFile, btnBrowseFlatDir, btnClearFlat
            });
            Controls.Add(grpCal);

            grpCapture = new GroupBox
            {
                Text = "File Types && Session Options (Per Rig)",
                Location = new Point(14, 336),
                Size = new Size(595, 102)
            };

            chkDownloadSubs = new CheckBox { Text = "Individual Sub-frames (.fit)", Location = new Point(12, 20), AutoSize = true };
            chkDownloadStacked = new CheckBox { Text = "Live-Stacked FITS (Stacked_*.fit)", Location = new Point(215, 20), AutoSize = true };
            chkDownloadJpg = new CheckBox { Text = "JPG/PNG Previews", Location = new Point(445, 20), AutoSize = true };

            chkIncludeExisting = new CheckBox { Text = "Download existing files on device at Start (uncheck for new subs only)", Location = new Point(12, 45), AutoSize = true };
            chkFetchLogsOnStop = new CheckBox { Text = "Download ASIAIR/Seestar session logs on Stop", Location = new Point(12, 68), AutoSize = true };

            grpCapture.Controls.AddRange(new Control[]
            {
                chkDownloadSubs, chkDownloadStacked, chkDownloadJpg,
                chkIncludeExisting, chkFetchLogsOnStop
            });
            Controls.Add(grpCapture);
            grpFolders = new GroupBox
            {
                Text = "Subfolder Structure && Workflow Presets (Per Rig)",
                Location = new Point(14, 442),
                Size = new Size(595, 140)
            };

            btnPresetSiril = new Button { Text = "Siril Ready", Location = new Point(12, 18), Size = new Size(98, 25) };
            btnPresetPixInsight = new Button { Text = "PixInsight (WBPP)", Location = new Point(116, 18), Size = new Size(132, 25) };
            

            chkObjFolder = new CheckBox { Text = "Create [Object] folder", Location = new Point(12, 46), AutoSize = true };
            chkProjTree = new CheckBox { Text = "PixInsight [Frames/Stacked]", Location = new Point(172, 46), AutoSize = true };
            chkSirilLayout = new CheckBox { Text = "Siril [Frames/lights, darks, flats...]", Location = new Point(365, 46), AutoSize = true };
            chkMakeLights = new CheckBox { Text = "Lights", Location = new Point(12, 69), AutoSize = true };
            chkLightsFilter = new CheckBox { Text = "By Filter", Location = new Point(82, 69), AutoSize = true };
            chkLightsExp = new CheckBox { Text = "By Exposure", Location = new Point(165, 69), AutoSize = true };
            chkGroupByNight = new CheckBox { Text = "By Night (Night_1, Night_2...)", Location = new Point(275, 69), AutoSize = true };
            chkMakeFlats = new CheckBox { Text = "Flats", Location = new Point(12, 92), AutoSize = true };
            chkFlatsFilter = new CheckBox { Text = "By Filter", Location = new Point(82, 92), AutoSize = true };
            chkFlatsNight = new CheckBox { Text = "By Night (same numbers as Lights)", Location = new Point(275, 92), AutoSize = true };
            chkMakeDarks = new CheckBox { Text = "Darks", Location = new Point(12, 114), AutoSize = true };
            chkDarksExp = new CheckBox { Text = "Sort by Exposure", Location = new Point(172, 114), AutoSize = true };
            chkMakeBiases = new CheckBox { Text = "Biases folder", Location = new Point(365, 114), AutoSize = true };

            grpFolders.Controls.AddRange(new Control[]
            {
                btnPresetSiril, btnPresetPixInsight,
                chkObjFolder, chkProjTree, chkSirilLayout,
                chkMakeLights, chkLightsFilter, chkLightsExp, chkGroupByNight,
                chkMakeFlats, chkFlatsFilter, chkFlatsNight,
                chkMakeDarks, chkDarksExp,
                chkMakeBiases
            });
            Controls.Add(grpFolders);

            lblPoll = new Label { Text = "Poll every:", Location = new Point(14, 592), AutoSize = true };
            btnReviewBad = new Button { Text = "Review Bad Frames...", Location = new Point(451, 587), Size = new Size(158, 27) }; btnReviewBad.Click += (s, e) => ShowReviewFrames(); Controls.Add(btnReviewBad); btnBlink = new Button { Text = "Blink && Grade...", Location = new Point(318, 587), Size = new Size(127, 27) }; btnBlink.Click += async (s, e) => await PickAndBlinkAsync(); Controls.Add(btnBlink);
            numPoll = new NumericUpDown { Location = new Point(86, 589), Size = new Size(46, 24), Minimum = 3, Maximum = 120, Value = _settings.PollSeconds };
            lblSec = new Label { Text = "sec", Location = new Point(135, 592), AutoSize = true };

            chkAutoSaveAppLog = new CheckBox { Text = "Auto-save App Log", Location = new Point(164, 591), Checked = _settings.AutoSaveAppLogOnStop, AutoSize = true };
            
            

            btnStart = new Button
            {
                Text = "Start Live Monitoring (All Rigs)",
                Location = new Point(14, 620),
                Size = new Size(293, 36),
                BackColor = Color.FromArgb(0, 120, 215),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat
            };

            btnStop = new Button
            {
                Text = "Stop Monitoring",
                Location = new Point(316, 620),
                Size = new Size(293, 36),
                Enabled = false
            };

            lblStatus = new Label
            {
                Text = "Status: Idle (0 files downloaded)",
                ForeColor = Color.FromArgb(0, 102, 204),
                Location = new Point(14, 662),
                AutoSize = true
            };

            lstLog = new ListBox
            {
                Location = new Point(14, 683),
                Size = new Size(595, 120),
                Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left,
                HorizontalScrollbar = true,
                DisplayMember = "DisplayText"
            };

            Controls.AddRange(new Control[]
            {
                lblPoll, numPoll, lblSec, chkAutoSaveAppLog,
                btnStart, btnStop, lblStatus, lstLog
            });

            var grpViewer = new GroupBox
            {
                Text = "Live Calibrated, Star-Aligned && Auto-Stretched Preview (Click any log entry to inspect)",
                Location = new Point(622, 10),
                Size = new Size(724, 793),
                Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right
            };

            var lblFeed = new Label { Text = "Feed:", Location = new Point(10, 25), AutoSize = true };
            cmbViewerFeed = new ComboBox
            {
                Location = new Point(48, 21),
                Size = new Size(98, 25),
                DropDownStyle = ComboBoxStyle.DropDownList
            };

            chkLiveStackMode = new CheckBox
            {
                Text = "Live Stack",
                Location = new Point(152, 24),
                Checked = _settings.LiveStackMode,
                AutoSize = true
            };

            chkAutoCrop = new CheckBox
            {
                Text = "Auto-Crop",
                Location = new Point(238, 24),
                Checked = _settings.AutoCropStack,
                AutoSize = true
            };

            btnResetStack = new Button { Text = "Reset", Location = new Point(326, 20), Size = new Size(52, 27) };
            btnRestack = new Button { Text = "Re-stack...", Location = new Point(381, 20), Size = new Size(82, 27) };
            mnuRestack = new ContextMenuStrip();
            mnuRestack.Items.Add("Re-stack Current Session (apply new calibration)");
            mnuRestack.Items.Add("Re-stack All Object Sessions (include previous nights)");
            mnuRestack.Items.Add(new ToolStripSeparator());
            mnuRestack.Items.Add("Stack Folder...");
            mnuRestack.Items.Add("Build Color From All Saved Filters (this object)");

            chkAutoStretch = new CheckBox
            {
                Text = "",
                Location = new Point(467, 24),
                Checked = _settings.AutoStretchViewer,
                AutoSize = true
            };

            string[] boostLabels = { "STF", "STF+", "STF++" };
            int initBoost = Math.Max(0, Math.Min(2, _settings.StretchBoost));
            btnStretchBoost = new Button
            {
                Text = boostLabels[initBoost],
                Location = new Point(484, 20),
                Size = new Size(60, 27),
                Enabled = _settings.AutoStretchViewer
            };

            btnZoomToggle = new Button { Text = "Fit", Location = new Point(547, 20), Size = new Size(36, 27) };
            btnOpenExternal = new Button { Text = "Open...", Location = new Point(586, 20), Size = new Size(64, 27) };
            btnSavePreview = new Button { Text = "Save...", Location = new Point(653, 20), Size = new Size(62, 27) };

            lblImageInfo = new Label
            {
                Text = "No image loaded yet. Waiting for new sub or click 'Open...'",
                ForeColor = Color.DimGray,
                Location = new Point(12, 53),
                Size = new Size(548, 20),
                Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right
            };

            lblViewBlack = new Label { Text = "Black point: 0", Location = new Point(10, 81), Size = new Size(102, 18) };
            trkViewBlack = new AstroSlider { Location = new Point(112, 77), Size = new Size(190, 26), Minimum = 0, Maximum = 100, DefaultValue = 0 };
            lblViewBright = new Label { Text = "Brightness: 0", Location = new Point(312, 81), Size = new Size(102, 18) };
            trkViewBright = new AstroSlider { Location = new Point(414, 77), Size = new Size(190, 26), Minimum = -100, Maximum = 100, DefaultValue = 0 };
            btnViewReset = new Button { Text = "Reset View", Location = new Point(612, 76), Size = new Size(100, 27), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            EventHandler viewChanged = (s, e) =>
            {
                var adj = FitsImageRenderer.ActiveAdjust;
                adj.ViewBlack = trkViewBlack.Value / 200f;
                adj.ViewBright = trkViewBright.Value / 100f;
                lblViewBlack.Text = "Black point: " + trkViewBlack.Value;
                lblViewBright.Text = "Brightness: " + (trkViewBright.Value > 0 ? "+" : "") + trkViewBright.Value;
                RefreshViewerWithAdjustments();
            };
            trkViewBlack.ValueChanged += viewChanged; trkViewBright.ValueChanged += viewChanged;
            btnViewReset.Click += (s, e) => { trkViewBlack.Value = 0; trkViewBright.Value = 0; };

            lblColor = new Label { Text = "Color:", Location = new Point(566, 53), AutoSize = true, Anchor = AnchorStyles.Top | AnchorStyles.Right };
            cmbColorMode = new ComboBox
            {
                Location = new Point(612, 49),
                Size = new Size(100, 25),
                DropDownStyle = ComboBoxStyle.DropDownList,
                Anchor = AnchorStyles.Top | AnchorStyles.Right
            };
            cmbColorMode.Items.AddRange(new object[] { "Off (mono)", "RGB", "SHO", "HOO" });
            cmbColorMode.SelectedIndex = 0;

            pnlImageHost = new Panel
            {
                Location = new Point(12, 106),
                Size = new Size(700, 674),
                Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right,
                BackColor = Color.FromArgb(18, 18, 22),
                BorderStyle = BorderStyle.FixedSingle,
                AutoScroll = false
            };

            picPreview = new PictureBox
            {
                Location = new Point(0, 0),
                Size = new Size(698, 702),
                SizeMode = PictureBoxSizeMode.Zoom,
                BackColor = Color.FromArgb(18, 18, 22)
            };

                        pnlImageHost.Resize += (s, e) =>
            {
                if (_fitToWindow)
                {
                    picPreview.Size = pnlImageHost.ClientSize;
                    if (picPreview.Image != null)
                        _zoomLevel = Math.Min((float)pnlImageHost.ClientSize.Width / picPreview.Image.Width,
                                              (float)pnlImageHost.ClientSize.Height / picPreview.Image.Height);
                }
            };


            pnlImageHost.Controls.Add(picPreview);
            grpViewer.Controls.AddRange(new Control[]
            {
                lblFeed, cmbViewerFeed, chkLiveStackMode, chkAutoCrop, btnResetStack, btnRestack,
                chkAutoStretch, btnStretchBoost, btnZoomToggle, btnOpenExternal, btnSavePreview, lblImageInfo, lblColor, cmbColorMode,
                lblViewBlack, trkViewBlack, lblViewBright, trkViewBright, btnViewReset, pnlImageHost
            });
            Controls.Add(grpViewer);

            _pollTimer = new System.Windows.Forms.Timer();
            _pollTimer.Tick += async (s, e) => await PollAllRigsAsync();

            SetupTooltips();
            SetupMenuTips();
            WireEvents();
        }



        private void SetupTooltips()
        {
            _toolTip = new NightTip();

            // Rig Profile & Device Mode
            _toolTip.Set(cmbRigs, "Switch between your configured rigs (e.g., ASIAIR and Seestar) to edit each rig's settings.\nAll configured rigs with a Destination Folder will be monitored simultaneously when you click Start.");
            _toolTip.Set(btnAddRig, "Add another ASIAIR or Seestar rig profile to monitor simultaneously.");
            _toolTip.Set(rbAsiairMode, "Full ASIAIR & dedicated astro-camera mode: shows Master Dark/Flat calibration, presets, filter sorting, and Darks/Flats/Biases folders.");
            _toolTip.Set(rbNinaMode, "Watches the image folder shared by a PC running N.I.N.A. (FITS or XISF).\nUse Rigs > Add N.I.N.A. PC... to set one up.");
            _toolTip.Set(rbSeestarMode, "Simplified Seestar mode: hides calibration frames, filter sorting, and Darks/Flats/Biases options.");

            // Paths & Login
            _toolTip.Set(txtNetworkPath, "Enter the UNC path to your device (e.g., \\\\ASIAIR, \\\\Seestar, or \\\\10.0.0.1).");
            _toolTip.Set(btnLoginConnect, "Open the built-in SMB login dialog to authenticate with your ASIAIR or Seestar\nand optionally save your password securely so future sessions connect automatically.");
            _toolTip.Set(btnBrowseSource, "Browse to your ASIAIR or Seestar image folder.");
            _toolTip.Set(txtDestPath, "Root folder where downloaded files from this rig will be saved and organized.");
            _toolTip.Set(btnBrowseDest, "Choose the destination folder for this rig.");
            _toolTip.Set(chkUseTelescope, "Checked: Places files inside a custom Telescope/Rig subfolder (e.g., [Object]\\[TelescopeName]\\Frames\\...).");
            _toolTip.Set(txtTelescopeName, "Enter a custom telescope or camera label (e.g., RedCat51, ASI533MM, SeestarS50).");

            // Calibration
            _toolTip.Set(txtMasterDark, "Optional Master Dark (.fit/.fits/.xisf) subtracted from live previews & stacks. You can also drag-and-drop a file here.\nRaw downloaded subs remain completely untouched.");
            _toolTip.Set(btnBrowseDark, "Select a pre-stacked Master Dark (.fit/.fits/.xisf) file for this rig.");
            _toolTip.Set(btnClearDark, "Clear the selected Master Dark.");
            _toolTip.Set(txtMasterFlat, "Optional Master Flat (.fit/.fits/.xisf) file OR folder of Master Flats (auto-matches filter name like Ha, OIII, SII, LRGB).\nYou can also drag-and-drop a file or folder here.");
            _toolTip.Set(btnBrowseFlatFile, "Select a single calibrated Master Flat (.fit/.fits/.xisf) file.");
            _toolTip.Set(btnBrowseFlatDir, "Select a folder containing multiple Master Flats named by filter.");
            _toolTip.Set(btnClearFlat, "Clear the selected Master Flat or folder.");

            // File Types & Session Options
            _toolTip.Set(chkDownloadSubs, "Download individual raw sub-exposure FITS frames (.fit / .fits / .fts).");
            _toolTip.Set(chkDownloadStacked, "Download live-stacked FITS files (such as Seestar's Stacked_*.fit files).");
            _toolTip.Set(chkDownloadJpg, "Download JPG/PNG preview images generated by the ASIAIR or Seestar.");
            _toolTip.Set(chkIncludeExisting, "Checked: Downloads all existing files already on the device when monitoring starts (skipping files already in Destination).\nUnchecked: Indexes existing files and only downloads NEW frames captured after Start.");
            _toolTip.Set(chkFetchLogsOnStop, "Automatically copies Autorun_Log and PHD2_GuideLog files from the device into your project's Logs folder when Stop is clicked.");

            // Subfolder Structure & Workflow Presets
            // Subfolder Structure & Workflow Presets
            _toolTip.Set(btnBlink, "Shows your light frames one after another, stretched, and grades each one by star size, star shape, clouds, trails and sky brightness. You choose which frames to move out.");
            _toolTip.Set(btnReviewBad, "Shows the frames that were set aside as cloudy, blocked or damaged, one at a time and stretched. You choose which to keep and which go to the Recycle Bin.");
            _toolTip.Set(btnPresetSiril, "One-click Siril layout: puts lights, darks, flats, biases and process inside [Frames], optionally migrates existing subs, and prompts before removing old empty folders.");
            _toolTip.Set(btnPresetPixInsight, "One-click PixInsight WBPP layout: creates [Frames/Stacked] with Lights sorted into <Filter>\\Night_1\\<Exposure> and Flats into <Filter>\\Night_1, optionally migrates existing subs, and prompts before removing old empty folders.");
            _toolTip.Set(chkObjFolder, "Creates a top-level folder named after the FITS OBJECT header (e.g., M 42, IC 417).");
            _toolTip.Set(chkProjTree, "Organizes files into [Frames] and [Stacked] subfolders (recommended for PixInsight WBPP).");
            _toolTip.Set(chkSirilLayout, "Puts lights, darks, flats, biases and process inside the Frames folder. In Siril, set the working folder to Frames so its built-in scripts find them.");
            _toolTip.Set(chkMakeLights, "Creates and populates the Lights folder.");
            _toolTip.Set(chkLightsFilter, "Sorts Light frames into subfolders by filter name (e.g., Ha, OIII, SII, L, R, G, B) above Night subfolders.");
            _toolTip.Set(chkLightsExp, "Sorts Light frames into subfolders by exposure duration (e.g., 300s, 180s, 10s). With By Night on, they go inside each night folder.");
            _toolTip.Set(chkGroupByNight, "Groups Light frames into sequential Night_1, Night_2, Night_3... subfolders inside each Filter folder using a Noon-to-Noon cutoff.");
            _toolTip.Set(chkMakeFlats, "Creates and populates the Flats folder.");
            _toolTip.Set(chkFlatsFilter, "Sorts Flat frames into subfolders by filter.");
            _toolTip.Set(chkFlatsNight, "Groups Flat frames into Night_1, Night_2... inside each Filter folder. Flats get the same night number as the Lights from that night. Flats taken before noon count as the night before.\nThe numbers match when Lights and Flats use the same By Filter setting.");
            _toolTip.Set(chkMakeDarks, "Creates and populates the Darks folder.");
            _toolTip.Set(chkDarksExp, "Sorts Dark frames and dark flats into subfolders by exposure duration.");
            _toolTip.Set(chkMakeBiases, "Creates and populates the Biases folder.");

            // Polling, Logs & Start/Stop
            _toolTip.Set(lblPoll, "How frequently (in seconds) the app scans your connected rigs for new frames.");
            _toolTip.Set(numPoll, "How frequently (in seconds) the app scans your connected rigs for new frames.");
            _toolTip.Set(chkAutoSaveAppLog, "Automatically saves a timestamped .txt copy of the downloader's activity log into each imaged object's Logs folder when you click Stop.");
            _toolTip.Set(btnStart, "Authenticates saved credentials, indexes existing files, and starts simultaneous live monitoring for all configured rigs.");
            _toolTip.Set(btnStop, "Stops live monitoring, restores normal PC sleep settings, and downloads device session logs if enabled.");
            _toolTip.Set(lblStatus, "Current monitoring status and total files downloaded during this session.");
            _toolTip.Set(lstLog, "Live activity log. Click any downloaded file entry to load it into the preview viewer on the right.");

            // Live Viewer & Stacker
            _toolTip.Set(cmbViewerFeed, "Choose whether the live viewer updates automatically from all rigs or locks onto a specific rig.");
            _toolTip.Set(chkLiveStackMode, "Checked: Star-aligns and averages incoming Light frames into a live stack.\nUnchecked: Shows each individual calibrated sub-frame.");
            foreach (Control c in new Control[] { lblViewBlack, trkViewBlack }) _toolTip.Set(c, "Darkens the sky in the live preview. Drag right until the background looks dark but faint nebula is still visible.\nIt also applies to saved TIFF, PNG and JPG images, but never to FITS files. Double-click to reset.");
            foreach (Control c in new Control[] { lblViewBright, trkViewBright }) _toolTip.Set(c, "Makes the live preview brighter or darker without blowing out the stars.\nIt also applies to saved TIFF, PNG and JPG images, but never to FITS files. Double-click to reset.");
            foreach (Control box in Controls)
            {
                if (!(box is GroupBox)) { if (box == lblSec) _toolTip.Set(box, _toolTip.GetToolTip(numPoll)); continue; }
                foreach (Control c in box.Controls)
                {
                    var lb = c as Label; if (lb == null) continue;
                    Control o = lb.Text.StartsWith("Device Mode") ? rbAsiairMode : lb.Text.StartsWith("Device Network") ? txtNetworkPath : lb.Text.StartsWith("Destination") ? txtDestPath : lb.Text.StartsWith("Master Dark") ? txtMasterDark : lb.Text.StartsWith("Master Flat") ? txtMasterFlat : lb.Text.StartsWith("Feed") ? cmbViewerFeed : (Control)null;
                    if (o == rbAsiairMode) _toolTip.Set(lb, "What kind of device this rig is: an ASIAIR, a Seestar, or a PC running N.I.N.A.");
                    else if (o != null) _toolTip.SetToolTip(lb, _toolTip.GetToolTip(o));
                }
            }
            _toolTip.Set(btnViewReset, "Sets the black point and brightness back to 0.");
            _toolTip.Set(chkAutoStretch, "Checked: brightens the image automatically so faint detail is visible (STF).\nUnchecked: shows the raw image, which looks almost black.");
            _toolTip.Set(btnStretchBoost, "How strongly faint detail is brightened. Click to change it.\nSTF = normal, STF+ = stronger, STF++ = strongest. The shortcut is F5.");
            _toolTip.Set(lblColor, "Combines separate filter stacks from a mono camera into one color image.");
            _toolTip.Set(btnJoinNewDevice, "Adds this device as a new rig and starts downloading from it right away.");
            _toolTip.Set(btnIgnoreNewDevice, "Hides this message. The device is not offered again until you restart AstroPull.");
            _toolTip.Set(lblNewDeviceText, "A device that is not in your rig list was found on the network.");
            _toolTip.Set(cmbColorMode, "Mono cameras: aligns the separate filter stacks and shows them as one color image.\nRGB = Red, Green, Blue. SHO = SII, Ha, OIII. HOO = Ha, OIII, OIII.");
            _toolTip.Set(chkAutoCrop, "Automatically crops out dark/bright drift and dither borders on the live stack preview.");
            _toolTip.Set(btnResetStack, "Clear the current live stack buffer and start fresh from the next incoming sub.");
            _toolTip.Set(btnRestack, "Re-calibrate and re-stack either the current live session or all saved Light frames for this object/filter in Destination.");
            _toolTip.Set(btnZoomToggle, "Toggle between Fit-to-Window view and 100% native pixel inspection (or use Mouse Wheel over the image to zoom smoothly).");
            _toolTip.Set(btnOpenExternal, "Open any local .fit, .fits, .fts, .jpg, or .png file to inspect it in the calibrated/stretched viewer.");
            _toolTip.Set(btnSavePreview, "Save the calibrated, star-aligned stack (or single frame) as a 16-bit linear FITS file for PixInsight/Siril, or as a stretched PNG/JPG.");
            _toolTip.Set(lblImageInfo, "Displays the active frame or stack resolution, sensor mode, filter, exposure, calibration status, and stretch mode.");
            _toolTip.Set(pnlImageHost, "Live preview canvas: Scroll Mouse Wheel to zoom in/out at cursor, Left-Click & Drag to pan when zoomed, or Double-Click to reset to Fit.");
            _toolTip.Set(picPreview, "Live preview canvas: Scroll Mouse Wheel to zoom in/out at cursor, Left-Click & Drag to pan when zoomed, or Double-Click to reset to Fit.");
        }

        private void WireEvents()
        {
            cmbRigs.SelectedIndexChanged += (s, e) =>
            {
                if (_isLoadingUI) return;
                _settings.SelectedRigIndex = cmbRigs.SelectedIndex;
                LoadSelectedRigToUI(); ApplyTheme();
                SaveSettings();
            };

            btnAddRig.Click += (s, e) =>
            {
                string name = PromptForText("Add New Rig Profile", "Enter a name for this rig (e.g., Seestar S50, ASIAIR 2):", "Rig " + (_settings.Rigs.Count + 1));
                if (!string.IsNullOrWhiteSpace(name))
                {
                    _settings.Rigs.Add(new RigProfile { ProfileName = name.Trim(), NetworkPath = "" });
                    _settings.SelectedRigIndex = _settings.Rigs.Count - 1;
                    BindRigList();
                    LoadSelectedRigToUI(); ApplyTheme();
                    SaveSettings();
                }
            };



            btnLoginConnect.Click += (s, e) =>
            {
                var rig = CurrentRig;
                if (rig == null) return;
                string savedPass = CredentialHelper.Decrypt(rig.EncryptedPassword);
                using (var dlg = new LoginDialog(rig.ProfileName, txtNetworkPath.Text.Trim(), rig.Username, savedPass, rig.RememberCredentials))
                {
                    if (dlg.ShowDialog(this) == DialogResult.OK)
                    {
                        txtNetworkPath.Text = dlg.DevicePath;
                        rig.NetworkPath = dlg.DevicePath;
                        rig.RememberCredentials = dlg.RememberCredentials;
                        if (dlg.RememberCredentials)
                        {
                            rig.Username = dlg.Username;
                            rig.EncryptedPassword = CredentialHelper.Encrypt(dlg.Password);
                        }
                        else
                        {
                            rig.Username = "";
                            rig.EncryptedPassword = "";
                        }
                        SaveSettings();
                        AddLog(string.Format("[{0}] Connected and authenticated to {1}", rig.ProfileName, rig.NetworkPath), null, rig.ProfileName, _settings.SelectedRigIndex);
                    }
                }
            };

            btnBrowseSource.Click += (s, e) =>
            {
                string picked = SelectExplorerFolder("Select Device Folder (e.g., \\\\ASIAIR\\EMMC Images)", txtNetworkPath.Text.Trim());
                if (picked != null) txtNetworkPath.Text = picked;
            };

            btnBrowseDest.Click += (s, e) =>
            {
                if (CurrentRig == null) return;
                string picked = SelectExplorerFolder("Select Destination Folder for " + CurrentRig.ProfileName, txtDestPath.Text.Trim());
                if (picked != null) txtDestPath.Text = picked;
            };

                        
                        btnBrowseDark.Click += (s, e) =>
            {
                if (CurrentRig == null) return;
                using (var ofd = new OpenFileDialog { Title = "Select Master Dark (FITS or XISF)", Filter = "Master Calibration Files (*.fit;*.fits;*.fts;*.xisf)|*.fit;*.fits;*.fts;*.xisf|All Files (*.*)|*.*" })
                {
                    if (Night.File(ofd, this) == DialogResult.OK)
                    {
                        txtMasterDark.Text = ofd.FileName;
                        CalibrationCache.Clear();
                        SaveCurrentRigFromUI();
                    }
                }
            };

            btnClearDark.Click += (s, e) =>
            {
                txtMasterDark.Text = "";
                CalibrationCache.Clear();
                SaveCurrentRigFromUI();
            };

            btnBrowseFlatFile.Click += (s, e) =>
            {
                if (CurrentRig == null) return;
                using (var ofd = new OpenFileDialog { Title = "Select Calibrated Master Flat (FITS or XISF)", Filter = "Master Calibration Files (*.fit;*.fits;*.fts;*.xisf)|*.fit;*.fits;*.fts;*.xisf|All Files (*.*)|*.*" })
                {
                    if (Night.File(ofd, this) == DialogResult.OK)
                    {
                        txtMasterFlat.Text = ofd.FileName;
                        CalibrationCache.Clear();
                        SaveCurrentRigFromUI();
                    }
                }
            };

            txtMasterDark.AllowDrop = true;
            txtMasterDark.DragEnter += (s, e) =>
            {
                if (e.Data.GetDataPresent(DataFormats.FileDrop))
                    e.Effect = DragDropEffects.Copy;
            };
            txtMasterDark.DragDrop += (s, e) =>
            {
                string[] dropped = (string[])e.Data.GetData(DataFormats.FileDrop);
                if (dropped != null && dropped.Length > 0 && File.Exists(dropped[0]))
                {
                    string ext = Path.GetExtension(dropped[0]).ToLowerInvariant();
                    if (ext == ".fit" || ext == ".fits" || ext == ".fts" || ext == ".xisf")
                    {
                        txtMasterDark.Text = dropped[0];
                        CalibrationCache.Clear();
                        SaveCurrentRigFromUI();
                    }
                }
            };

            txtMasterFlat.AllowDrop = true;
            txtMasterFlat.DragEnter += (s, e) =>
            {
                if (e.Data.GetDataPresent(DataFormats.FileDrop))
                    e.Effect = DragDropEffects.Copy;
            };
            txtMasterFlat.DragDrop += (s, e) =>
            {
                string[] dropped = (string[])e.Data.GetData(DataFormats.FileDrop);
                if (dropped != null && dropped.Length > 0)
                {
                    string path = dropped[0];
                    string ext = Path.GetExtension(path).ToLowerInvariant();
                    if (Directory.Exists(path) || (File.Exists(path) && (ext == ".fit" || ext == ".fits" || ext == ".fts" || ext == ".xisf")))
                    {
                        txtMasterFlat.Text = path;
                        CalibrationCache.Clear();
                        SaveCurrentRigFromUI();
                    }
                }
            };


            btnBrowseFlatDir.Click += (s, e) =>
            {
                if (CurrentRig == null) return;
                string picked = SelectExplorerFolder("Select Folder of Master Flats (Named by Filter)", txtMasterFlat.Text.Trim());
                if (picked != null)
                {
                    txtMasterFlat.Text = picked;
                    CalibrationCache.Clear();
                    SaveCurrentRigFromUI();
                }
            };

            btnClearFlat.Click += (s, e) =>
            {
                txtMasterFlat.Text = "";
                CalibrationCache.Clear();
                SaveCurrentRigFromUI();
            };

            txtNetworkPath.TextChanged += (s, e) => SaveCurrentRigFromUI();
            txtDestPath.TextChanged += (s, e) => SaveCurrentRigFromUI();
            txtTelescopeName.TextChanged += (s, e) => SaveCurrentRigFromUI();
            rbNinaMode.CheckedChanged += (s, e) => { if (!_isLoadingUI) SaveCurrentRigFromUI(); };
            rbSeestarMode.CheckedChanged += (s, e) =>
            {
                if (_isLoadingUI) return;
                bool isSeestar = rbSeestarMode.Checked;
                var layoutBoxes = new[] { chkProjTree, chkLightsFilter, chkMakeFlats, chkMakeDarks, chkMakeBiases };
                if (!isSeestar && CurrentRig != null && CurrentRig.LayoutBeforeSeestar != null && CurrentRig.LayoutBeforeSeestar.Count == layoutBoxes.Length)
                {
                    var before = CurrentRig.LayoutBeforeSeestar; CurrentRig.LayoutBeforeSeestar = null;
                    _isLoadingUI = true; for (int i = 0; i < layoutBoxes.Length; i++) layoutBoxes[i].Checked = before[i]; _isLoadingUI = false;
                    UpdateSubControlStates();
                }
                if (isSeestar)
                {
                    if (CurrentRig != null) CurrentRig.LayoutBeforeSeestar = layoutBoxes.Select(c => c.Checked).ToList();
                    chkProjTree.Checked = false;
                    chkLightsFilter.Checked = false;
                    chkMakeFlats.Checked = false;
                    chkMakeDarks.Checked = false;
                    chkMakeBiases.Checked = false;
                }
                ApplyDeviceModeLayout(isSeestar);
                SaveCurrentRigFromUI();
            };

            btnPresetSiril.Click += async (s, e) =>
            {
                if (CurrentRig == null) return;
                _isLoadingUI = true;
                chkObjFolder.Checked = true;
                chkSirilLayout.Checked = true;
                chkProjTree.Checked = false;
                chkGroupByNight.Checked = false;
                chkMakeLights.Checked = true;
                chkLightsFilter.Checked = false;
                chkLightsExp.Checked = false;
                chkMakeFlats.Checked = true;
                chkFlatsFilter.Checked = false;
                chkFlatsNight.Checked = false;
                chkMakeDarks.Checked = true;
                chkDarksExp.Checked = false;
                chkMakeBiases.Checked = true;
                _isLoadingUI = false;
                UpdateSubControlStates();
                SaveCurrentRigFromUI();
                AddLog(string.Format("[{0}] Applied Siril Ready preset (in Siril, set the working folder to [Object]\\Frames).", CurrentRig.ProfileName), null, CurrentRig.ProfileName, _settings.SelectedRigIndex);
                await ApplyPresetAndOrganizeAsync("Siril Ready");
            };

            btnPresetPixInsight.Click += async (s, e) =>
            {
                if (CurrentRig == null) return;
                _isLoadingUI = true;
                chkObjFolder.Checked = true;
                chkProjTree.Checked = true;
                chkSirilLayout.Checked = false;
                chkGroupByNight.Checked = true;
                chkMakeLights.Checked = true;
                chkLightsFilter.Checked = true;
                chkLightsExp.Checked = true;
                chkMakeFlats.Checked = true;
                chkFlatsFilter.Checked = true;
                chkFlatsNight.Checked = true;
                chkMakeDarks.Checked = true;
                chkDarksExp.Checked = true;
                chkMakeBiases.Checked = true;
                _isLoadingUI = false;
                UpdateSubControlStates();
                SaveCurrentRigFromUI();
                AddLog(string.Format("[{0}] Applied PixInsight WBPP preset ([Frames/Stacked] + Filter -> Night_1, Night_2... -> Exposure).", CurrentRig.ProfileName), null, CurrentRig.ProfileName, _settings.SelectedRigIndex);
                await ApplyPresetAndOrganizeAsync("PixInsight (WBPP)");
            };



            chkProjTree.CheckedChanged += (s, e) =>
            {
                if (!_isLoadingUI && chkProjTree.Checked) chkSirilLayout.Checked = false;
            };

            chkSirilLayout.CheckedChanged += (s, e) =>
            {
                if (!_isLoadingUI && chkSirilLayout.Checked) chkProjTree.Checked = false;
            };

            foreach (var chk in new[]
            {
                chkUseTelescope, chkDownloadSubs, chkDownloadStacked, chkDownloadJpg,
                chkIncludeExisting, chkFetchLogsOnStop,
                chkObjFolder, chkProjTree, chkSirilLayout, chkGroupByNight,
                chkMakeLights, chkLightsFilter, chkLightsExp,
                chkMakeFlats, chkFlatsFilter, chkFlatsNight, chkMakeDarks, chkDarksExp, chkMakeBiases
            })
            {
                chk.CheckedChanged += (s, e) =>
                {
                    UpdateSubControlStates();
                    SaveCurrentRigFromUI();
                };
            }

            numPoll.ValueChanged += (s, e) => { _settings.PollSeconds = (int)numPoll.Value; SaveSettings(); };
            chkAutoSaveAppLog.CheckedChanged += (s, e) => { _settings.AutoSaveAppLogOnStop = chkAutoSaveAppLog.Checked; SaveSettings(); };



            btnStart.Click += async (s, e) => await StartMonitoringAsync();
            btnStop.Click += async (s, e) => await StopMonitoringAsync();

            lstLog.SelectedIndexChanged += (s, e) =>
            {
                var item = lstLog.SelectedItem as LogFileReference;
                if (item != null && !string.IsNullOrEmpty(item.FilePath) && File.Exists(item.FilePath))
                {
                    DisplaySingleSubInViewer(item.FilePath, item.RigIndex);
                }
            };

            chkLiveStackMode.CheckedChanged += (s, e) =>
            {
                _settings.LiveStackMode = chkLiveStackMode.Checked;
                SaveSettings();
                if (chkLiveStackMode.Checked && !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey))
                {
                    RenderPlanesToViewer(_latestStacksByKey[_currentStackKey], "Live Stack");
                }
                else if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                {
                    DisplaySingleSubInViewer(_currentlyDisplayedFile, _currentlyDisplayedRigIndex);
                }
            };

            chkAutoCrop.CheckedChanged += (s, e) =>
            {
                _settings.AutoCropStack = chkAutoCrop.Checked;
                SaveSettings();
                if (!string.IsNullOrEmpty(_currentStackKey))
                {
                    if (IsColorKey(_currentStackKey)) { var ignored = ShowColorAsync(); return; }
                    var updated = LiveStackerEngine.GetSessionPlanes(_currentStackKey, chkAutoCrop.Checked);
                    if (updated != null)
                    {
                        _latestStacksByKey[_currentStackKey] = updated;
                        if (chkLiveStackMode.Checked)
                            RenderPlanesToViewer(updated, "Live Stack");
                    }
                }
            };

            btnResetStack.Click += (s, e) =>
            {
                if (!string.IsNullOrEmpty(_currentStackKey))
                {
                    if (IsColorKey(_currentStackKey))
                    {
                        // Resetting a color view clears every filter stack behind it
                        string pre = KeyPrefix(_currentStackKey);
                        foreach (string k in new List<string>(_latestStacksByKey.Keys))
                            if (k.StartsWith(pre, StringComparison.OrdinalIgnoreCase)) { LiveStackerEngine.ResetKey(k); _latestStacksByKey.Remove(k); }
                    }
                    LiveStackerEngine.ResetKey(_currentStackKey);
                    _latestStacksByKey.Remove(_currentStackKey);
                    AddLog("Reset live stack buffer for: " + _currentStackKey, null, "", -1);
                }
                else
                {
                    LiveStackerEngine.ResetAll();
                    _latestStacksByKey.Clear();
                    AddLog("Reset all live stack buffers.", null, "", -1);
                }
                lblImageInfo.Text = "Live stack reset. Waiting for next Light frame...";
            };

            btnRestack.Click += (s, e) =>
            {
                mnuRestack.Show(btnRestack, new Point(0, btnRestack.Height));
            };

            mnuRestack.Items[0].Click += async (s, e) => await RestackAsync(false);
            mnuRestack.Items[1].Click += async (s, e) => await RestackAsync(true);
            mnuRestack.Items[3].Click += async (s, e) => await StackFolderAsync();
            mnuRestack.Items[4].Click += async (s, e) =>
            {
                if (ColorMode == null) { NightBox.Show(this, "Choose RGB, SHO or HOO in the Color box above the image first.", "Choose a Color Mode", MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
                await RebuildColorAsync(true);
            };
            cmbColorMode.SelectedIndexChanged += async (s, e) => await OnColorModeChangedAsync();

            chkAutoStretch.CheckedChanged += (s, e) =>
            {
                _settings.AutoStretchViewer = chkAutoStretch.Checked;
                btnStretchBoost.Enabled = chkAutoStretch.Checked;
                SaveSettings();
                if (chkLiveStackMode.Checked && !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey))
                {
                    RenderPlanesToViewer(_latestStacksByKey[_currentStackKey], "Live Stack");
                }
                else if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                {
                    DisplaySingleSubInViewer(_currentlyDisplayedFile, _currentlyDisplayedRigIndex);
                }
            };

            btnStretchBoost.Click += (s, e) =>
            {
                _settings.StretchBoost = (_settings.StretchBoost + 1) % 3;
                string[] boostLabels = { "STF", "STF+", "STF++" };
                btnStretchBoost.Text = boostLabels[_settings.StretchBoost];
                SaveSettings();
                if (chkLiveStackMode.Checked && !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey))
                {
                    RenderPlanesToViewer(_latestStacksByKey[_currentStackKey], "Live Stack");
                }
                else if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                {
                    DisplaySingleSubInViewer(_currentlyDisplayedFile, _currentlyDisplayedRigIndex);
                }
            };


                        btnZoomToggle.Click += (s, e) =>
            {
                if (picPreview.Image == null) return;
                if (_fitToWindow)
                {
                    ApplyViewerZoom(1.0f);
                }
                else
                {
                    float fitScale = Math.Min((float)pnlImageHost.ClientSize.Width / picPreview.Image.Width,
                                              (float)pnlImageHost.ClientSize.Height / picPreview.Image.Height);
                    ApplyViewerZoom(fitScale);
                }
            };

            MouseEventHandler handleViewerWheel = (s, e) =>
            {
                if (picPreview.Image == null) return;
                Point hostPt = pnlImageHost.PointToClient(Cursor.Position);
                if (!pnlImageHost.ClientRectangle.Contains(hostPt)) return;

                float current = _fitToWindow
                    ? Math.Min((float)pnlImageHost.ClientSize.Width / picPreview.Image.Width,
                               (float)pnlImageHost.ClientSize.Height / picPreview.Image.Height)
                    : _zoomLevel;

                float factor = e.Delta > 0 ? 1.25f : (1.0f / 1.25f);
                ApplyViewerZoom(current * factor, hostPt);
            };

            pnlImageHost.MouseWheel += handleViewerWheel;
            picPreview.MouseWheel += handleViewerWheel;

            picPreview.MouseEnter += (s, e) => { pnlImageHost.Focus(); };

            picPreview.MouseDown += (s, e) =>
            {
                if (e.Button == MouseButtons.Left && !_fitToWindow)
                {
                    _isPanning = true;
                    _panStartMouse = Cursor.Position;
                    _panStartScroll = new Point(-pnlImageHost.AutoScrollPosition.X, -pnlImageHost.AutoScrollPosition.Y);
                    picPreview.Cursor = Cursors.SizeAll;
                }
            };

            picPreview.MouseMove += (s, e) =>
            {
                if (_isPanning)
                {
                    int dx = Cursor.Position.X - _panStartMouse.X;
                    int dy = Cursor.Position.Y - _panStartMouse.Y;
                    pnlImageHost.AutoScrollPosition = new Point(
                        Math.Max(0, _panStartScroll.X - dx),
                        Math.Max(0, _panStartScroll.Y - dy));
                }
            };

            picPreview.MouseUp += (s, e) =>
            {
                if (_isPanning)
                {
                    _isPanning = false;
                    picPreview.Cursor = Cursors.Default;
                }
            };

            picPreview.DoubleClick += (s, e) =>
            {
                if (picPreview.Image == null) return;
                float fitScale = Math.Min((float)pnlImageHost.ClientSize.Width / picPreview.Image.Width,
                                          (float)pnlImageHost.ClientSize.Height / picPreview.Image.Height);
                ApplyViewerZoom(fitScale);
            };


            btnOpenExternal.Click += (s, e) =>
            {
                using (var ofd = new OpenFileDialog())
                {
                    ofd.Title = "Open FITS or Image File in Calibrated/Stretched Viewer";
                    ofd.Filter = "Astro & Image Files (*.fit;*.fits;*.fts;*.xisf;*.jpg;*.png)|*.fit;*.fits;*.fts;*.xisf;*.jpg;*.png|All Files (*.*)|*.*";
                    if (Night.File(ofd, this) == DialogResult.OK)
                    {
                        DisplaySingleSubInViewer(ofd.FileName, _settings.SelectedRigIndex);
                    }
                }
            };

            btnSavePreview.Click += async (s, e) =>
            {
                if (picPreview.Image == null)
                {
                    NightBox.Show("No image is currently displayed to save.", "Nothing to Save", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return;
                }

                bool hasActiveStack = chkLiveStackMode.Checked &&
                                      !string.IsNullOrEmpty(_currentStackKey) &&
                                      _latestStacksByKey.ContainsKey(_currentStackKey);

                string stamp = DateTime.Now.ToString("yyyyMMdd_HHmmss");
                string basePrefix = "LiveStack";
                if (!string.IsNullOrEmpty(_currentStackKey))
                    basePrefix = Regex.Replace(_currentStackKey, @"[^a-zA-Z0-9_\-]+", "_").Trim('_');
                else if (!string.IsNullOrEmpty(_currentlyDisplayedFile))
                    basePrefix = Path.GetFileNameWithoutExtension(_currentlyDisplayedFile);

                string defaultExt = hasActiveStack ? ".fit" : ".png";
                string defaultName = basePrefix + "_" + stamp + defaultExt;

                using (var sfd = new SaveFileDialog())
                {
                    sfd.Title = "Save 16-bit Linear FITS Stack or Stretched Preview";
                    sfd.Filter = "16-bit Linear FITS (*.fit)|*.fit|16-bit Processed/Stretched TIFF (*.tif)|*.tif|PNG Image (Processed/Stretched) (*.png)|*.png|JPEG Image (Processed/Stretched) (*.jpg)|*.jpg";
                    sfd.FilterIndex = hasActiveStack ? 1 : 3;
                    sfd.FileName = defaultName;

                    if (Night.File(sfd, this) == DialogResult.OK)
                    {
                        string outPath = sfd.FileName;
                        if (outPath.EndsWith(".tif", StringComparison.OrdinalIgnoreCase) ||
                            outPath.EndsWith(".tiff", StringComparison.OrdinalIgnoreCase))
                        {
                            btnSavePreview.Enabled = false;
                            lblImageInfo.Text = "Saving 16-bit processed TIFF...";
                            try
                            {
                                FitsPlaneData planesToSave = hasActiveStack ? _latestStacksByKey[_currentStackKey] : null;
                                if (planesToSave == null && !string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                                {
                                    string srcFile = _currentlyDisplayedFile; int rIdx = _currentlyDisplayedRigIndex;
                                    string darkPath = (rIdx >= 0 && rIdx < _settings.Rigs.Count) ? _settings.Rigs[rIdx].MasterDarkPath : "";
                                    string flatPath = (rIdx >= 0 && rIdx < _settings.Rigs.Count) ? _settings.Rigs[rIdx].MasterFlatPath : "";
                                    planesToSave = await Task.Run(() => { var p = srcFile.EndsWith(".xisf", StringComparison.OrdinalIgnoreCase) ? XisfImageLoader.LoadXisfPlanes(srcFile) : FitsImageRenderer.LoadFitsPlanes(srcFile); CalibrationCache.ApplyCalibration(p, darkPath, flatPath); return p; });
                                }
                                if (planesToSave == null) { NightBox.Show("No image data available to save."); return; }
                                bool stretch = chkAutoStretch.Checked; int boost = _settings.StretchBoost;
                                await Task.Run(() => FitsImageRenderer.SaveProcessedTiff16(outPath, planesToSave, stretch, boost));
                                AddLog(string.Format("Saved 16-bit processed TIFF ({0}x{1}) to: {2}", planesToSave.Width, planesToSave.Height, outPath), outPath, "", -1);
                                lblImageInfo.Text = "Saved 16-bit processed TIFF: " + Path.GetFileName(outPath);
                            }
                            catch (Exception ex) { NightBox.Show("Failed to save TIFF:\n" + ex.Message, "Save Error"); }
                            finally { btnSavePreview.Enabled = true; }
                        }
                        else if (outPath.EndsWith(".fit", StringComparison.OrdinalIgnoreCase) ||
                            outPath.EndsWith(".fits", StringComparison.OrdinalIgnoreCase))
                        {
                            btnSavePreview.Enabled = false;
                            lblImageInfo.Text = "Saving 16-bit linear FITS...";
                            try
                            {
                                FitsPlaneData planesToSave = null;
                                int frameCount = 1;

                                if (hasActiveStack)
                                {
                                    planesToSave = _latestStacksByKey[_currentStackKey];
                                    frameCount = LiveStackerEngine.GetSessionFiles(_currentStackKey).Count;
                                    if (frameCount < 1) frameCount = 1;
                                }
                                else if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                                {
                                    string srcFile = _currentlyDisplayedFile;
                                    int rIdx = _currentlyDisplayedRigIndex;
                                    string darkPath = (rIdx >= 0 && rIdx < _settings.Rigs.Count) ? _settings.Rigs[rIdx].MasterDarkPath : "";
                                    string flatPath = (rIdx >= 0 && rIdx < _settings.Rigs.Count) ? _settings.Rigs[rIdx].MasterFlatPath : "";

                                    planesToSave = await Task.Run(() =>
                                    {
                                        var p = srcFile.EndsWith(".xisf", StringComparison.OrdinalIgnoreCase)
                                            ? XisfImageLoader.LoadXisfPlanes(srcFile)
                                            : FitsImageRenderer.LoadFitsPlanes(srcFile);
                                        CalibrationCache.ApplyCalibration(p, darkPath, flatPath);
                                        FitsImageRenderer.DespecklePlanes(p);
                                        return p;
                                    });
                                }

                                if (planesToSave == null)
                                {
                                    NightBox.Show("No FITS plane data is available for the currently displayed image.", "Cannot Save FITS", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                                    return;
                                }

                                await Task.Run(() => FitsImageRenderer.SavePlanesToFits16(outPath, planesToSave, frameCount));
                                AddLog(string.Format("Saved 16-bit linear FITS ({0}x{1}, {2} frame(s)) to: {3}", planesToSave.Width, planesToSave.Height, frameCount, outPath), outPath, "", -1);
                                lblImageInfo.Text = "Saved 16-bit linear FITS: " + Path.GetFileName(outPath);
                            }
                            catch (Exception ex)
                            {
                                AddLog("Failed to save FITS: " + ex.Message, null, "", -1);
                                NightBox.Show("Failed to save FITS file:\n" + ex.Message, "Save Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
                            }
                            finally
                            {
                                btnSavePreview.Enabled = true;
                            }
                        }
                        else
                        {
                            var fmt = outPath.EndsWith(".jpg", StringComparison.OrdinalIgnoreCase)
                                ? ImageFormat.Jpeg
                                : ImageFormat.Png;
                            if (fmt == ImageFormat.Jpeg)
                            {
                                var enc = Array.Find(ImageCodecInfo.GetImageEncoders(), x => x.FormatID == ImageFormat.Jpeg.Guid);
                                var ep = new EncoderParameters(1); ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 96L);
                                _trueImage.Save(outPath, enc, ep);
                            }
                            else _trueImage.Save(outPath, fmt);
                            AddLog("Saved preview image to: " + outPath, null, "", -1);
                        }
                    }
                }
            };

            FormClosing += (s, e) =>
            {
                Application.RemoveMessageFilter(this);
                if (_isMonitoring)
                {
                    _isMonitoring = false;
                    _pollTimer.Stop();
                }
                SetThreadExecutionState(0x80000000);
                SaveSettings();
            };

        }

        private void BindRigList()
        {
            _isLoadingUI = true;
            cmbRigs.Items.Clear();
            cmbViewerFeed.Items.Clear();
            cmbViewerFeed.Items.Add("All rigs");

            if (_settings.Rigs.Count == 0)
            {
                cmbRigs.Items.Add("No rigs configured (click '+ Add Rig')");
                cmbRigs.SelectedIndex = 0;
                cmbViewerFeed.SelectedIndex = 0;
                _isLoadingUI = false;
                return;
            }

            for (int i = 0; i < _settings.Rigs.Count; i++)
            {
                string label = string.Format("Rig {0}: {1}", i + 1, _settings.Rigs[i].ProfileName);
                cmbRigs.Items.Add(label);
                cmbViewerFeed.Items.Add(label);
            }

            int idx = Math.Max(0, Math.Min(_settings.SelectedRigIndex, cmbRigs.Items.Count - 1));
            cmbRigs.SelectedIndex = idx;
            if (cmbViewerFeed.SelectedIndex < 0) cmbViewerFeed.SelectedIndex = 0;
            _isLoadingUI = false;
        }

               private void LoadSelectedRigToUI()
        {
            _isLoadingUI = true;
            var r = CurrentRig;
            bool hasRig = (r != null);


            rbAsiairMode.Enabled = hasRig;
            rbSeestarMode.Enabled = hasRig;
            rbNinaMode.Enabled = hasRig;
            txtNetworkPath.Enabled = hasRig && !_isMonitoring;
            btnLoginConnect.Enabled = hasRig && !_isMonitoring;
            btnBrowseSource.Enabled = hasRig && !_isMonitoring;
            txtDestPath.Enabled = hasRig;
            btnBrowseDest.Enabled = hasRig;
            chkUseTelescope.Enabled = hasRig;
            btnBrowseDark.Enabled = hasRig;
            btnClearDark.Enabled = hasRig;
            btnBrowseFlatFile.Enabled = hasRig;
            btnBrowseFlatDir.Enabled = hasRig;
            btnClearFlat.Enabled = hasRig;
            chkDownloadSubs.Enabled = hasRig;
            chkDownloadStacked.Enabled = hasRig;
            chkDownloadJpg.Enabled = hasRig;
            chkIncludeExisting.Enabled = hasRig;
            chkFetchLogsOnStop.Enabled = hasRig;
            chkObjFolder.Enabled = hasRig;
            chkProjTree.Enabled = hasRig;
            chkSirilLayout.Enabled = hasRig;
            chkGroupByNight.Enabled = hasRig;
            chkMakeLights.Enabled = hasRig;
            chkMakeFlats.Enabled = hasRig;
            chkMakeDarks.Enabled = hasRig;
            chkMakeBiases.Enabled = hasRig;

            if (!hasRig)
            {
                rbAsiairMode.Checked = true;
                txtNetworkPath.Text = "";
                txtDestPath.Text = "";
                txtMasterDark.Text = "";
                txtMasterFlat.Text = "";
                chkUseTelescope.Checked = false;
                txtTelescopeName.Text = "";
                chkLightsFilter.Enabled = false;
                chkLightsExp.Enabled = false;
                chkGroupByNight.Enabled = false;
                chkFlatsFilter.Enabled = false;
                chkFlatsNight.Enabled = false;
                chkDarksExp.Enabled = false;
                ApplyDeviceModeLayout(false);
                UpdatePresetButtonHighlights();
                _isLoadingUI = false;
                return;
            }

            rbSeestarMode.Checked = r.IsSeestarMode;
            rbNinaMode.Checked = r.IsNinaMode && !r.IsSeestarMode;
            rbAsiairMode.Checked = !r.IsSeestarMode && !r.IsNinaMode;

            txtNetworkPath.Text = r.NetworkPath ?? "";
            txtDestPath.Text = r.DestPath ?? "";
            txtMasterDark.Text = r.MasterDarkPath ?? "";
            txtMasterFlat.Text = r.MasterFlatPath ?? "";
            chkUseTelescope.Checked = r.UseTelescopeFolder;
            txtTelescopeName.Text = r.TelescopeName ?? "";

            chkDownloadSubs.Checked = r.DownloadSubs;
            chkDownloadStacked.Checked = r.DownloadStackedFits;
            chkDownloadJpg.Checked = r.DownloadJpgPreviews;
            chkIncludeExisting.Checked = r.IncludeExisting;
            chkFetchLogsOnStop.Checked = r.FetchSessionLogsOnStop;
            if (mnuOptFetchLogsStop != null) mnuOptFetchLogsStop.Checked = r.FetchSessionLogsOnStop;

            chkObjFolder.Checked = r.UseObjectFolder;
            chkProjTree.Checked = r.UseProjectTree;
            chkSirilLayout.Checked = r.UseSirilLayout;
            chkGroupByNight.Checked = r.GroupLightsByNight;
            chkMakeLights.Checked = r.MakeLights;
            chkLightsFilter.Checked = r.LightsByFilter;
            chkLightsExp.Checked = r.LightsByExp;
            chkMakeFlats.Checked = r.MakeFlats;
            chkFlatsFilter.Checked = r.FlatsByFilter;
            chkFlatsNight.Checked = r.GroupFlatsByNight;
            chkMakeDarks.Checked = r.MakeDarks;
            chkDarksExp.Checked = r.DarksByExp;
            chkMakeBiases.Checked = r.MakeBiases;

            ApplyDeviceModeLayout(r.IsSeestarMode);
            UpdateSubControlStates();
            _isLoadingUI = false;
        }
        private void SaveCurrentRigFromUI()
        {
            if (_isLoadingUI) return;
            var r = CurrentRig;
            if (r == null) return;
            r.IsSeestarMode = rbSeestarMode.Checked;
            r.IsNinaMode = rbNinaMode.Checked;
            r.NetworkPath = txtNetworkPath.Text.Trim();
            r.DestPath = txtDestPath.Text.Trim();
            r.MasterDarkPath = txtMasterDark.Text.Trim();
            r.MasterFlatPath = txtMasterFlat.Text.Trim();
            r.UseTelescopeFolder = chkUseTelescope.Checked;
            r.TelescopeName = txtTelescopeName.Text.Trim();

            r.DownloadSubs = chkDownloadSubs.Checked;
            r.DownloadStackedFits = chkDownloadStacked.Checked;
            r.DownloadJpgPreviews = chkDownloadJpg.Checked;
            r.IncludeExisting = chkIncludeExisting.Checked;
            r.FetchSessionLogsOnStop = chkFetchLogsOnStop.Checked;

            r.UseObjectFolder = chkObjFolder.Checked;
            r.UseProjectTree = chkProjTree.Checked;
            r.UseSirilLayout = chkSirilLayout.Checked;
            r.GroupLightsByNight = chkGroupByNight.Checked;
            r.MakeLights = chkMakeLights.Checked;
            r.LightsByFilter = chkLightsFilter.Checked;
            r.LightsByExp = chkLightsExp.Checked;
            r.MakeFlats = chkMakeFlats.Checked;
            r.FlatsByFilter = chkFlatsFilter.Checked;
            r.GroupFlatsByNight = chkFlatsNight.Checked;
            r.MakeDarks = chkMakeDarks.Checked;
            r.DarksByExp = chkDarksExp.Checked;
            r.MakeBiases = chkMakeBiases.Checked;

            SaveSettings();
        }

        private void ShowBanner(bool on)
        {
            if (pnlNewDeviceBanner.Visible == on) return;
            int d = on ? 32 : -32;
            pnlNewDeviceBanner.Visible = on;
            foreach (Control c in new Control[] { cmbRigs.Parent, grpPaths, grpCal }) c.Top += d;
            var viewer = pnlImageHost.Parent; viewer.SetBounds(viewer.Left, viewer.Top + d, viewer.Width, viewer.Height - d);
            ApplyDeviceModeLayout(rbSeestarMode.Checked);
        }

        private void ApplyDeviceModeLayout(bool seestarMode)
        {
            grpCal.Visible = !seestarMode;

            btnPresetSiril.Visible = true;
            btnPresetPixInsight.Visible = true;
            chkProjTree.Visible = !seestarMode;
            chkSirilLayout.Visible = !seestarMode;
            chkLightsFilter.Visible = !seestarMode;
            chkMakeFlats.Visible = !seestarMode;
            chkFlatsFilter.Visible = !seestarMode;
            chkFlatsNight.Visible = !seestarMode;
            chkMakeDarks.Visible = !seestarMode;
            chkDarksExp.Visible = !seestarMode;
            chkMakeBiases.Visible = !seestarMode;

            if (seestarMode)
            {
                chkLightsExp.Location = new Point(95, 69);
                chkGroupByNight.Location = new Point(195, 69);
                grpFolders.Size = new Size(595, 98);

                grpCapture.Location = new Point(14, 250);
                grpFolders.Location = new Point(14, 356);

                lblPoll.Location = new Point(14, 466);
                numPoll.Location = new Point(86, 463);
                lblSec.Location = new Point(135, 466);
                chkAutoSaveAppLog.Location = new Point(164, 465); btnReviewBad.Location = new Point(451, 461); btnBlink.Location = new Point(318, 461);



                btnStart.Location = new Point(14, 494);
                btnStop.Location = new Point(316, 494);
                lblStatus.Location = new Point(14, 536);
                lstLog.Location = new Point(14, 557);
                lstLog.Size = new Size(595, ClientSize.Height - 571);
            }
            else
            {
                chkLightsExp.Location = new Point(165, 69);
                chkGroupByNight.Location = new Point(275, 69);
                grpFolders.Size = new Size(595, 140);
                grpCapture.Location = new Point(14, 336);
                grpFolders.Location = new Point(14, 442);

                lblPoll.Location = new Point(14, 592);
                numPoll.Location = new Point(86, 589);
                lblSec.Location = new Point(135, 592);
                chkAutoSaveAppLog.Location = new Point(164, 591); btnReviewBad.Location = new Point(451, 587); btnBlink.Location = new Point(318, 587);



                btnStart.Location = new Point(14, 620);
                btnStop.Location = new Point(316, 620);
                lblStatus.Location = new Point(14, 662);
                lstLog.Location = new Point(14, 683);
                lstLog.Size = new Size(595, ClientSize.Height - 697);
            }
            // The menu bar (and the new-device message, when shown) take up space at the top
            int dy = 26 + (pnlNewDeviceBanner.Visible ? 32 : 0);
            foreach (Control c in new Control[] { grpCapture, grpFolders, lblPoll, numPoll, lblSec, chkAutoSaveAppLog, btnReviewBad, btnBlink, btnStart, btnStop, lblStatus, lstLog }) c.Top += dy;
            lstLog.Height = Math.Max(40, ClientSize.Height - lstLog.Top - 12);
            if (_settings.DarkMode && IsHandleCreated) ApplyTheme();
        }

        private void UpdateSubControlStates()
        {
            txtTelescopeName.Enabled = chkUseTelescope.Checked;
            chkLightsFilter.Enabled = chkMakeLights.Checked;
            chkLightsExp.Enabled = chkMakeLights.Checked;
            chkGroupByNight.Enabled = chkMakeLights.Checked;
            chkFlatsFilter.Enabled = chkMakeFlats.Checked;
            chkFlatsNight.Enabled = chkMakeFlats.Checked;
            chkDarksExp.Enabled = chkMakeDarks.Checked;
            UpdatePresetButtonHighlights();
        }

        private void UpdatePresetButtonHighlights()
        {
            if (btnPresetSiril == null || btnPresetPixInsight == null) return;
            bool dark = _settings.DarkMode;
            bool sirilActive = chkSirilLayout.Checked && !chkProjTree.Checked;
            bool piActive = chkProjTree.Checked && !chkSirilLayout.Checked;

            btnPresetSiril.FlatStyle = (dark || sirilActive) ? FlatStyle.Flat : FlatStyle.Standard;
            btnPresetPixInsight.FlatStyle = (dark || piActive) ? FlatStyle.Flat : FlatStyle.Standard;

            if (dark)
            {
                btnPresetSiril.BackColor = sirilActive ? Color.FromArgb(105, 28, 28) : Color.FromArgb(48, 17, 17);
                btnPresetSiril.ForeColor = Color.FromArgb(224, 56, 56);
                btnPresetSiril.FlatAppearance.BorderColor = Color.FromArgb(110, 28, 28);

                btnPresetPixInsight.BackColor = piActive ? Color.FromArgb(105, 28, 28) : Color.FromArgb(48, 17, 17);
                btnPresetPixInsight.ForeColor = Color.FromArgb(224, 56, 56);
                btnPresetPixInsight.FlatAppearance.BorderColor = Color.FromArgb(110, 28, 28);
            }
            else
            {
                btnPresetSiril.BackColor = sirilActive ? Color.FromArgb(0, 120, 215) : SystemColors.Control;
                btnPresetSiril.ForeColor = sirilActive ? Color.White : SystemColors.ControlText;
                btnPresetPixInsight.BackColor = piActive ? Color.FromArgb(0, 120, 215) : SystemColors.Control;
                btnPresetPixInsight.ForeColor = piActive ? Color.White : SystemColors.ControlText;
            }
        }

        private void LoadSettings()
        {
            _settings = new AppSettings();
            if (File.Exists(_settingsFile))
            {
                try
                {
                    string json = File.ReadAllText(_settingsFile, Encoding.UTF8);
                    var ser = new JavaScriptSerializer();
                    var loaded = ser.Deserialize<AppSettings>(json);
                    if (loaded != null && loaded.Rigs != null)
                        _settings = loaded;
                    // Devices that already use the PixInsight layout get the exposure folder once. After that, the check box decides.
                    if (_settings.LayoutVersion < 1) foreach (var r in _settings.Rigs) if (r.UseProjectTree && !r.UseSirilLayout && !r.IsSeestarMode && r.GroupLightsByNight) { r.LightsByExp = true; if (r.MakeFlats && r.FlatsByFilter) r.GroupFlatsByNight = true; }
                }
                catch { }
            }
            _settings.LayoutVersion = 1;
        }

        private void SaveSettings()
        {
            try
            {
                var ser = new JavaScriptSerializer();
                File.WriteAllText(_settingsFile, ser.Serialize(_settings), Encoding.UTF8);
            }
            catch { }
        }

        private void AddLog(string message, string filePath, string rigName, int rigIndex)
        {
            if (InvokeRequired)
            {
                Invoke(new Action(() => AddLog(message, filePath, rigName, rigIndex)));
                return;
            }
            string stamp = DateTime.Now.ToString("HH:mm:ss");
            var entry = new LogFileReference
            {
                DisplayText = string.Format("[{0}] {1}", stamp, message),
                FilePath = filePath,
                RigName = rigName,
                RigIndex = rigIndex
            };
            lstLog.Items.Add(entry);
            int textW = TextRenderer.MeasureText(entry.DisplayText, lstLog.Font).Width + 24;
            if (textW > lstLog.HorizontalExtent) lstLog.HorizontalExtent = textW;
            lstLog.TopIndex = Math.Max(0, lstLog.Items.Count - 1);
        }

               private async Task StartMonitoringAsync()
        {
            SaveCurrentRigFromUI();
            var activeIndices = new List<int>();

            for (int i = 0; i < _settings.Rigs.Count; i++)
            {
                var r = _settings.Rigs[i];
                if (!string.IsNullOrWhiteSpace(r.NetworkPath) && !string.IsNullOrWhiteSpace(r.DestPath))
                {
                    activeIndices.Add(i);
                }
            }

            if (activeIndices.Count == 0)
            {
                NightBox.Show("Please configure at least one rig with both a Device Network Path and a Destination Folder.", "Missing Configuration", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            btnStart.Enabled = false;
            try { await OfferToMoveLooseLightsAsync(activeIndices); } finally { btnStart.Enabled = true; }
            _sky.Clear(); _skySeeds.Clear();
            _seenFilesByRig.Clear();
            _existingDestNamesByRig.Clear();
            _touchedObjectsByRig.Clear();
            _incompleteFileFirstSeen.Clear();
            _incompleteFileWarned.Clear();
            lock (_settling) { _settling.Clear(); }
            _copyFailures.Clear();
            _latestImageByRig.Clear();
            _latestStacksByKey.Clear();
            LiveStackerEngine.ResetAll();
            CalibrationCache.Clear();
            _totalDownloaded = 0;
            lstLog.Items.Clear();

            var connectedIndices = new List<int>();

            foreach (int idx in activeIndices)
            {
                var rig = _settings.Rigs[idx];
                _seenFilesByRig[idx] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                _existingDestNamesByRig[idx] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                _touchedObjectsByRig[idx] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

                string cleanDest = (rig.DestPath ?? "").Trim();
                int destCount = await Task.Run(() =>
                {
                    if (string.IsNullOrEmpty(cleanDest) || !Directory.Exists(cleanDest))
                        return 0;

                    int c = 0;
                    foreach (string df in SafeEnumerateFiles(cleanDest))
                    {
                        string name = Path.GetFileName(df).Trim();
                        if (!string.IsNullOrEmpty(name) && _existingDestNamesByRig[idx].Add(name))
                            c++;
                    }
                    if (_settings.DiscardedFrames != null) foreach (string gone in _settings.DiscardedFrames) _existingDestNamesByRig[idx].Add(gone);
                    return c;
                });
                AddLog(string.Format("[{0}] Destination scan ({1}): {2} existing file(s) indexed to skip.", rig.ProfileName, cleanDest, destCount), null, rig.ProfileName, idx);

                                bool reachable = await Task.Run(() => Directory.Exists(rig.NetworkPath));
                if (!reachable && !string.IsNullOrEmpty(rig.DeviceMac))
                {
                    var liveDevs = await NetworkDeviceScanner.ScanAsync(null);
                    var byMac = liveDevs.Find(d => string.Equals(d.MacAddress, rig.DeviceMac, StringComparison.OrdinalIgnoreCase));
                    if (byMac != null && !string.IsNullOrEmpty(byMac.SharePath))
                    {
                        rig.NetworkPath = byMac.SharePath;
                        SaveSettings();
                        AddLog(string.Format("[{0}] Updated IP/path via hardware MAC ({1}) -> {2}", rig.ProfileName, rig.DeviceMac, rig.NetworkPath), null, rig.ProfileName, idx);
                    }
                }
                if (!reachable && rig.RememberCredentials && !string.IsNullOrWhiteSpace(rig.Username))
                {
                    AddLog(string.Format("[{0}] Auto-connecting to {1} with saved credentials...", rig.ProfileName, rig.NetworkPath), null, rig.ProfileName, idx);
                    string pass = CredentialHelper.Decrypt(rig.EncryptedPassword);
                    reachable = await Task.Run(() =>
                    {
                        string err;
                        return SmbConnector.Connect(rig.NetworkPath, rig.Username, pass, out err) && Directory.Exists(rig.NetworkPath);
                    });
                }

                if (!reachable)
                {
                    string savedPass = CredentialHelper.Decrypt(rig.EncryptedPassword);
                    using (var dlg = new LoginDialog(rig.ProfileName, rig.NetworkPath, rig.Username, savedPass, rig.RememberCredentials))
                    {
                        if (dlg.ShowDialog(this) == DialogResult.OK)
                        {
                            rig.NetworkPath = dlg.DevicePath;
                            rig.RememberCredentials = dlg.RememberCredentials;
                            if (dlg.RememberCredentials)
                            {
                                rig.Username = dlg.Username;
                                rig.EncryptedPassword = CredentialHelper.Encrypt(dlg.Password);
                            }
                            if (idx == _settings.SelectedRigIndex)
                                txtNetworkPath.Text = rig.NetworkPath;
                            SaveSettings();
                            reachable = await Task.Run(() => Directory.Exists(rig.NetworkPath));
                        }
                    }
                }

                if (reachable)
                {
                    connectedIndices.Add(idx);
                    if (!rig.IncludeExisting)
                    {
                        AddLog(string.Format("[{0}] Indexing existing files so only NEW frames download...", rig.ProfileName), null, rig.ProfileName, idx);
                        int existingCount = await Task.Run(() =>
                        {
                            int c = 0;
                            foreach (string f in SafeEnumerateFiles(rig.NetworkPath))
                            {
                                _seenFilesByRig[idx].Add(f);
                                c++;
                            }
                            return c;
                        });
                        AddLog(string.Format("[{0}] Indexed {1} existing file(s). Waiting for new frames...", rig.ProfileName, existingCount), null, rig.ProfileName, idx);
                    }
                    else
                    {
                        AddLog(string.Format("[{0}] Ready! Will download existing and new frames from {1}", rig.ProfileName, rig.NetworkPath), null, rig.ProfileName, idx);
                    }
                }
                else
                {
                    AddLog(string.Format("[{0}] Skipped (not connected or unreachable: {1})", rig.ProfileName, rig.NetworkPath), null, rig.ProfileName, idx);
                }
            }

            if (connectedIndices.Count == 0)
            {
                NightBox.Show("None of the configured rigs could be reached. Check network connections or login credentials.", "No Rigs Connected", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            _isMonitoring = true;
            btnStart.Enabled = false;
            btnStart.Text = "Live Monitoring Active";
            btnStart.BackColor = Color.FromArgb(89, 227, 98);

            btnStop.Enabled = true;
            btnStop.BackColor = Color.FromArgb(210, 65, 65);
            btnStop.ForeColor = Color.White;
            btnStop.FlatStyle = FlatStyle.Flat;

            btnAddRig.Enabled = false;


            btnBrowseSource.Enabled = false;
            btnLoginConnect.Enabled = false;
            txtNetworkPath.Enabled = false;
            lblStatus.Text = string.Format("Status: Live Monitoring {0} rig(s) (0 files downloaded)", connectedIndices.Count);

            SetThreadExecutionState(0x80000001);
            AddLog("Sleep prevention enabled while live monitoring is active.", null, "", -1);

            ApplyTheme();
            _pollTimer.Interval = (int)numPoll.Value * 1000;
            _pollTimer.Start();
            await PollAllRigsAsync();
        }

        private async Task StopMonitoringAsync()
        {
            if (!_isMonitoring) return;

            _pollTimer.Stop();
            btnStop.Enabled = false;

            // Wait for any active poll cycle to finish first
            while (_isPolling)
                await Task.Delay(200);

            // Do one immediate check + up to 35s grace window if any recent sub is still flushing
            await PollAllRigsAsync();

            DateTime graceDeadline = DateTime.UtcNow.AddSeconds(35);
            while (_incompleteFileFirstSeen.Count > 0 && DateTime.UtcNow < graceDeadline)
            {
                bool hasFreshPending = false;
                foreach (var kvp in _incompleteFileFirstSeen)
                {
                    if ((DateTime.UtcNow - kvp.Value).TotalSeconds < 60.0)
                    {
                        hasFreshPending = true;
                        break;
                    }
                }
                if (!hasFreshPending) break;

                btnStop.Text = "Finishing sub...";
                lblStatus.Text = "Status: Waiting for final sub on device to finish writing...";
                await Task.Delay(2000);
                await PollAllRigsAsync();
            }

            _isMonitoring = false;
            SetThreadExecutionState(0x80000000);

            btnStart.Enabled = true;
            btnStart.Text = "Start Live Monitoring (All Rigs)";
            btnStart.BackColor = Color.FromArgb(0, 120, 215);

            btnStop.Enabled = false;
            btnStop.Text = "Stop Monitoring";
            btnStop.BackColor = SystemColors.Control;
            btnStop.ForeColor = SystemColors.ControlText;
            btnStop.FlatStyle = FlatStyle.Standard;

            btnAddRig.Enabled = true;


            btnBrowseSource.Enabled = (CurrentRig != null);
            btnLoginConnect.Enabled = (CurrentRig != null);
            txtNetworkPath.Enabled = (CurrentRig != null);
            lblStatus.Text = string.Format("Status: Stopped ({0} file(s) downloaded this session)", _totalDownloaded);
            ApplyTheme();
            AddLog("Live monitoring stopped. Normal PC sleep restored.", null, "", -1);

            for (int i = 0; i < _settings.Rigs.Count; i++)
            {
                if (_settings.Rigs[i].FetchSessionLogsOnStop && _seenFilesByRig.ContainsKey(i))
                {
                    FetchDeviceLogsForRig(i);
                }
            }

            if (chkAutoSaveAppLog.Checked)
            {
                SaveAppLogAutomatic();
            }
        }

        private async Task PollAllRigsAsync()
        {
            if (!_isMonitoring || _isPolling) return;
            _isPolling = true;
            try
            {

            for (int i = 0; i < _settings.Rigs.Count; i++)
            {
                if (!_isMonitoring) break;
                if (!_seenFilesByRig.ContainsKey(i)) continue;

                int rigIndex = i;
                var rig = _settings.Rigs[rigIndex];

                var newFiles = await Task.Run(() =>
                {
                    var found = new List<string>();
                    if (!Directory.Exists(rig.NetworkPath))
                        return found;

                    foreach (string file in SafeEnumerateFiles(rig.NetworkPath))
                    {
                        if (!_seenFilesByRig[rigIndex].Contains(file))
                            found.Add(file);
                    }
                    return found;
                });

                foreach (string srcFile in newFiles)
                {
                    if (!_isMonitoring) break;
                    string fileName = Path.GetFileName(srcFile).Trim();

                    if (_existingDestNamesByRig.ContainsKey(rigIndex) && _existingDestNamesByRig[rigIndex].Contains(fileName))
                    {
                        _seenFilesByRig[rigIndex].Add(srcFile);
                        continue;
                    }

                    string ext = Path.GetExtension(srcFile).ToLowerInvariant();

                    bool isFits = (ext == ".fit" || ext == ".fits" || ext == ".fts" || (rig.IsNinaMode && ext == ".xisf"));
                    bool isJpg = (ext == ".jpg" || ext == ".jpeg" || ext == ".png");
                    if (!isFits && !isJpg)
                    {
                        _seenFilesByRig[rigIndex].Add(srcFile);
                        continue;
                    }

                    bool isStacked = fileName.StartsWith("Stacked_", StringComparison.OrdinalIgnoreCase) ||
                                     srcFile.IndexOf("Stacked", StringComparison.OrdinalIgnoreCase) >= 0;

                    if (isJpg && !rig.DownloadJpgPreviews)
                    {
                        _seenFilesByRig[rigIndex].Add(srcFile);
                        continue;
                    }
                    if (isFits && isStacked && !rig.DownloadStackedFits)
                    {
                        _seenFilesByRig[rigIndex].Add(srcFile);
                        continue;
                    }
                    if (isFits && !isStacked && !rig.DownloadSubs)
                    {
                        _seenFilesByRig[rigIndex].Add(srcFile);
                        continue;
                    }

                    if (_existingDestNamesByRig.ContainsKey(rigIndex) && _existingDestNamesByRig[rigIndex].Contains(fileName))
                    {
                        _seenFilesByRig[rigIndex].Add(srcFile);
                        continue;
                    }

                    bool ready = await Task.Run(() => IsFileReady(srcFile, isFits));

                    if (!ready && !await Task.Run(() => File.Exists(srcFile)))
                    {
                        // Temporary file that has since been renamed or moved
                        _incompleteFileFirstSeen.Remove(srcFile);
                        continue;
                    }
                    if (!ready)
                    {
                        DateTime firstSeen;
                        if (!_incompleteFileFirstSeen.TryGetValue(srcFile, out firstSeen))
                        {
                            _incompleteFileFirstSeen[srcFile] = DateTime.UtcNow;
                        }
                        else if ((DateTime.UtcNow - firstSeen).TotalMinutes >= 5.0 && _incompleteFileWarned.Add(srcFile))
                        {
                            AddLog(string.Format("[{0}] Warning: {1} is still incomplete on device after 5 min (possible camera/USB abort); will keep checking...", rig.ProfileName, fileName), null, rig.ProfileName, rigIndex);
                        }
                        continue;
                    }

                    _incompleteFileFirstSeen.Remove(srcFile);
                    _incompleteFileWarned.Remove(srcFile);

                    try
                    {
                        string destFile = await Task.Run(() => ProcessAndCopyFile(srcFile, rig, isFits, isStacked));
                        _seenFilesByRig[rigIndex].Add(srcFile);

                        if (!string.IsNullOrEmpty(destFile) && File.Exists(destFile))
                        {
                            if (_existingDestNamesByRig.ContainsKey(rigIndex))
                                _existingDestNamesByRig[rigIndex].Add(Path.GetFileName(destFile));
                            _totalDownloaded++;

                            string objFolder = GetProjectBaseForRig(rig, GetQuickObjectName(srcFile, isFits));
                            if (!_touchedObjectsByRig.ContainsKey(rigIndex))
                                _touchedObjectsByRig[rigIndex] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                            _touchedObjectsByRig[rigIndex].Add(objFolder);

                            lblStatus.Text = string.Format("Status: Live Monitoring Active ({0} file(s) downloaded)", _totalDownloaded);
                            AddLog(string.Format("[{0}] Downloaded: {1} -> {2}", rig.ProfileName, fileName, Path.GetDirectoryName(destFile)), destFile, rig.ProfileName, rigIndex);

                            _latestImageByRig[rigIndex] = destFile;
                            await HandleNewDownloadedImageAsync(destFile, rigIndex, isFits, isStacked);
                        }
                    }
                    catch (Exception ex)
                    {
                        int tries; _copyFailures.TryGetValue(srcFile, out tries); _copyFailures[srcFile] = ++tries;
                        if (ex is InvalidDataException && tries >= 3)
                        {
                            _seenFilesByRig[rigIndex].Add(srcFile);
                            AddLog(string.Format("[{0}] Skipped {1}: the file is damaged on the device itself (3 fresh reads were all scrambled). Your other images are not affected.", rig.ProfileName, fileName), null, rig.ProfileName, rigIndex);
                        }
                        else if (tries == 1 || tries % 10 == 0)
                            AddLog(string.Format("[{0}] Waiting for {1}: {2}", rig.ProfileName, fileName, ex is InvalidDataException ? "the copy was scrambled, so it was discarded. It will be read again." : ex.Message), null, rig.ProfileName, rigIndex);
                    }
                }
            }
            }
            finally
            {
                _isPolling = false;
            }
            if (_isMonitoring && (DateTime.UtcNow - _lastBackgroundScanUtc).TotalSeconds >= 30.0)
            {
                _lastBackgroundScanUtc = DateTime.UtcNow;
                var bgTask = CheckForNewLiveDevicesAsync();
            }
        }


        // ---------- One place for all frames ----------
        private static bool IsSetAside(string path)
        {
            string p = path.Replace('/', '\\');
            return p.IndexOf("\\" + SkyCheck.FolderName + "\\", StringComparison.OrdinalIgnoreCase) >= 0 || p.IndexOf("\\_Damaged\\", StringComparison.OrdinalIgnoreCase) >= 0 || p.IndexOf("\\" + SkyCheck.RejectedName + "\\", StringComparison.OrdinalIgnoreCase) >= 0 || p.IndexOf("\\process\\", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        // Object folders that still have a separate Lights folder next to Frames
        private static List<string> FindLooseLights(RigProfile rig)
        {
            var res = new List<string>(); string dest = (rig.DestPath ?? "").Trim().TrimEnd('\\', '/');
            if (dest == "" || !Directory.Exists(dest)) return res;
            Action<string> look = d => { string l = Path.Combine(d, "Lights"); try { if (Directory.Exists(l) && SafeEnumerateFiles(l).Any(f => IsSubFile(f) && !IsSetAside(f))) res.Add(d); } catch { } };
            if (!rig.UseObjectFolder || Directory.Exists(Path.Combine(dest, "Frames"))) look(dest);
            if (rig.UseObjectFolder)
                foreach (string obj in Directory.GetDirectories(dest))
                {
                    if (Path.GetFileName(obj).Equals("Frames", StringComparison.OrdinalIgnoreCase)) continue;
                    look(obj);
                    if (rig.UseTelescopeFolder && !string.IsNullOrWhiteSpace(rig.TelescopeName)) look(Path.Combine(obj, Regex.Replace(rig.TelescopeName.Trim(), @"[\\/:*?""<>|]", "_")));
                }
            return res;
        }

        // Lights and flats can use the same night numbers only when their folders are laid out the same way
        private static bool NightsShared(RigProfile rig)
        {
            return rig.GroupLightsByNight && rig.GroupFlatsByNight && rig.MakeFlats && rig.LightsByFilter == rig.FlatsByFilter && !rig.IsSeestarMode && !rig.UseSirilLayout;
        }

        private static bool IsDarkFlat(string type) { string t = (type ?? "").ToLowerInvariant(); return t.Contains("dark") && t.Contains("flat"); }

        // Where dark flats belong, the same as in AstroTidy
        private static string DarkFlatsFolder(string framesDir, RigProfile rig, bool siril, string exposure)
        {
            string d = Path.Combine(framesDir, siril ? "darkflats" : "DarkFlats"); return !siril && rig.DarksByExp ? Path.Combine(d, exposure) : d;
        }

        // Where a light frame belongs: always under Frames, by filter, then night, then exposure. AstroTidy uses the same order.
        private static string LightsFolder(string projRoot, RigProfile rig, AstroMetadata meta, string file)
        {
            bool siril = rig.UseSirilLayout && !rig.IsSeestarMode; string d = Path.Combine(projRoot, "Frames", siril ? "lights" : "Lights");
            if (siril) return d;
            if (rig.LightsByFilter) d = Path.Combine(d, meta.Filter);
            if (rig.GroupLightsByNight) d = Path.Combine(d, ResolveSequentialNightFolder(d, file, NightsShared(rig) ? Path.Combine(projRoot, "Frames", "Flats", rig.FlatsByFilter ? meta.Filter : "") : null));
            if (rig.LightsByExp) d = Path.Combine(d, meta.Exposure);
            return d;
        }

        // Moves light frames from a separate Lights folder into Frames. Never overwrites a file.
        private static int MoveLooseLights(string projRoot, RigProfile rig, out int left)
        {
            string loose = Path.Combine(projRoot, "Lights"); int moved = 0; left = 0;
            foreach (string f in SafeEnumerateFiles(loose).ToList())
            {
                if (!IsSubFile(f)) { left++; continue; }
                try
                {
                    var meta = ParseAstroMetadata(f); string t = (meta.ImageType ?? "Light").ToLowerInvariant();
                    if (t.Contains("dark") || t.Contains("flat") || t.Contains("bias")) { left++; continue; }
                    string dir = LightsFolder(projRoot, rig, meta, f), to = Path.Combine(dir, Path.GetFileName(f));
                    if (File.Exists(to)) { left++; continue; }
                    Directory.CreateDirectory(dir); File.Move(f, to); moved++;
                }
                catch { left++; }
            }
            foreach (string d in Directory.GetDirectories(loose, "*", SearchOption.AllDirectories).OrderByDescending(x => x.Length).Concat(new[] { loose }))
                try { if (!Directory.EnumerateFileSystemEntries(d).Any()) Directory.Delete(d, false); } catch { }
            return moved;
        }

        public Func<string, bool> AutoAnswer; // used by automated tests

        private async Task OfferToMoveLooseLightsAsync(List<int> rigs)
        {
            if (_settings.KeepLooseLights == null) _settings.KeepLooseLights = new List<string>();
            foreach (int i in rigs)
            {
                var rig = _settings.Rigs[i]; if (rig.IsSeestarMode && !rig.MakeLights) continue;
                var found = (await Task.Run(() => FindLooseLights(rig))).Where(d => !_settings.KeepLooseLights.Contains(d, StringComparer.OrdinalIgnoreCase)).ToList();
                if (found.Count == 0) continue;
                string msg = "These objects have light frames in a separate Lights folder:\n\n  " + string.Join("\n  ", found.Take(12).Select(d => Path.GetFileName(d))) + (found.Count > 12 ? "\n  and " + (found.Count - 12) + " more" : "")
                    + "\n\nMove them into Frames\\Lights, so all light frames are in one place?\n\nNo files are deleted or replaced. If you choose No, AstroPull won't ask about these again.";
                bool yes = AutoAnswer != null ? AutoAnswer(msg) : NightBox.Show(this, msg, "Put All Light Frames Together", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes;
                if (!yes) { _settings.KeepLooseLights.AddRange(found); SaveSettings(); continue; }
                foreach (string d in found)
                {
                    int left = 0, n = 0; try { n = await Task.Run(() => MoveLooseLights(d, rig, out left)); } catch (Exception ex) { AddLog(string.Format("[{0}] {1}: could not move all light frames: {2}", rig.ProfileName, Path.GetFileName(d), ex.Message), null, rig.ProfileName, i); }
                    AddLog(string.Format("[{0}] {1}: moved {2} light frame(s) into Frames\\Lights{3}.", rig.ProfileName, Path.GetFileName(d), n, left > 0 ? ", left " + left + " file(s) where they were" : ""), null, rig.ProfileName, i);
                }
            }
        }

        // ---------- Clouds and obstructions ----------
        private readonly Dictionary<int, List<FrameSky>> _sky = new Dictionary<int, List<FrameSky>>();
        private readonly HashSet<string> _skySeeds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        // Compares a new light frame with the others. Returns where the frame is now, and whether it was set aside.
        private async Task<Tuple<string, bool>> CheckSkyAsync(string file, int rigIndex)
        {
            int level = _settings.SkyCheckLevel; var rig = _settings.Rigs[rigIndex];
            if (level <= 0) return Tuple.Create(file, false);
            List<FrameSky> known; if (!_sky.TryGetValue(rigIndex, out known)) _sky[rigIndex] = known = new List<FrameSky>();
            var moves = await Task.Run(() =>
            {
                var res = new List<Tuple<FrameSky, string, string>>();
                try
                {
                    var me = SkyCheck.Measure(file); if (me == null) return res;
                    if (!known.Any(k => k.Group == me.Group && SkyCheck.SameField(k, me)))
                    {
                        // First frame since the start: use the newest frames next to it for comparison
                        foreach (string s in Directory.GetFiles(Path.GetDirectoryName(file)).Where(s => !s.Equals(file, StringComparison.OrdinalIgnoreCase) && IsSubFile(s)).OrderByDescending(s => File.GetLastWriteTimeUtc(s)).Take(15))
                        { var o = SkyCheck.Measure(s); if (o != null && o.Group == me.Group && SkyCheck.SameField(o, me)) { known.Add(o); _skySeeds.Add(s); } }
                    }
                    known.Add(me);
                    var group = known.Where(k => k.Group == me.Group && SkyCheck.SameField(k, me)).ToList();
                    string note; if (!SkyCheck.Judge(group, level - 1, out note)) return res;
                    foreach (var f in group.Where(g => g.Bad && !_skySeeds.Contains(g.Path) && !IsSetAside(g.Path) && File.Exists(g.Path)))
                    {
                        string dir = Path.Combine(GetProjectBaseForRig(rig, ParseAstroMetadata(f.Path).ObjectName), SkyCheck.FolderName, SkyCheck.FilterFolder(f.Filter)), to = Path.Combine(dir, Path.GetFileName(f.Path));
                        for (int n = 2; File.Exists(to); n++) to = Path.Combine(dir, Path.GetFileNameWithoutExtension(f.Path) + "_" + n + Path.GetExtension(f.Path));
                        try { Directory.CreateDirectory(dir); File.Move(f.Path, to); res.Add(Tuple.Create(f, f.Path, to)); f.Path = to; } catch { }
                    }
                }
                catch { }
                return res;
            });
            string now = file; bool aside = false, earlier = false;
            foreach (var m in moves)
            {
                if (m.Item2.Equals(file, StringComparison.OrdinalIgnoreCase)) { now = m.Item3; aside = true; } else earlier = true;
                foreach (object it in lstLog.Items) { var l = it as LogFileReference; if (l != null && string.Equals(l.FilePath, m.Item2, StringComparison.OrdinalIgnoreCase)) l.FilePath = m.Item3; }
                AddLog(string.Format("[{0}] Set aside in {1}: {2}. {3}", rig.ProfileName, SkyCheck.FolderName, Path.GetFileName(m.Item3), m.Item1.Reason), m.Item3, rig.ProfileName, rigIndex);
            }
            if (earlier && !aside || moves.Count > 1) AddLog(string.Format("[{0}] Earlier frames were set aside too. Use Re-stack Session to take them out of the live stack.", rig.ProfileName), null, rig.ProfileName, rigIndex);
            return Tuple.Create(now, aside);
        }

        // License and what's new, once. Returns false when the license was declined.
        private bool Welcome()
        {
            if (Launch.Skip) return true;
            if (_settings.AcceptedTerms != Launch.Terms)
            {
                if (!Launch.ShowLicense(this, true)) { Close(); return false; }
                _settings.AcceptedTerms = Launch.Terms; SaveSettings();
            }
            if (_settings.NewsSeen != Launch.Version) { Launch.ShowNews(this); _settings.NewsSeen = Launch.Version; SaveSettings(); }
            return true;
        }

        // ---------- Review Bad Frames ----------
        private static readonly string[] BadFolders = { SkyCheck.FolderName, SkyCheck.RejectedName, "_Damaged", "_Corrupt_Truncated" };

        private static List<string> FindBadFrames(IEnumerable<string> roots)
        {
            var res = new List<string>();
            foreach (string root in roots.Where(r => !string.IsNullOrWhiteSpace(r) && Directory.Exists(r)).Select(r => r.Trim().TrimEnd('\\', '/')).Distinct(StringComparer.OrdinalIgnoreCase))
            {
                var dirs = new List<string> { root };
                try { foreach (string a in Directory.GetDirectories(root)) { dirs.Add(a); if (Path.GetFileName(a).StartsWith("_")) continue; foreach (string b in Directory.GetDirectories(a)) if (!Path.GetFileName(b).StartsWith("_")) dirs.Add(b); } } catch { }
                foreach (string d in dirs) foreach (string n in BadFolders) { string p = Path.Combine(d, n); if (Directory.Exists(p)) res.AddRange(SafeEnumerateFiles(p).Where(f => IsSubFile(f)).OrderBy(f => f, StringComparer.OrdinalIgnoreCase)); }
            }
            return res.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        }
        // The object folder of a frame that was set aside, or null for any other frame
        private static string RootOfBadFrame(string file)
        {
            for (string d = Path.GetDirectoryName(file); !string.IsNullOrEmpty(d); d = Path.GetDirectoryName(d)) if (BadFolders.Contains(Path.GetFileName(d), StringComparer.OrdinalIgnoreCase)) return Path.GetDirectoryName(d);
            return null;
        }

        private void ShowReviewFrames()
        {
            var files = FindBadFrames(_settings.Rigs.Select(r => r.DestPath));
            Func<List<string>> pick = () => { string start = CurrentRig != null ? CurrentRig.DestPath : ""; string d = SelectExplorerFolder("Select a Folder of Frames to Review", start); return d == null ? null : SafeEnumerateFiles(d).Where(f => IsSubFile(f)).OrderBy(f => f, StringComparer.OrdinalIgnoreCase).ToList(); };
            if (files.Count == 0)
            {
                if (NightBox.Show(this, "No bad frames have been set aside.\n\nDo you want to choose a folder of frames to look through?", "Review Bad Frames", MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
                files = pick(); if (files == null) return;
                if (files.Count == 0) { NightBox.Show(this, "There are no FITS or XISF images in that folder.", "Review Bad Frames"); return; }
            }
            using (var d = new ReviewFramesDialog(files, _settings.StretchBoost, RootOfBadFrame, ApplyFrameChoices, pick)) d.ShowDialog(this);
        }

        private List<string> ApplyFrameChoices(List<string> keep, List<string> drop)
        {
            var done = new List<string>(); int back = 0, bin = 0;
            foreach (string f in keep)
            {
                string root = RootOfBadFrame(f); if (root == null) { done.Add(f); continue; }
                try
                {
                    var rig = _settings.Rigs.Where(r => !string.IsNullOrWhiteSpace(r.DestPath) && f.StartsWith(r.DestPath.Trim().TrimEnd('\\', '/') + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)).OrderByDescending(r => r == CurrentRig).FirstOrDefault() ?? CurrentRig ?? new RigProfile { LightsByFilter = true, GroupLightsByNight = true, LightsByExp = true };
                    string dir = LightsFolder(root, rig, ParseAstroMetadata(f), f), to = Path.Combine(dir, Path.GetFileName(f)); if (File.Exists(to)) continue;
                    Directory.CreateDirectory(dir); File.Move(f, to); done.Add(f); back++;
                }
                catch (Exception ex) { AddLog("Could not move back " + Path.GetFileName(f) + ": " + ex.Message, null, "", -1); }
            }
            if (_settings.DiscardedFrames == null) _settings.DiscardedFrames = new List<string>();
            foreach (string f in drop)
            {
                if (!Recycler.Send(f, Handle)) { AddLog("Could not send to the Recycle Bin: " + Path.GetFileName(f), f, "", -1); continue; }
                done.Add(f); bin++;
                // Remembered, so the same frame is not downloaded again from the device. Only for names with a date, because those are never used twice.
                if (Regex.IsMatch(Path.GetFileName(f), @"20\d{2}[-_]?\d{2}[-_]?\d{2}")) _settings.DiscardedFrames.Add(Path.GetFileName(f));
            }
            if (_settings.DiscardedFrames.Count > 5000) _settings.DiscardedFrames.RemoveRange(0, _settings.DiscardedFrames.Count - 5000);
            SaveSettings(); AddLog(string.Format("Review Bad Frames: {0} moved back into Frames, {1} sent to the Recycle Bin.", back, bin), null, "", -1);
            return done;
        }

        // ---------- Blink & Grade ----------
        private async Task PickAndBlinkAsync()
        {
            string start = CurrentRig != null ? CurrentRig.DestPath : "", dir = SelectExplorerFolder("Select a Folder of Light Frames to Blink and Grade", start); if (dir != null) await BlinkAsync(dir);
        }
        private async Task BlinkAsync(string dir)
        {
            btnBlink.Enabled = false; List<string> files;
            try
            {
                bool inside = IsSetAside(dir + "\\x");
                files = await Task.Run(() => SafeEnumerateFiles(dir).Where(f => IsSubFile(f) && (inside || !IsSetAside(f)) && f.Replace('/', '\\').IndexOf("\\Stacked\\", StringComparison.OrdinalIgnoreCase) < 0)
                    .Select(f => { var h = HeaderInfo.Read(f); string t = (h.Text("IMAGETYP", "FRAMETYP") ?? "").ToLowerInvariant(); double? n = h.Number("NCOMBINE", "STACKCNT"); bool cal = t.Contains("dark") || t.Contains("flat") || t.Contains("bias") || t.Contains("offset") || t.Contains("master") || (n.HasValue && n.Value > 1); return Tuple.Create(f, cal, h.Text("DATE-OBS") ?? Path.GetFileName(f)); })
                    .Where(x => !x.Item2).OrderBy(x => x.Item3, StringComparer.Ordinal).Select(x => x.Item1).ToList());
            }
            catch (Exception ex) { NightBox.Show(this, ex.Message, "Blink & Grade"); return; }
            finally { btnBlink.Enabled = true; }
            if (files.Count == 0) { NightBox.Show(this, "No light frames were found in this folder.", "Blink & Grade"); return; }
            Grader.Damage = p => !IsFitsFileComplete(p) ? "the file is cut off" : FitsIntegrity.IsScrambled(p) ? "the image data is scrambled (shows as a ghost image)" : null;
            using (var d = new BlinkDialog(files, Path.GetFileName(dir.TrimEnd('\\', '/')), (c, to) => MoveDiscarded(c, to, dir), (t, s) => SelectExplorerFolder(t, s))) d.ShowDialog(this);
        }
        private List<string> MoveDiscarded(List<FrameGrade> frames, string folder, string chosen)
        {
            var done = new List<string>();
            foreach (var g in frames)
                try
                {
                    string dir = folder ?? Path.Combine(RootOfBadFrame(g.Path) ?? SkyCheck.TargetRoot(g.Path, chosen), SkyCheck.RejectedName, SkyCheck.FilterFolder(g.Sky == null ? "" : g.Sky.Filter)), name = Path.GetFileName(g.Path), to = Path.Combine(dir, name);
                    if (string.Equals(Path.GetFullPath(to), Path.GetFullPath(g.Path), StringComparison.OrdinalIgnoreCase)) { AddLog("Already in that folder: " + name, g.Path, "", -1); continue; }
                    for (int n = 2; File.Exists(to); n++) to = Path.Combine(dir, Path.GetFileNameWithoutExtension(name) + "_" + n + Path.GetExtension(name));
                    Directory.CreateDirectory(dir); File.Move(g.Path, to); done.Add(g.Path); AddLog("Blink & Grade: moved " + name + " (" + (g.Score < 0 ? "not graded" : "score " + g.Score + ": " + g.Reason) + ")", to, "", -1);
                    // Not downloaded again, even when it went to a folder that AstroPull does not look in
                    if (folder != null && Regex.IsMatch(name, @"20\d{2}[-_]?\d{2}[-_]?\d{2}")) { if (_settings.DiscardedFrames == null) _settings.DiscardedFrames = new List<string>(); _settings.DiscardedFrames.Add(name); }
                }
                catch (Exception ex) { AddLog("Could not move " + Path.GetFileName(g.Path) + ": " + ex.Message, g.Path, "", -1); }
            SaveSettings(); if (done.Count > 0) AddLog("Blink & Grade: " + done.Count + " frame(s) moved. Use Re-stack Session to take them out of the live stack.", null, "", -1);
            return done;
        }

        private async Task HandleNewDownloadedImageAsync(string destFile, int rigIndex, bool isFits, bool isStacked)

        {
            _currentlyDisplayedFile = destFile;
            _currentlyDisplayedRigIndex = rigIndex;
            var rig = _settings.Rigs[rigIndex];
            int feedChoice = cmbViewerFeed.SelectedIndex;
            bool shouldDisplay = (feedChoice == 0 || feedChoice == (rigIndex + 1));

            if (!isFits)
            {
                if (shouldDisplay) DisplaySingleSubInViewer(destFile, rigIndex);
                return;
            }

            var meta = await Task.Run(() => ParseAstroMetadata(destFile));
            string typeLower = (meta.ImageType ?? "Light").ToLowerInvariant();
            bool isLightSub = !isStacked && !typeLower.Contains("dark") && !typeLower.Contains("flat") && !typeLower.Contains("bias");

            if (!isLightSub)
            {
                if (shouldDisplay) DisplaySingleSubInViewer(destFile, rigIndex);
                return;
            }

            var sky = await CheckSkyAsync(destFile, rigIndex);
            if (sky.Item2)
            {
                destFile = _currentlyDisplayedFile = sky.Item1; _latestImageByRig[rigIndex] = destFile;
                if (shouldDisplay && !chkLiveStackMode.Checked) DisplaySingleSubInViewer(destFile, rigIndex);
                return;
            }

            string stackKey = string.Format("Rig{0} | {1} | {2}", rigIndex + 1, meta.ObjectName, meta.Filter);
            _currentStackKey = stackKey;
            bool doAutoCrop = chkAutoCrop.Checked;

            var stackResult = await Task.Run(() =>
            {
                var planes = FitsImageRenderer.LoadFitsPlanes(destFile);
                CalibrationCache.ApplyCalibration(planes, rig.MasterDarkPath, rig.MasterFlatPath);
                FitsImageRenderer.DespecklePlanes(planes);

                int count;
                string alignNote;
                var stackedPlanes = LiveStackerEngine.AddFrameAndGetStack(stackKey, destFile, planes, doAutoCrop, out count, out alignNote);
                return new { Single = planes, Stacked = stackedPlanes, Note = alignNote };
            });

            if (stackResult.Stacked != null) _latestStacksByKey[stackKey] = stackResult.Stacked;

            if (stackResult.Note != null && stackResult.Note.StartsWith("Skipped"))
            {
                AddLog(string.Format("[{0}] {1}: {2}", rig.ProfileName, Path.GetFileName(destFile), stackResult.Note), destFile, rig.ProfileName, rigIndex);
            }

            if (shouldDisplay)
            {
                if (chkLiveStackMode.Checked)
                {
                    if (!await ShowColorAsync())
                        RenderPlanesToViewer(stackResult.Stacked, stackResult.Note);
                }
                else
                    RenderPlanesToViewer(stackResult.Single, null);
            }
        }

        private string ColorMode { get { return cmbColorMode.SelectedIndex > 0 ? cmbColorMode.SelectedItem.ToString() : null; } }

        private static string KeyPrefix(string key)
        {
            int i = (key ?? "").LastIndexOf(" | ", StringComparison.Ordinal);
            return i < 0 ? "" : key.Substring(0, i + 3);
        }

        private static bool IsColorKey(string key)
        {
            string p = KeyPrefix(key);
            return p != "" && LiveStackerEngine.ColorChannels(key.Substring(p.Length)) != null;
        }

        // Shows the combined color image when every filter it needs has been stacked. Returns false otherwise.
        private async Task<bool> ShowColorAsync()
        {
            string mode = ColorMode, prefix = KeyPrefix(_currentStackKey);
            if (mode == null || prefix == "") return false;
            if (!IsColorKey(_currentStackKey)) _lastMonoKey = _currentStackKey;
            if (LiveStackerEngine.MissingFilters(prefix, mode).Count > 0) return false;

            bool crop = chkAutoCrop.Checked;
            string note = "";
            var planes = await Task.Run(() => LiveStackerEngine.BuildColor(prefix, mode, crop, out note));
            if (planes == null) { AddLog("Color view: " + note, null, "", -1); return false; }
            _currentStackKey = prefix + mode;
            _latestStacksByKey[_currentStackKey] = planes;
            RenderPlanesToViewer(planes, note);
            return true;
        }

        private async Task OnColorModeChangedAsync()
        {
            if (_colorRebuilding) return;
            string mode = ColorMode;
            if (mode == null)
            {
                if (IsColorKey(_currentStackKey))
                {
                    _currentStackKey = _lastMonoKey;
                    if (_latestStacksByKey.ContainsKey(_currentStackKey)) RenderPlanesToViewer(_latestStacksByKey[_currentStackKey], "Live Stack");
                }
                return;
            }
            string prefix = KeyPrefix(_currentStackKey);
            if (prefix == "") { lblImageInfo.Text = "Color " + mode + " is on. It appears once each filter has been stacked."; return; }
            if (!chkLiveStackMode.Checked) chkLiveStackMode.Checked = true;
            if (await ShowColorAsync()) return;

            var missing = LiveStackerEngine.MissingFilters(prefix, mode);
            if (missing.Count == 0) return;
            if (NightBox.Show(this, mode + " still needs: " + string.Join(", ", missing) + ".\n\nLook for this object's saved subs on this PC and stack them now?\n\nChoose No to keep imaging. The color view appears by itself once those filters come in.",
                "Color View", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                await RebuildColorAsync(true);
        }

        private async Task RebuildColorAsync(bool includeSaved)
        {
            string mode = ColorMode, prefix = KeyPrefix(_currentStackKey);
            if (mode == null || _colorRebuilding) return;
            if (prefix == "") { NightBox.Show(this, "Open or capture at least one Light frame of the object first.", "Nothing to Combine", MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
            _colorRebuilding = true;
            cmbColorMode.Enabled = false;
            string startKey = IsColorKey(_currentStackKey) ? _lastMonoKey : _currentStackKey;
            try
            {
                int rigIndex = _currentlyDisplayedRigIndex >= 0 ? _currentlyDisplayedRigIndex : _settings.SelectedRigIndex;
                string objName = prefix.Split(new[] { " | " }, StringSplitOptions.None)[1].Trim();
                var wanted = new HashSet<string>(LiveStackerEngine.ColorChannels(mode));
                var filters = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach (string k in _latestStacksByKey.Keys)
                    if (k.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) && wanted.Contains(LiveStackerEngine.FilterClass(k.Substring(prefix.Length)))) filters.Add(k.Substring(prefix.Length));

                if (includeSaved && rigIndex >= 0 && rigIndex < _settings.Rigs.Count)
                {
                    var rig = _settings.Rigs[rigIndex];
                    lblImageInfo.Text = "Looking for saved subs of " + objName + "...";
                    var onDisk = await Task.Run(() =>
                    {
                        var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                        string dir = GetProjectBaseForRig(rig, objName);
                        if (!Directory.Exists(dir)) return set;
                        foreach (string f in SafeEnumerateFiles(dir))
                        {
                            if (!IsSubFile(f) || IsSetAside(f)) continue;
                            var m = ParseAstroMetadata(f);
                            if (string.Equals(m.ObjectName, objName, StringComparison.OrdinalIgnoreCase) && wanted.Contains(LiveStackerEngine.FilterClass(m.Filter))) set.Add(m.Filter);
                        }
                        return set;
                    });
                    filters.UnionWith(onDisk);
                }

                foreach (string f in filters)
                {
                    _currentStackKey = prefix + f;
                    await RestackAsync(includeSaved);
                }
                if (filters.Count == 0) _currentStackKey = startKey;
                if (!await ShowColorAsync())
                {
                    var missing = LiveStackerEngine.MissingFilters(prefix, mode);
                    NightBox.Show(this, missing.Count > 0
                        ? "No saved subs were found for: " + string.Join(", ", missing) + ".\n\nThe color view will appear once those filters have been imaged."
                        : "The filters could not be combined. See the log for the reason.", "Color View", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
            }
            finally { _colorRebuilding = false; cmbColorMode.Enabled = true; }
        }

        private async Task RestackAsync(bool includeAllObjectSessions)
        {
            if (!_colorRebuilding && IsColorKey(_currentStackKey)) { await RebuildColorAsync(includeAllObjectSessions); return; }
            int rigIndex = _currentlyDisplayedRigIndex >= 0 ? _currentlyDisplayedRigIndex : _settings.SelectedRigIndex;
            if (rigIndex < 0 || rigIndex >= _settings.Rigs.Count) return;
            var rig = _settings.Rigs[rigIndex];

            string objName = "";
            string filterName = "";
            string stackKey = _currentStackKey;

            if (!string.IsNullOrEmpty(stackKey))
            {
                string[] parts = stackKey.Split(new[] { " | " }, StringSplitOptions.None);
                if (parts.Length >= 3)
                {
                    objName = parts[1].Trim();
                    filterName = parts[2].Trim();
                }
            }

            if (string.IsNullOrEmpty(objName) && !string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
            {
                var meta = await Task.Run(() => ParseAstroMetadata(_currentlyDisplayedFile));
                objName = meta.ObjectName;
                filterName = meta.Filter;
                stackKey = string.Format("Rig{0} | {1} | {2}", rigIndex + 1, objName, filterName);
                _currentStackKey = stackKey;
            }

            if (string.IsNullOrEmpty(stackKey))
            {
                NightBox.Show("No active object/session is loaded yet. Capture or open at least one Light frame first.", "Nothing to Re-stack", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            var filesToStack = new List<string>();
            var seenPaths = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            foreach (string f in LiveStackerEngine.GetSessionFiles(stackKey))
            {
                if (File.Exists(f) && seenPaths.Add(f))
                    filesToStack.Add(f);
            }

            if (includeAllObjectSessions)
            {
                string projBase = GetProjectBaseForRig(rig, objName);
                string searchDir = Directory.Exists(projBase) ? projBase : (rig.DestPath ?? "").Trim();

                if (!string.IsNullOrEmpty(searchDir) && Directory.Exists(searchDir))
                {
                    var diskFiles = await Task.Run(() =>
                    {
                        var found = new List<string>();
                        foreach (string f in SafeEnumerateFiles(searchDir))
                        {
                            if (!IsSubFile(f) || IsSetAside(f)) continue;

                            string fn = Path.GetFileName(f);
                            if (fn.StartsWith("Stacked_", StringComparison.OrdinalIgnoreCase) ||
                                fn.StartsWith("master", StringComparison.OrdinalIgnoreCase) ||
                                f.IndexOf("\\Stacked\\", StringComparison.OrdinalIgnoreCase) >= 0 ||
                                f.IndexOf("\\Masters\\", StringComparison.OrdinalIgnoreCase) >= 0)
                                continue;

                            var m = ParseAstroMetadata(f);
                            string t = (m.ImageType ?? "Light").ToLowerInvariant();
                            if (t.Contains("dark") || t.Contains("flat") || t.Contains("bias"))
                                continue;

                            if (!string.Equals(m.ObjectName, objName, StringComparison.OrdinalIgnoreCase))
                                continue;
                            if (!string.IsNullOrEmpty(filterName) && !string.Equals(m.Filter, filterName, StringComparison.OrdinalIgnoreCase))
                                continue;

                            found.Add(f);
                        }
                        found.Sort((a, b) => File.GetLastWriteTimeUtc(a).CompareTo(File.GetLastWriteTimeUtc(b)));
                        return found;
                    });

                    foreach (string f in diskFiles)
                    {
                        if (seenPaths.Add(f))
                            filesToStack.Add(f);
                    }
                }
            }

            if (filesToStack.Count == 0)
            {
                NightBox.Show("No matching Light sub-frames were found to re-stack.", "No Subs Found", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }

            btnRestack.Enabled = false;
            btnResetStack.Enabled = false;
            bool doAutoCrop = chkAutoCrop.Checked;
            string modeLabel = includeAllObjectSessions ? "All Object Sessions" : "Current Session";
            AddLog(string.Format("[{0}] Re-stacking ({1}): {2} sub(s) for {3}...", rig.ProfileName, modeLabel, filesToStack.Count, stackKey), null, rig.ProfileName, rigIndex);

            try
            {
                CalibrationCache.Clear();
                LiveStackerEngine.ResetKey(stackKey);
                LiveStackerEngine.BeginTwoPass(stackKey);

                FitsPlaneData finalStack = null;
                string finalNote = "";

                for (int i = 0; i < filesToStack.Count; i++)
                {
                    string subPath = filesToStack[i];
                    lblImageInfo.Text = string.Format("Re-stacking {0}/{1}: {2}...", i + 1, filesToStack.Count, Path.GetFileName(subPath));

                    var stepRes = await Task.Run(() =>
                    {
                        var planes = FitsImageRenderer.LoadFitsPlanes(subPath);
                        CalibrationCache.ApplyCalibration(planes, rig.MasterDarkPath, rig.MasterFlatPath);
                        FitsImageRenderer.DespecklePlanes(planes);
                        int cnt;
                        string note;
                        var stk = LiveStackerEngine.AddFrameAndGetStack(stackKey, subPath, planes, doAutoCrop, out cnt, out note);
                        return new { Stack = stk, Note = note };
                    });

                    finalStack = stepRes.Stack;
                    if (!stepRes.Note.StartsWith("Skipped") || finalNote == "") finalNote = stepRes.Note;
                    if (stepRes.Note.StartsWith("Skipped"))
                        AddLog(string.Format("[{0}] {1}: {2}", rig.ProfileName, Path.GetFileName(subPath), stepRes.Note), null, rig.ProfileName, rigIndex);
                }

                if (finalStack != null)
                {
                    string noteBefore = finalNote;
                    var better = await Task.Run(() => LiveStackerEngine.RefineStack(stackKey, doAutoCrop, path =>
                    {
                        var pl = FitsImageRenderer.LoadFitsPlanes(path);
                        CalibrationCache.ApplyCalibration(pl, rig.MasterDarkPath, rig.MasterFlatPath);
                        FitsImageRenderer.DespecklePlanes(pl);
                        return pl;
                    }, (n, total) => BeginInvoke(new Action(() => lblImageInfo.Text = string.Format("Removing satellites and cosmic rays {0}/{1}...", n, total)))));
                    if (better != null) finalStack = better;
                    finalNote = noteBefore;
                }

                if (finalStack != null)
                {
                    _latestStacksByKey[stackKey] = finalStack;
                    chkLiveStackMode.Checked = true;
                    RenderPlanesToViewer(finalStack, finalNote);
                    AddLog(string.Format("[{0}] Re-stack complete: {1}", rig.ProfileName, finalNote), null, rig.ProfileName, rigIndex);
                }
            }
            catch (Exception ex)
            {
                AddLog(string.Format("[{0}] Re-stack failed: {1}", rig.ProfileName, ex.Message), null, rig.ProfileName, rigIndex);
                lblImageInfo.Text = "Re-stack failed: " + ex.Message;
            }
            finally
            {
                btnRestack.Enabled = true;
                btnResetStack.Enabled = true;
            }
        }

        private async Task StackFolderAsync()
        {
            int rigIndex = _settings.SelectedRigIndex;
            if (rigIndex < 0 || rigIndex >= _settings.Rigs.Count) return;
            var rig = _settings.Rigs[rigIndex];

            string startDir = !string.IsNullOrWhiteSpace(rig.DestPath) ? rig.DestPath.Trim() : "";
            string folder = SelectExplorerFolder("Select Folder of Light Sub-Frames to Stack", startDir);
            if (string.IsNullOrEmpty(folder) || !Directory.Exists(folder)) return;

            btnRestack.Enabled = false;
            btnResetStack.Enabled = false;
            lblImageInfo.Text = "Scanning folder for Light sub-frames...";

            try
            {
                var scanResult = await Task.Run(() =>
                {
                    var found = new List<string>();
                    foreach (string f in SafeEnumerateFiles(folder))
                    {
                        string ext = Path.GetExtension(f).ToLowerInvariant();
                        if (!IsSubFile(f) || (IsSetAside(f) && !IsSetAside(folder + "\\"))) continue;

                        string fn = Path.GetFileName(f);
                        if (fn.StartsWith("Stacked_", StringComparison.OrdinalIgnoreCase) ||
                            fn.StartsWith("master", StringComparison.OrdinalIgnoreCase) ||
                            f.IndexOf("\\Stacked\\", StringComparison.OrdinalIgnoreCase) >= 0 ||
                            f.IndexOf("\\Masters\\", StringComparison.OrdinalIgnoreCase) >= 0)
                            continue;

                        var m = ParseAstroMetadata(f);
                        string t = (m.ImageType ?? "Light").ToLowerInvariant();
                        if (t.Contains("dark") || t.Contains("flat") || t.Contains("bias"))
                            continue;

                        found.Add(f);
                    }

                    found.Sort((a, b) => File.GetLastWriteTimeUtc(a).CompareTo(File.GetLastWriteTimeUtc(b)));

                    string targetObj = "FolderStack";
                    string targetFilter = "";
                    var filtered = new List<string>();

                    foreach (string f in found)
                    {
                        var m = ParseAstroMetadata(f);
                        if (filtered.Count == 0)
                        {
                            targetObj = !string.IsNullOrWhiteSpace(m.ObjectName) ? m.ObjectName : Path.GetFileName(folder);
                            targetFilter = m.Filter ?? "";
                        }
                        if (!string.IsNullOrEmpty(targetFilter) && !string.Equals(m.Filter, targetFilter, StringComparison.OrdinalIgnoreCase))
                            continue;

                        filtered.Add(f);
                    }

                    return new { Files = filtered, Obj = targetObj, Filter = targetFilter };
                });

                if (scanResult.Files.Count == 0)
                {
                    NightBox.Show("No valid Light FITS sub-frames were found in the selected folder.", "No Light Subs Found", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    lblImageInfo.Text = "No Light sub-frames found in selected folder.";
                    return;
                }

                                var firstMeta = await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(scanResult.Files[0]));
                bool folderLooksSeestar = firstMeta != null && (
                    (firstMeta.FullWidth == 1080 && firstMeta.FullHeight == 1920) ||
                    (firstMeta.FullWidth == 2160 && firstMeta.FullHeight == 3840) ||
                    folder.IndexOf("seestar", StringComparison.OrdinalIgnoreCase) >= 0);

                if (folderLooksSeestar)
                {
                    int ssIdx = _settings.Rigs.FindIndex(r => r.IsSeestarMode);
                    if (ssIdx >= 0) { rigIndex = ssIdx; rig = _settings.Rigs[rigIndex]; }
                }

                string useDark = (folderLooksSeestar || rig.IsSeestarMode) ? "" : rig.MasterDarkPath;
                string useFlat = (folderLooksSeestar || rig.IsSeestarMode) ? "" : rig.MasterFlatPath;
                string stackKey = string.Format("Rig{0} | {1} | {2}", rigIndex + 1, scanResult.Obj, scanResult.Filter);
                _currentStackKey = stackKey;
                _currentlyDisplayedFile = scanResult.Files[0];
                _currentlyDisplayedRigIndex = rigIndex;

                bool doAutoCrop = chkAutoCrop.Checked;
                AddLog(string.Format("[{0}] Stacking folder ({1}): {2} sub(s) for {3}...", rig.ProfileName, Path.GetFileName(folder), scanResult.Files.Count, stackKey), null, rig.ProfileName, rigIndex);

                CalibrationCache.Clear();
                LiveStackerEngine.ResetKey(stackKey);
                LiveStackerEngine.BeginTwoPass(stackKey);

                FitsPlaneData finalStack = null;
                string finalNote = "";

                for (int i = 0; i < scanResult.Files.Count; i++)
                {
                    string subPath = scanResult.Files[i];
                    lblImageInfo.Text = string.Format("Stacking {0}/{1}: {2}...", i + 1, scanResult.Files.Count, Path.GetFileName(subPath));

                    try
                    {
                        var stepRes = await Task.Run(() =>
                        {
                            var planes = FitsImageRenderer.LoadFitsPlanes(subPath);
                            CalibrationCache.ApplyCalibration(planes, useDark, useFlat);
                            FitsImageRenderer.DespecklePlanes(planes);
                            int cnt;
                            string note;
                            var stk = LiveStackerEngine.AddFrameAndGetStack(stackKey, subPath, planes, doAutoCrop, out cnt, out note);
                            return new { Stack = stk, Note = note };
                        });

                        finalStack = stepRes.Stack;
                        finalNote = stepRes.Note;
                        if (finalNote.StartsWith("Skipped"))
                            AddLog(string.Format("[{0}] {1}: {2}", rig.ProfileName, Path.GetFileName(subPath), finalNote), null, rig.ProfileName, rigIndex);
                    }
                    catch (Exception subEx)
                    {
                        AddLog(string.Format("[{0}] Skipped bad sub ({1}): {2}", rig.ProfileName, Path.GetFileName(subPath), subEx.Message), null, rig.ProfileName, rigIndex);
                    }
                }

                if (finalStack != null)
                {
                    string noteBefore = finalNote;
                    var better = await Task.Run(() => LiveStackerEngine.RefineStack(stackKey, doAutoCrop, path =>
                    {
                        var pl = FitsImageRenderer.LoadFitsPlanes(path);
                        CalibrationCache.ApplyCalibration(pl, useDark, useFlat);
                        FitsImageRenderer.DespecklePlanes(pl);
                        return pl;
                    }, (n, total) => BeginInvoke(new Action(() => lblImageInfo.Text = string.Format("Removing satellites and cosmic rays {0}/{1}...", n, total)))));
                    if (better != null) finalStack = better;
                    finalNote = noteBefore;
                }

                if (finalStack != null)
                {
                    _latestStacksByKey[stackKey] = finalStack;
                    chkLiveStackMode.Checked = true;
                    RenderPlanesToViewer(finalStack, finalNote);
                    AddLog(string.Format("[{0}] Folder stack complete: {1}", rig.ProfileName, finalNote), null, rig.ProfileName, rigIndex);
                }
            }
            catch (Exception ex)
            {
                AddLog(string.Format("[{0}] Folder stack failed: {1}", rig.ProfileName, ex.Message), null, rig.ProfileName, rigIndex);
                lblImageInfo.Text = "Folder stack failed: " + ex.Message;
            }
            finally
            {
                btnRestack.Enabled = true;
                btnResetStack.Enabled = true;
            }
        }

        private void DisplaySingleSubInViewer(string filePath, int rigIndex)

        {
            if (string.IsNullOrWhiteSpace(filePath) || !File.Exists(filePath)) return;
            _currentlyDisplayedFile = filePath;
            _currentlyDisplayedRigIndex = rigIndex;

            string darkPath = (rigIndex >= 0 && rigIndex < _settings.Rigs.Count) ? _settings.Rigs[rigIndex].MasterDarkPath : "";
            string flatPath = (rigIndex >= 0 && rigIndex < _settings.Rigs.Count) ? _settings.Rigs[rigIndex].MasterFlatPath : "";
            bool stretch = chkAutoStretch.Checked;
            int boost = _settings.StretchBoost;
            string[] boostTags = { " [STF]", " [STF+]", " [STF++]" };
            if (_trueImage == null) lblImageInfo.Text = "Rendering preview: " + Path.GetFileName(filePath) + "...";
            QueueRender(() => FitsImageRenderer.RenderFile(filePath, stretch, boost, darkPath, flatPath), stretch ? boostTags[boost] : " [Linear]", "Preview failed: ");
        }

        private void RenderPlanesToViewer(FitsPlaneData planes, string prefix)
        {
            if (planes == null) return;
            bool stretch = chkAutoStretch.Checked;
            int boost = _settings.StretchBoost;
            string[] boostTags = { " [STF]", " [STF+]", " [STF++]" };
            QueueRender(() => FitsImageRenderer.RenderPlanes(planes, stretch, boost, prefix), stretch ? boostTags[boost] : " [Linear]", "Stack render failed: ");
        }

        private static string GetQuickObjectName(string filePath, bool isFits)
        {
            if (isFits) return ParseAstroMetadata(filePath).ObjectName;
            string parent = Path.GetFileName(Path.GetDirectoryName(filePath) ?? "") ?? "Preview";
            return Regex.Replace(parent, @"[\\/:*?""<>|]", "_");
        }

        private static string NameKey(string s) { return Regex.Replace(s ?? "", @"[\s_]+", "").ToLowerInvariant(); }
        private static readonly HashSet<string> ObjectParts = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "Frames", "Lights", "Flats", "Darks", "Biases", "DarkFlats", "Master_Cal", "Stacked", "PI" };

        // An existing folder for an object is always used, so a second one is never made inside it. AstroTidy uses the same rule.
        private static string FindObjectFolder(string dest, string objName)
        {
            string want = NameKey(objName), below = null;
            for (string d = dest; !string.IsNullOrEmpty(d); below = Path.GetFileName(d), d = Path.GetDirectoryName(d))
            {
                if (NameKey(Path.GetFileName(d)) != want || (below != null && !ObjectParts.Contains(below))) continue;
                while (true)
                {
                    string up = Path.GetDirectoryName(d), up2 = string.IsNullOrEmpty(up) ? null : Path.GetDirectoryName(up);
                    if (string.IsNullOrEmpty(up2) || !Path.GetFileName(up).Equals("Frames", StringComparison.OrdinalIgnoreCase) || NameKey(Path.GetFileName(up2)) != want) return d;
                    d = up2;
                }
            }
            string exact = Path.Combine(dest, objName); if (Directory.Exists(exact) || !Directory.Exists(dest)) return exact;
            try { return Directory.GetDirectories(dest).FirstOrDefault(d => NameKey(Path.GetFileName(d)) == want) ?? exact; } catch { return exact; }
        }

        private static string GetProjectBaseForRig(RigProfile rig, string objName)
        {
            string cleanDest = rig.DestPath.Trim().TrimEnd('\\', '/');
            string root = cleanDest;

            if (rig.UseObjectFolder && !string.IsNullOrWhiteSpace(objName))
            {
                root = FindObjectFolder(cleanDest, objName);
            }

            if (rig.UseTelescopeFolder && !string.IsNullOrWhiteSpace(rig.TelescopeName))
            {
                string cleanScope = Regex.Replace(rig.TelescopeName.Trim(), @"[\\/:*?""<>|]", "_");
                root = Path.Combine(root, cleanScope);
            }

            return root;
        }
        private static string ProcessAndCopyFile(string srcFile, RigProfile rig, bool isFits, bool isStacked)
        {
            var meta = isFits
                ? ParseAstroMetadata(srcFile)
                : new AstroMetadata
                {
                    ObjectName = GetQuickObjectName(srcFile, false),
                    Filter = "Preview",
                    Exposure = "Preview",
                    ImageType = "Preview"
                };

            string projRoot = GetProjectBaseForRig(rig, meta.ObjectName);
            bool siril = rig.UseSirilLayout && !rig.IsSeestarMode;
            string baseFramesDir = Path.Combine(projRoot, "Frames");

            string lightsName = siril ? "lights" : "Lights";
            string flatsName  = siril ? "flats"  : "Flats";
            string darksName  = siril ? "darks"  : "Darks";
            string biasesName = siril ? "biases" : "Biases";

            if (siril)
            {
                Directory.CreateDirectory(Path.Combine(baseFramesDir, "process"));
                if (rig.MakeLights) Directory.CreateDirectory(Path.Combine(baseFramesDir, lightsName));
                if (rig.MakeFlats)  Directory.CreateDirectory(Path.Combine(baseFramesDir, flatsName));
                if (rig.MakeDarks)  Directory.CreateDirectory(Path.Combine(baseFramesDir, darksName));
                if (rig.MakeBiases) Directory.CreateDirectory(Path.Combine(baseFramesDir, biasesName));
            }
            else
            {
                Directory.CreateDirectory(Path.Combine(projRoot, "Stacked"));
                if (rig.MakeLights) Directory.CreateDirectory(Path.Combine(baseFramesDir, lightsName));
                if (rig.MakeFlats)  Directory.CreateDirectory(Path.Combine(baseFramesDir, flatsName));
                if (rig.MakeDarks)  Directory.CreateDirectory(Path.Combine(baseFramesDir, darksName));
                if (rig.MakeBiases) Directory.CreateDirectory(Path.Combine(baseFramesDir, biasesName));
            }

            string targetDir;
            string typeLower = (meta.ImageType ?? "Light").ToLowerInvariant();

            if (!isFits)
            {
                targetDir = Path.Combine(projRoot, "Previews");
            }
            else if (isStacked)
            {
                targetDir = Path.Combine(projRoot, "Stacked");
            }
            else if (rig.IsNinaMode && typeLower.Contains("snap"))
            {
                return null; // framing and focus test shots
            }
            else if (IsDarkFlat(typeLower))
            {
                if (!rig.MakeDarks) return null;
                targetDir = DarkFlatsFolder(baseFramesDir, rig, siril, meta.Exposure);
            }
            else if (typeLower.Contains("dark"))
            {
                if (!rig.MakeDarks) return null;
                targetDir = Path.Combine(baseFramesDir, darksName);
                if (!siril && rig.DarksByExp) targetDir = Path.Combine(targetDir, meta.Exposure);
            }
            else if (typeLower.Contains("flat"))
            {
                if (!rig.MakeFlats) return null;
                targetDir = Path.Combine(baseFramesDir, flatsName);
                if (!siril && rig.FlatsByFilter) targetDir = Path.Combine(targetDir, meta.Filter);
                if (!siril && rig.GroupFlatsByNight) targetDir = Path.Combine(targetDir, ResolveSequentialNightFolder(targetDir, srcFile, NightsShared(rig) ? Path.Combine(baseFramesDir, "Lights", rig.LightsByFilter ? meta.Filter : "") : null));
            }
            else if (typeLower.Contains("bias") || typeLower.Contains("offset"))
            {
                if (!rig.MakeBiases) return null;
                targetDir = Path.Combine(baseFramesDir, biasesName);
            }
            else
            {
                if (!rig.MakeLights) return null;
                targetDir = LightsFolder(projRoot, rig, meta, srcFile);
            }

            Directory.CreateDirectory(targetDir);
            string destFile = Path.Combine(targetDir, Path.GetFileName(srcFile));
            if (File.Exists(destFile))
                return null;

            string sigBefore = FitsIntegrity.Signature(srcFile);
            string tempFile = destFile + ".tmp";
            if (File.Exists(tempFile)) File.Delete(tempFile);

            if (isFits && new FileInfo(srcFile).Length < 1500000000L)
            {
                long expectedLen, time;
                byte[] data = DirectFile.Read(srcFile, 0, -1, out expectedLen, out time);
                System.Threading.Thread.Sleep(1500);
                if (FitsIntegrity.Signature(srcFile) != sigBefore)
                {
                    lock (_settling) { _settling.Remove(srcFile); }
                    throw new IOException("The device is still changing this file. It will be tried again automatically.");
                }
                if (FitsIntegrity.IsScrambled(data))
                {
                    lock (_settling) { _settling.Remove(srcFile); }
                    throw new InvalidDataException("scrambled");
                }
                using (var dst = new FileStream(tempFile, FileMode.CreateNew, FileAccess.Write, FileShare.None, 262144)) { dst.Write(data, 0, data.Length); dst.Flush(true); }
                if (new FileInfo(tempFile).Length != expectedLen || expectedLen < 2880 || !IsFitsFileComplete(tempFile))
                {
                    try { File.Delete(tempFile); } catch { }
                    throw new IOException(string.Format("Only {0:N0} bytes arrived. It will be tried again automatically.", data.Length));
                }
            }
            else
            {
                long expectedLen = new FileInfo(srcFile).Length;
                File.Copy(srcFile, tempFile, false);
                if (new FileInfo(tempFile).Length != expectedLen) { try { File.Delete(tempFile); } catch { } throw new IOException("The copy was incomplete. It will be tried again automatically."); }
            }

            File.Move(tempFile, destFile);
            lock (_settling) { _settling.Remove(srcFile); }
            return destFile;
        }

        private static DateTime GetNoonToNoonNightDate(string filePath)
        {
            DateTime obsTime = DateTime.MinValue;
            try
            {
                byte[] buffer = new byte[65536];
                int bytesRead = 0;
                using (var fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                {
                    bytesRead = fs.Read(buffer, 0, buffer.Length);
                }
                string header = Encoding.ASCII.GetString(buffer, 0, bytesRead);
                var mDate = Regex.Match(header, @"DATE-OBS\s*=\s*'([^']+)'");
                if (!mDate.Success) mDate = Regex.Match(header, @"name=""DATE-OBS""\s+value=""'?([^'""]+)");
                if (mDate.Success)
                {
                    DateTime parsed;
                    if (DateTime.TryParse(mDate.Groups[1].Value.Trim(), System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.AssumeUniversal | System.Globalization.DateTimeStyles.AdjustToUniversal, out parsed))
                    {
                        obsTime = parsed.ToLocalTime();
                    }
                }
            }
            catch { }

            if (obsTime == DateTime.MinValue)
            {
                var mFile = Regex.Match(Path.GetFileNameWithoutExtension(filePath), @"(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})(\d{2})");
                if (mFile.Success)
                {
                    int yr = int.Parse(mFile.Groups[1].Value);
                    int mo = int.Parse(mFile.Groups[2].Value);
                    int dy = int.Parse(mFile.Groups[3].Value);
                    int hr = int.Parse(mFile.Groups[4].Value);
                    int mn = int.Parse(mFile.Groups[5].Value);
                    int sc = int.Parse(mFile.Groups[6].Value);
                    try { obsTime = new DateTime(yr, mo, dy, hr, mn, sc); } catch { }
                }
            }

            if (obsTime == DateTime.MinValue)
            {
                try { obsTime = File.GetLastWriteTime(filePath); } catch { obsTime = DateTime.Now; }
            }

            return obsTime.AddHours(-12).Date;
        }

        private static readonly Dictionary<string, Tuple<long, long, DateTime>> _nightCache = new Dictionary<string, Tuple<long, long, DateTime>>(StringComparer.OrdinalIgnoreCase);

        // Night of a file on this PC. Remembered, so each file is only read once.
        private static DateTime CachedNightDate(string file)
        {
            var fi = new FileInfo(file); long len = fi.Length, time = fi.LastWriteTimeUtc.Ticks; Tuple<long, long, DateTime> c;
            lock (_nightCache) { if (_nightCache.TryGetValue(file, out c) && c.Item1 == len && c.Item2 == time) return c.Item3; }
            DateTime d = GetNoonToNoonNightDate(file);
            lock (_nightCache) { _nightCache[file] = Tuple.Create(len, time, d); }
            return d;
        }

        // Reads the Night_ folders in a folder. A folder's night is the one most of its files are from, so a stray file can't change it.
        private static Dictionary<DateTime, int> ReadNightFolders(string parentDir, HashSet<int> used)
        {
            var nights = new Dictionary<DateTime, int>();
            if (string.IsNullOrEmpty(parentDir) || !Directory.Exists(parentDir)) return nights;
            var found = new SortedDictionary<int, string>();
            foreach (string sub in Directory.GetDirectories(parentDir))
            {
                var m = Regex.Match(Path.GetFileName(sub), @"^Night_(\d+)$", RegexOptions.IgnoreCase); int n;
                if (m.Success && int.TryParse(m.Groups[1].Value, out n)) { found[n] = sub; }
            }
            foreach (var kv in found)
            {
                var counts = new Dictionary<DateTime, int>();
                foreach (string f in SafeEnumerateFiles(kv.Value))
                {
                    if (!IsSubFile(f)) continue;
                    try { DateTime d = CachedNightDate(f); int c; counts.TryGetValue(d, out c); counts[d] = c + 1; } catch { }
                }
                // Empty Night folders do not use up a number, as in AstroTidy
                if (SafeEnumerateFiles(kv.Value).Any()) used.Add(kv.Key);
                if (counts.Count == 0) continue;
                DateTime night = counts.OrderByDescending(c => c.Value).ThenBy(c => c.Key).First().Key;
                if (!nights.ContainsKey(night)) nights[night] = kv.Key;
            }
            return nights;
        }

        // partnerDir is the matching Flats folder for lights, or the matching Lights folder for flats, so both use the same number for a night
        private static string ResolveSequentialNightFolder(string parentDir, string filePath, string partnerDir)
        {
            DateTime night = GetNoonToNoonNightDate(filePath); int n;
            var used = new HashSet<int>(); var own = ReadNightFolders(parentDir, used);
            if (own.TryGetValue(night, out n)) return "Night_" + n;
            var usedByPartner = new HashSet<int>(); var partner = ReadNightFolders(partnerDir, usedByPartner);
            if (partner.TryGetValue(night, out n) && !used.Contains(n)) return "Night_" + n;
            return "Night_" + (used.Concat(usedByPartner).DefaultIfEmpty(0).Max() + 1);
        }

        private HashSet<string> GetConfiguredAndDismissedHosts()
        {
            var set = new HashSet<string>(_dismissedHosts, StringComparer.OrdinalIgnoreCase);
            foreach (var r in _settings.Rigs) {
                if (string.IsNullOrWhiteSpace(r.NetworkPath)) continue;
                string root = SmbConnector.GetServerRoot(r.NetworkPath).TrimStart('\\');
                if (!string.IsNullOrEmpty(root)) set.Add(root);
            }
            return set;
        }

        private async Task CheckForNewLiveDevicesAsync()
        {
            try {
                var found = await NetworkDeviceScanner.ScanAsync(GetConfiguredAndDismissedHosts()); found.RemoveAll(d => !string.IsNullOrEmpty(d.MacAddress) && _settings.Rigs.Exists(r => string.Equals(r.DeviceMac, d.MacAddress, StringComparison.OrdinalIgnoreCase)));
                if (!_isMonitoring || found.Count == 0) return;
                var dev = found[0];
                dev.RecentObject = await Task.Run(() => DetectLatestObjectOnDevice(dev.SharePath));
                _pendingDiscoveredDevice = dev;
                lblNewDeviceText.Text = string.Format("New {0} detected on network: {1}{2}", dev.DeviceType, dev.SharePath, string.IsNullOrEmpty(dev.RecentObject) ? "" : " (Target: " + dev.RecentObject + ")");
                ShowBanner(true);
            } catch { }
        }

        private async Task HotAddRigToLiveSessionAsync(DiscoveredDevice dev)
        {
            ShowBanner(false);
            string defaultDst = (CurrentRig != null && !string.IsNullOrWhiteSpace(CurrentRig.DestPath)) ? CurrentRig.DestPath.Trim() : "";
            string dest = SelectExplorerFolder("Select Destination Folder for " + dev.DeviceType + " (" + dev.Host + ")", defaultDst);
            if (string.IsNullOrEmpty(dest)) return;

            var newRig = new RigProfile { ProfileName = dev.DeviceType + " (" + dev.Host + ")", DeviceMac = dev.MacAddress ?? "", IsSeestarMode = dev.IsSeestar, NetworkPath = dev.SharePath, DestPath = dest, IncludeExisting = (CurrentRig != null && CurrentRig.IncludeExisting) }; if (!Directory.Exists(newRig.NetworkPath)) { using (var ld = new LoginDialog(newRig.ProfileName, newRig.NetworkPath, "guest", "", true)) { if (ld.ShowDialog(this) == DialogResult.OK) { newRig.NetworkPath = ld.DevicePath; newRig.Username = ld.Username; newRig.EncryptedPassword = CredentialHelper.Encrypt(ld.Password); newRig.RememberCredentials = ld.RememberCredentials; } } } string customHotName = PromptForText("Name This Rig", "Enter a custom name for this device (saved permanently):", newRig.ProfileName); if (!string.IsNullOrWhiteSpace(customHotName)) newRig.ProfileName = customHotName.Trim(); if (string.IsNullOrEmpty(newRig.DeviceMac)) newRig.DeviceMac = MacHelper.GetMac(SmbConnector.GetServerRoot(newRig.NetworkPath).TrimStart('\\'));
            _settings.Rigs.Add(newRig);
            int idx = _settings.Rigs.Count - 1;
            _settings.SelectedRigIndex = idx;
            SaveSettings();
            BindRigList();
            LoadSelectedRigToUI(); ApplyTheme();

            _seenFilesByRig[idx] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            _existingDestNamesByRig[idx] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            _touchedObjectsByRig[idx] = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            await Task.Run(() => {
                foreach (string df in SafeEnumerateFiles(dest)) _existingDestNamesByRig[idx].Add(Path.GetFileName(df).Trim());
                if (!newRig.IncludeExisting) foreach (string sf in SafeEnumerateFiles(newRig.NetworkPath)) _seenFilesByRig[idx].Add(sf);
            });
            AddLog(string.Format("[{0}] Hot-joined into active live monitoring session ({1})!", newRig.ProfileName, newRig.NetworkPath), null, newRig.ProfileName, idx);
        }

        private void AddNinaRig()
        {
            if (_isMonitoring) { NightBox.Show(this, "Stop live monitoring first, then add the N.I.N.A. PC.", "Monitoring Active", MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
            using (var dlg = new NinaSetupDialog())
            {
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                string start = (CurrentRig != null && !string.IsNullOrWhiteSpace(CurrentRig.DestPath)) ? CurrentRig.DestPath.Trim() : "";
                string dest = SelectExplorerFolder("Choose where on this PC to save the N.I.N.A. images", start);
                if (string.IsNullOrEmpty(dest)) return;
                string a = Path.GetFullPath(dest).TrimEnd('\\') + "\\", b = dlg.FolderPath.TrimEnd('\\') + "\\";
                if (a.StartsWith(b, StringComparison.OrdinalIgnoreCase)) { NightBox.Show(this, "Choose a different folder. This one is inside the folder that N.I.N.A. saves to.", "Choose Another Folder", MessageBoxButtons.OK, MessageBoxIcon.Warning); return; }
                string name = PromptForText("Name This Rig", "Enter a name for this rig:", "N.I.N.A. PC");
                if (string.IsNullOrWhiteSpace(name)) name = "N.I.N.A. PC";
                _settings.Rigs.Add(new RigProfile
                {
                    ProfileName = name.Trim(), IsNinaMode = true, NetworkPath = dlg.FolderPath, DestPath = dest,
                    Username = dlg.Username ?? "", EncryptedPassword = string.IsNullOrEmpty(dlg.Password) ? "" : CredentialHelper.Encrypt(dlg.Password),
                    RememberCredentials = true
                });
                _settings.SelectedRigIndex = _settings.Rigs.Count - 1;
                SaveSettings(); BindRigList(); LoadSelectedRigToUI(); ApplyTheme();
                AddLog("Added N.I.N.A. PC: " + dlg.FolderPath, null, name, _settings.SelectedRigIndex);
            }
        }

        private async Task RunNetworkDiscoveryWizardAsync()
        {
            lblStatus.Text = "Status: Scanning local network for ASIAIR & Seestar devices...";
            var found = await NetworkDeviceScanner.ScanAsync(GetConfiguredAndDismissedHosts()); found.RemoveAll(d => !string.IsNullOrEmpty(d.MacAddress) && _settings.Rigs.Exists(r => string.Equals(r.DeviceMac, d.MacAddress, StringComparison.OrdinalIgnoreCase)));
            foreach (var d in found) { if (string.IsNullOrEmpty(d.RecentObject)) d.RecentObject = await Task.Run(() => DetectLatestObjectOnDevice(d.SharePath)); }
            lblStatus.Text = "Status: Network scan complete (" + found.Count + " new device(s) found).";

            if (found.Count == 0) { NightBox.Show(this, "No unconfigured ASIAIR or Seestar devices were found on the network.\n\nEnsure the device is powered on and connected via Station Mode or AP Hotspot.", "No New Devices Found"); return; }

            using (var dlg = new AstroForm { Text = "Discovered Devices (Star-Party Safe Selection)", ClientSize = new Size(520, 270), StartPosition = FormStartPosition.CenterParent, FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, MinimizeBox = false }) {
                var lbl = new Label { Text = found.Count > 1 ? "Multiple devices found! Check ONLY your own telescope(s):" : "Select the device to add:", Location = new Point(14, 12), AutoSize = true };
                var clb = new NightCheckedList { Location = new Point(14, 36), Size = new Size(492, 165), CheckOnClick = true, DisplayMember = "DisplayLabel" };
                for (int i = 0; i < found.Count; i++) clb.Items.Add(found[i], found.Count == 1);
                var btnOk = new Button { Text = "Add Selected Rig(s)", Location = new Point(268, 218), Size = new Size(148, 32), DialogResult = DialogResult.OK, BackColor = Color.FromArgb(0, 120, 215), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
                var btnCancel = new Button { Text = "Cancel", Location = new Point(424, 218), Size = new Size(82, 32), DialogResult = DialogResult.Cancel };
                dlg.Controls.AddRange(new Control[] { lbl, clb, btnOk, btnCancel });
                if (dlg.ShowDialog(this) != DialogResult.OK || clb.CheckedItems.Count == 0) return;

                string defaultDst = (CurrentRig != null && !string.IsNullOrWhiteSpace(CurrentRig.DestPath)) ? CurrentRig.DestPath.Trim() : "";
                string dest = SelectExplorerFolder("Select Destination Folder for Discovered Rig(s)", defaultDst);
                if (string.IsNullOrEmpty(dest)) return;

                foreach (DiscoveredDevice d in clb.CheckedItems) {
                    if (_isMonitoring) await HotAddRigToLiveSessionAsync(d);
                    else {
                        var nr = new RigProfile { ProfileName = d.DeviceType + " (" + d.Host + ")", DeviceMac = d.MacAddress ?? "", IsSeestarMode = d.IsSeestar, NetworkPath = d.SharePath, DestPath = dest }; if (!Directory.Exists(nr.NetworkPath)) { using (var ld = new LoginDialog(nr.ProfileName, nr.NetworkPath, "guest", "", true)) { if (ld.ShowDialog(this) == DialogResult.OK) { nr.NetworkPath = ld.DevicePath; nr.Username = ld.Username; nr.EncryptedPassword = CredentialHelper.Encrypt(ld.Password); nr.RememberCredentials = ld.RememberCredentials; } } } string customName = PromptForText("Name This Rig", "Enter a custom name for this device (saved permanently):", nr.ProfileName); if (!string.IsNullOrWhiteSpace(customName)) nr.ProfileName = customName.Trim(); if (string.IsNullOrEmpty(nr.DeviceMac)) nr.DeviceMac = MacHelper.GetMac(SmbConnector.GetServerRoot(nr.NetworkPath).TrimStart('\\')); _settings.Rigs.Add(nr);
                        _settings.SelectedRigIndex = _settings.Rigs.Count - 1;
                    }
                }
                SaveSettings(); BindRigList(); LoadSelectedRigToUI(); ApplyTheme();
            }
        }

        private Form _dlgHist, _dlgCurves, _dlgSat, _dlgScnr, _dlgHubble;

        private void RefreshViewerWithAdjustments()
        {
            if (chkLiveStackMode.Checked && !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey))
                RenderPlanesToViewer(_latestStacksByKey[_currentStackKey], "Live Stack");
            else if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                DisplaySingleSubInViewer(_currentlyDisplayedFile, _currentlyDisplayedRigIndex);
        }

        private Bitmap _trueImage;
        private Func<FitsImageRenderer.RenderResult> _nextRender;
        private bool _rendering;

        // Shows the picture, tinted red in night mode. The untinted picture is kept for saving.
        private void ShowViewerImage()
        {
            if (_trueImage == null) return;
            var old = picPreview.Image;
            picPreview.Image = Night.On && !_settings.NightTrueColor ? Night.Tint(_trueImage) : _trueImage;
            if (old != null && old != _trueImage) old.Dispose();
        }

        private void SetViewerImage(Image img)
        {
            var prev = _trueImage;
            _trueImage = img as Bitmap ?? new Bitmap(img);
            ShowViewerImage();
            if (prev != null && prev != _trueImage) prev.Dispose();
            if (!_fitToWindow) ApplyViewerZoom(_zoomLevel);
        }

        // Draws one picture at a time and always finishes with the newest request, so sliders stay responsive
        private async void QueueRender(Func<FitsImageRenderer.RenderResult> job, string suffix, string failText)
        {
            _nextRender = () => { var x = job(); x.Summary += suffix; return x; };
            if (_rendering) return;
            _rendering = true;
            try
            {
                while (_nextRender != null)
                {
                    var j = _nextRender; _nextRender = null;
                    try
                    {
                        var res = await Task.Run(j);
                        if (IsDisposed) return;
                        SetViewerImage(res.Image);
                        lblImageInfo.Text = res.Summary;
                    }
                    catch (Exception ex) { if (!IsDisposed) lblImageInfo.Text = failText + ex.Message; }
                }
            }
            finally { _rendering = false; }
        }

        private void StyleToolPopup(Form dlg)
        {
            bool dark = _settings.DarkMode;
            dlg.BackColor = dark ? Color.FromArgb(18, 8, 8) : SystemColors.Control;
            dlg.ForeColor = dark ? Color.FromArgb(224, 56, 56) : SystemColors.ControlText;
            foreach (Control ctrl in dlg.Controls)
                if (ctrl is Button) { var b = (Button)ctrl; b.BackColor = dark ? Color.FromArgb(48, 17, 17) : SystemColors.Control; b.ForeColor = dark ? Color.FromArgb(224, 56, 56) : SystemColors.ControlText; b.FlatStyle = dark ? FlatStyle.Flat : FlatStyle.Standard; if (dark) b.FlatAppearance.BorderColor = Color.FromArgb(110, 28, 28); }
        }

        private void OpenHistogramTool()
        {
            if (_dlgHist != null && !_dlgHist.IsDisposed) { _dlgHist.BringToFront(); return; }
            var adj = FitsImageRenderer.ActiveAdjust;
            // Start from the automatic stretch of each channel, so opening this window does not change the picture or its colors
            Action initHist = () =>
            {
                if (adj.UseManualHist) return;
                adj.ResetHist();
                if (adj.Layers.Exists(l => l.UseHist) || !chkAutoStretch.Checked) return;
                adj.Shadow[1] = FitsImageRenderer.LastAutoShadowR; adj.Midtone[1] = FitsImageRenderer.LastAutoMidtoneR;
                adj.Shadow[2] = FitsImageRenderer.LastAutoShadowG; adj.Midtone[2] = FitsImageRenderer.LastAutoMidtoneG;
                adj.Shadow[3] = FitsImageRenderer.LastAutoShadowB; adj.Midtone[3] = FitsImageRenderer.LastAutoMidtoneB;
            };
            initHist();
            int selCh = 0, dragHandle = -1;
            var dlg = new AstroForm { Text = "Histogram Transformation", ClientSize = new Size(460, 360), MinimumSize = new Size(400, 300), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 40, Top + 90), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblInfo = new Label { Location = new Point(14, 10), Size = new Size(402, 18), Font = new Font("Consolas", 8.5f) };
            var picOut = new PictureBox { Location = new Point(14, 30), Size = new Size(432, 95), BorderStyle = BorderStyle.FixedSingle, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            var picIn = new PictureBox { Location = new Point(14, 131), Size = new Size(432, 130), BorderStyle = BorderStyle.FixedSingle, Cursor = Cursors.Hand, Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right };
            dlg.Resize += (s, e) => { int availH = Math.Max(120, dlg.ClientSize.Height - 135); picOut.Height = (int)(availH * 0.42); picIn.Top = picOut.Bottom + 6; picIn.Height = availH - picOut.Height; picOut.Invalidate(); picIn.Invalidate(); };

            Action<Graphics, PictureBox, bool> drawHistPane = (g, pb, isOut) => {
                bool dark = _settings.DarkMode; int hArea = isOut ? pb.Height : pb.Height - 16;
                g.Clear(dark ? Color.FromArgb(14, 6, 6) : Color.FromArgb(24, 26, 30));
                using (var gp = new Pen(dark ? Color.FromArgb(45, 16, 16) : Color.FromArgb(45, 48, 54)))
                    for (int i = 1; i < 4; i++) { g.DrawLine(gp, pb.Width * i / 4, 0, pb.Width * i / 4, hArea); g.DrawLine(gp, 0, hArea * i / 4, pb.Width, hArea * i / 4); }
                var data = (!string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey)) ? _latestStacksByKey[_currentStackKey] : null;
                if (data != null && data.R != null) {
                    float[][] chArr = data.IsColor ? new[] { data.R, data.G, data.B } : new[] { data.R };
                    Color[] cols = dark ? new[] { Color.FromArgb(230, 70, 70), Color.FromArgb(180, 95, 50), Color.FromArgb(150, 50, 90) } : new[] { Color.FromArgb(235, 85, 85), Color.FromArgb(85, 220, 110), Color.FromArgb(85, 155, 250) };
                    int step = Math.Max(1, data.R.Length / 25000);
                    bool col = data.IsColor, manual = adj.UseManualHist;
                    var allBins = new int[3][]; for (int k = 0; k < 3; k++) allBins[k] = new int[256];
                    for (int i = 0; i < data.R.Length; i += step) {
                        float a0 = data.R[i], a1 = col ? data.G[i] : 0f, a2 = col ? data.B[i] : 0f;
                        if (isOut) {
                            FitsImageRenderer.ApplyAllLayersAndActive(ref a0, ref a1, ref a2, col, chkAutoStretch.Checked, FitsImageRenderer.LastAutoShadowR, FitsImageRenderer.LastAutoMidtoneR, FitsImageRenderer.LastAutoShadowG, FitsImageRenderer.LastAutoMidtoneG, FitsImageRenderer.LastAutoShadowB, FitsImageRenderer.LastAutoMidtoneB);
                            a0 = FitsImageRenderer.ApplyView(a0); a1 = FitsImageRenderer.ApplyView(a1); a2 = FitsImageRenderer.ApplyView(a2);
                        } else {
                            FitsImageRenderer.ApplyLayers(ref a0, ref a1, ref a2, col);
                            if (selCh == 0) {
                                a0 = FitsImageRenderer.ApplyMtfWindow(a0, adj.Shadow[1], adj.Midtone[1], adj.Highlight[1]);
                                if (col) { a1 = FitsImageRenderer.ApplyMtfWindow(a1, adj.Shadow[2], adj.Midtone[2], adj.Highlight[2]); a2 = FitsImageRenderer.ApplyMtfWindow(a2, adj.Shadow[3], adj.Midtone[3], adj.Highlight[3]); }
                            }
                        }
                        allBins[0][Math.Max(0, Math.Min(255, (int)(a0 * 255f)))]++;
                        if (col) { allBins[1][Math.Max(0, Math.Min(255, (int)(a1 * 255f)))]++; allBins[2][Math.Max(0, Math.Min(255, (int)(a2 * 255f)))]++; }
                    }
                    for (int ci = 0; ci < chArr.Length; ci++) {
                        if (!isOut && selCh > 0 && ci != selCh - 1 && col) continue;
                        int[] rawBins = allBins[ci], bins = new int[256]; int maxB = 1;
                        for (int b = 0; b < 256; b++) { int sum = 0, cnt = 0; for (int k = -3; k <= 3; k++) if (b + k >= 0 && b + k < 256) { int wgt = 4 - Math.Abs(k); sum += rawBins[b + k] * wgt; cnt += wgt; } bins[b] = b == 0 || b == 255 ? rawBins[b] : sum / cnt; maxB = Math.Max(maxB, bins[b]); }
                        using (var pen = new Pen(cols[ci], 1.2f))
                            for (int x = 1; x < 256; x++) {
                                int x0 = (x - 1) * pb.Width / 255, x1 = x * pb.Width / 255;
                                int y0 = hArea - 1 - (int)((Math.Log(1 + bins[x - 1]) / Math.Log(1 + maxB)) * (hArea - 6));
                                int y1 = hArea - 1 - (int)((Math.Log(1 + bins[x]) / Math.Log(1 + maxB)) * (hArea - 6));
                                g.DrawLine(pen, x0, y0, x1, y1);
                            }
                    }
                }
                if (!isOut) {
                    float sh = adj.Shadow[selCh], md = adj.Midtone[selCh], hi = adj.Highlight[selCh];
                    using (var cp = new Pen(dark ? Color.FromArgb(238, 66, 66) : Color.White, 1.4f))
                        for (int x = 1; x < 256; x++) {
                            float f0 = FitsImageRenderer.ApplyMtfWindow((x - 1) / 255f, sh, md, hi), f1 = FitsImageRenderer.ApplyMtfWindow(x / 255f, sh, md, hi);
                            g.DrawLine(cp, (x - 1) * pb.Width / 255, hArea - 1 - (int)(f0 * (hArea - 2)), x * pb.Width / 255, hArea - 1 - (int)(f1 * (hArea - 2)));
                        }
                    using (var brBar = new SolidBrush(dark ? Color.FromArgb(30, 12, 12) : Color.FromArgb(40, 42, 48))) g.FillRectangle(brBar, 0, hArea, pb.Width, 16);
                    float midPos = sh + md * (hi - sh);
                    float[] markers = { sh, midPos, hi }; Color[] mCols = { Color.Black, Color.Gray, Color.White };
                    for (int m = 0; m < 3; m++) {
                        int mx = Math.Max(5, Math.Min(pb.Width - 6, (int)(markers[m] * (pb.Width - 1))));
                        Point[] tri = { new Point(mx, hArea + 2), new Point(mx - 5, hArea + 14), new Point(mx + 5, hArea + 14) };
                        using (var bTri = new SolidBrush(dark ? Color.FromArgb(220, 75, 75) : mCols[m])) g.FillPolygon(bTri, tri);
                        g.DrawPolygon(dark ? Pens.Firebrick : Pens.Silver, tri);
                    }
                }
            };

            Action updateHistUI = () => {
                lblInfo.Text = string.Format("Ch:{0} | Layers:{1} | Sh:{2:0.0000} Mid:{3:0.0000} Hi:{4:0.0000}", new[] { "RGB/K", "R", "G", "B" }[selCh], adj.Layers.Count, adj.Shadow[selCh], adj.Midtone[selCh], adj.Highlight[selCh]);
                picIn.Invalidate(); picOut.Invalidate();
            };
            picOut.Paint += (s, e) => drawHistPane(e.Graphics, picOut, true);
            picIn.Paint += (s, e) => drawHistPane(e.Graphics, picIn, false);
            picIn.MouseDown += (s, e) => {
                float x = Math.Max(0f, Math.Min(1f, (float)e.X / (picIn.Width - 1)));
                float sh = adj.Shadow[selCh], hi = adj.Highlight[selCh], mdPos = sh + adj.Midtone[selCh] * (hi - sh);
                float dSh = Math.Abs(x - sh), dMd = Math.Abs(x - mdPos), dHi = Math.Abs(x - hi);
                dragHandle = (dMd <= dSh && dMd <= dHi) ? 1 : (dSh <= dHi ? 0 : 2);
            };
            picIn.MouseMove += (s, e) => {
                if (dragHandle < 0) return;
                float x = Math.Max(0f, Math.Min(1f, (float)e.X / (picIn.Width - 1)));
                adj.UseManualHist = true;
                if (dragHandle == 0) adj.Shadow[selCh] = Math.Min(adj.Highlight[selCh] - 0.002f, x);
                else if (dragHandle == 2) adj.Highlight[selCh] = Math.Max(adj.Shadow[selCh] + 0.002f, x);
                else { float span = Math.Max(0.002f, adj.Highlight[selCh] - adj.Shadow[selCh]); adj.Midtone[selCh] = Math.Max(0.001f, Math.Min(0.999f, (x - adj.Shadow[selCh]) / span)); }
                updateHistUI(); RefreshViewerWithAdjustments();
            };
            picIn.MouseUp += (s, e) => { dragHandle = -1; };

            string[] chNames = { "RGB/K", "R", "G", "B" };
            for (int i = 0; i < 4; i++) {
                int idx = i;
                var bCh = new Button { Text = chNames[i], Location = new Point(14 + i * 54, 270), Size = new Size(50, 26), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
                bCh.Click += (s, e) => { selCh = idx; updateHistUI(); };
                dlg.Controls.Add(bCh);
            }
            var btnApply = new Button { Text = "Apply (Layer)", Location = new Point(14, 312), Size = new Size(102, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnAuto = new Button { Text = "Auto STF", Location = new Point(122, 312), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnReset = new Button { Text = "Reset Pass", Location = new Point(204, 312), Size = new Size(82, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnRevertAll = new Button { Text = "Revert All", Location = new Point(292, 312), Size = new Size(80, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(380, 312), Size = new Size(66, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            btnApply.Click += (s, e) => { adj.CommitCurrentAsLayer(); updateHistUI(); RefreshViewerWithAdjustments(); };
            btnAuto.Click += (s, e) => { adj.ResetHist(); initHist(); updateHistUI(); RefreshViewerWithAdjustments(); };
            btnReset.Click += (s, e) => { adj.ResetHist(); initHist(); updateHistUI(); RefreshViewerWithAdjustments(); };
            btnRevertAll.Click += (s, e) => { adj.ResetAll(); initHist(); updateHistUI(); RefreshViewerWithAdjustments(); };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblInfo, picOut, picIn, btnApply, btnAuto, btnReset, btnRevertAll, btnClose });
            updateHistUI(); StyleToolPopup(dlg); _dlgHist = dlg; dlg.Show(this);
        }

        private void OpenCurvesTool()
        {
            if (_dlgCurves != null && !_dlgCurves.IsDisposed) { _dlgCurves.BringToFront(); return; }
            var adj = FitsImageRenderer.ActiveAdjust;
            int selCh = 0, dragIdx = -1;
            var dlg = new AstroForm { Text = "Curves Transformation", ClientSize = new Size(440, 492), MinimumSize = new Size(390, 372), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 60, Top + 110), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblCoord = new Label { Location = new Point(14, 10), Size = new Size(312, 18), Font = new Font("Consolas", 8.5f), Text = "Click to add point | Right-click to delete" };
            var picCurve = new PictureBox { Location = new Point(14, 30), Size = new Size(412, 348), BorderStyle = BorderStyle.FixedSingle, Cursor = Cursors.Cross, Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right };
            picCurve.Resize += (s, e) => picCurve.Invalidate();

            picCurve.Paint += (s, e) => {
                bool dark = _settings.DarkMode; int W = picCurve.Width - 1, H = picCurve.Height - 1;
                e.Graphics.Clear(dark ? Color.FromArgb(14, 6, 6) : Color.FromArgb(24, 26, 30));
                using (var gp = new Pen(dark ? Color.FromArgb(45, 16, 16) : Color.FromArgb(48, 52, 58))) {
                    for (int i = 1; i < 4; i++) { e.Graphics.DrawLine(gp, W * i / 4, 0, W * i / 4, H); e.Graphics.DrawLine(gp, 0, H * i / 4, W, H * i / 4); }
                    e.Graphics.DrawLine(gp, 0, H, W, 0);
                }
                e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                var pts = adj.CurvePts[selCh];
                Color cCol = dark ? Color.FromArgb(238, 66, 66) : new[] { Color.White, Color.FromArgb(245, 90, 90), Color.FromArgb(90, 230, 115), Color.FromArgb(95, 165, 255) }[selCh];
                using (var cp = new Pen(cCol, 1.8f))
                    for (int x = 1; x <= 255; x++) {
                        float y0 = ImageAdjustParams.EvalSpline(pts, (x - 1) / 255f), y1 = ImageAdjustParams.EvalSpline(pts, x / 255f);
                        e.Graphics.DrawLine(cp, (x - 1) * W / 255f, (1f - y0) * H, x * W / 255f, (1f - y1) * H);
                    }
                for (int i = 0; i < pts.Count; i++) {
                    float px = pts[i].X * W, py = (1f - pts[i].Y) * H;
                    using (var br = new SolidBrush(dark ? Color.FromArgb(30, 12, 12) : Color.Black)) e.Graphics.FillRectangle(br, px - 4, py - 4, 8, 8);
                    using (var pen = new Pen(cCol, 1.5f)) e.Graphics.DrawRectangle(pen, px - 4, py - 4, 8, 8);
                }
            };

            picCurve.MouseDown += (s, e) => {
                int W = picCurve.Width - 1, H = picCurve.Height - 1;
                float nx = Math.Max(0f, Math.Min(1f, (float)e.X / W)), ny = Math.Max(0f, Math.Min(1f, 1f - (float)e.Y / H));
                var pts = adj.CurvePts[selCh];
                int hit = -1;
                for (int i = 0; i < pts.Count; i++) {
                    float dx = pts[i].X * W - e.X, dy = (1f - pts[i].Y) * H - e.Y;
                    if (dx * dx + dy * dy <= 64f) { hit = i; break; }
                }
                if (e.Button == MouseButtons.Right) {
                    if (hit > 0 && hit < pts.Count - 1) { pts.RemoveAt(hit); adj.RebuildCurveLuts(); picCurve.Invalidate(); RefreshViewerWithAdjustments(); }
                    return;
                }
                if (hit >= 0) dragIdx = hit;
                else {
                    pts.Add(new PointF(nx, ny));
                    pts.Sort((a, b) => a.X.CompareTo(b.X));
                    dragIdx = pts.FindIndex(p => Math.Abs(p.X - nx) < 1e-5f && Math.Abs(p.Y - ny) < 1e-5f);
                    adj.RebuildCurveLuts(); picCurve.Invalidate(); RefreshViewerWithAdjustments();
                }
            };
            picCurve.MouseMove += (s, e) => {
                int W = picCurve.Width - 1, H = picCurve.Height - 1;
                float nx = Math.Max(0f, Math.Min(1f, (float)e.X / W)), ny = Math.Max(0f, Math.Min(1f, 1f - (float)e.Y / H));
                lblCoord.Text = string.Format("In: {0:0.000}   Out: {1:0.000}", nx, ny);
                if (dragIdx < 0) return;
                var pts = adj.CurvePts[selCh];
                float minX = (dragIdx == 0) ? 0f : pts[dragIdx - 1].X + 0.01f;
                float maxX = (dragIdx == pts.Count - 1) ? 1f : pts[dragIdx + 1].X - 0.01f;
                nx = Math.Max(minX, Math.Min(maxX, nx));
                if (dragIdx == 0) nx = Math.Min(nx, pts[1].X - 0.01f); if (dragIdx == pts.Count - 1) nx = Math.Max(nx, pts[dragIdx - 1].X + 0.01f);
                pts[dragIdx] = new PointF(nx, ny);
                adj.RebuildCurveLuts(); picCurve.Invalidate(); RefreshViewerWithAdjustments();
            };
            picCurve.MouseUp += (s, e) => { dragIdx = -1; };

            var lblBp = new Label { Text = "Black point: 0.000", Location = new Point(14, 390), Size = new Size(124, 18), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var trkBp = new AstroSlider { Location = new Point(138, 386), Size = new Size(288, 26), Minimum = 0, Maximum = 500, DefaultValue = 0, Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right };
            bool syncing = false;
            Action syncBp = () => { syncing = true; float bx = adj.CurvePts[selCh][0].X; trkBp.Value = (int)Math.Round(bx * 1000f); lblBp.Text = string.Format("Black point: {0:0.000}", bx); syncing = false; };
            trkBp.ValueChanged += (s, e) =>
            {
                if (syncing) return;
                var pts = adj.CurvePts[selCh];
                float bx = trkBp.Value / 1000f;
                // Points that the black point passes over are pushed along with it, so the curve keeps its order
                pts[0] = new PointF(bx, 0f);
                for (int i = 1; i < pts.Count - 1; i++) if (pts[i].X < pts[i - 1].X + 0.01f) pts[i] = new PointF(Math.Min(0.98f, pts[i - 1].X + 0.01f), pts[i].Y);
                lblBp.Text = string.Format("Black point: {0:0.000}", bx);
                adj.RebuildCurveLuts(); picCurve.Invalidate(); RefreshViewerWithAdjustments();
            };
            picCurve.MouseUp += (s, e) => syncBp();

            string[] chNames = { "RGB/K", "R", "G", "B" };
            for (int i = 0; i < 4; i++) {
                int idx = i;
                var bCh = new Button { Text = chNames[i], Location = new Point(14 + i * 52, 418), Size = new Size(48, 25), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
                bCh.Click += (s, e) => { selCh = idx; syncBp(); picCurve.Invalidate(); };
                dlg.Controls.Add(bCh);
            }
            var btnApply = new Button { Text = "Apply (Layer)", Location = new Point(14, 450), Size = new Size(104, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnReset = new Button { Text = "Reset Curve", Location = new Point(124, 450), Size = new Size(86, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnRevertAll = new Button { Text = "Revert All", Location = new Point(216, 450), Size = new Size(80, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(356, 450), Size = new Size(70, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            btnApply.Click += (s, e) => { adj.CommitCurrentAsLayer(); syncBp(); lblCoord.Text = "Applied Layer #" + adj.Layers.Count + " | Click to add point"; picCurve.Invalidate(); RefreshViewerWithAdjustments(); };
            btnReset.Click += (s, e) => { adj.ResetCurves(); syncBp(); picCurve.Invalidate(); RefreshViewerWithAdjustments(); };
            btnRevertAll.Click += (s, e) => { adj.ResetAll(); syncBp(); lblCoord.Text = "Reverted all layers to original"; picCurve.Invalidate(); RefreshViewerWithAdjustments(); };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblCoord, picCurve, lblBp, trkBp, btnApply, btnReset, btnRevertAll, btnClose });
            syncBp(); StyleToolPopup(dlg); _dlgCurves = dlg; dlg.Show(this);
        }

        private void OpenHubbleTool()
        {
            if (_dlgHubble != null && !_dlgHubble.IsDisposed) { _dlgHubble.BringToFront(); return; }
            var adj = FitsImageRenderer.ActiveAdjust;
            adj.HasHubble = true;
            var dlg = new AstroForm { Text = "False Hubble Palette Generator (SHO / Foraxx / HOO)", ClientSize = new Size(440, 325), MinimumSize = new Size(390, 300), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 75, Top + 135), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };

            var lblPal = new Label { Location = new Point(14, 16), AutoSize = true, Text = "Narrowband Palette:" };
            var cmbPal = new ComboBox { Location = new Point(155, 13), Size = new Size(265, 25), DropDownStyle = ComboBoxStyle.DropDownList, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            cmbPal.Items.AddRange(new object[] { "Classic SHO (Hubble Gold & Cyan)", "Foraxx Dynamic SHO (Non-Linear Gold/Blue)", "Natural HOO (Bicolor Ha/OIII)", "HSO Palette" });
            cmbPal.SelectedIndex = Math.Max(0, Math.Min(3, adj.HubbleMode));

            var lblGold = new Label { Location = new Point(14, 52), Size = new Size(406, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = string.Format("Ha -> Copper/Gold Shift: {0:0}%", adj.HubbleGoldShift * 100f) };
            var trkGold = new AstroSlider { AutoSize = false, Location = new Point(10, 72), Size = new Size(416, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(0, Math.Min(100, (int)(adj.HubbleGoldShift * 100f))) };

            var lblOiii = new Label { Location = new Point(14, 114), Size = new Size(406, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = string.Format("OIII Cyan/Blue Balance: {0:0.00}x", adj.HubbleOiiiBoost) };
            var trkOiii = new AstroSlider { AutoSize = false, Location = new Point(10, 134), Size = new Size(416, 32), Minimum = 50, Maximum = 200, TickStyle = TickStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(50, Math.Min(200, (int)(adj.HubbleOiiiBoost * 100f))) };

            var lblMix = new Label { Location = new Point(14, 176), Size = new Size(406, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = string.Format("Palette Blend Amount: {0:0}%", adj.HubbleAmount * 100f) };
            var trkMix = new AstroSlider { AutoSize = false, Location = new Point(10, 196), Size = new Size(416, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(0, Math.Min(100, (int)(adj.HubbleAmount * 100f))) };

            cmbPal.SelectedIndexChanged += (s, e) => { adj.HasHubble = true; adj.HubbleMode = cmbPal.SelectedIndex; RefreshViewerWithAdjustments(); };
            trkGold.Scroll += (s, e) => { adj.HasHubble = true; adj.HubbleGoldShift = trkGold.Value / 100f; lblGold.Text = string.Format("Ha -> Copper/Gold Shift: {0:0}%", adj.HubbleGoldShift * 100f); RefreshViewerWithAdjustments(); };
            trkOiii.Scroll += (s, e) => { adj.HasHubble = true; adj.HubbleOiiiBoost = trkOiii.Value / 100f; lblOiii.Text = string.Format("OIII Cyan/Blue Balance: {0:0.00}x", adj.HubbleOiiiBoost); RefreshViewerWithAdjustments(); };
            trkMix.Scroll += (s, e) => { adj.HasHubble = true; adj.HubbleAmount = trkMix.Value / 100f; lblMix.Text = string.Format("Palette Blend Amount: {0:0}%", adj.HubbleAmount * 100f); RefreshViewerWithAdjustments(); };

            var btnApply = new Button { Text = "Apply (Layer)", Location = new Point(14, 276), Size = new Size(104, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnReset = new Button { Text = "Reset Pass", Location = new Point(124, 276), Size = new Size(84, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnRevertAll = new Button { Text = "Revert All", Location = new Point(214, 276), Size = new Size(80, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(344, 276), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            btnApply.Click += (s, e) => { adj.CommitCurrentAsLayer(); trkMix.Value = 100; lblMix.Text = "Applied Layer #" + adj.Layers.Count; RefreshViewerWithAdjustments(); };
            btnReset.Click += (s, e) => { adj.ResetHubble(); cmbPal.SelectedIndex = 0; trkGold.Value = 55; trkOiii.Value = 115; trkMix.Value = 100; lblGold.Text = "Ha -> Copper/Gold Shift: 55%"; lblOiii.Text = "OIII Cyan/Blue Balance: 1.15x"; lblMix.Text = "Palette Blend Amount: 100% (Reset)"; RefreshViewerWithAdjustments(); };
            btnRevertAll.Click += (s, e) => { adj.ResetAll(); cmbPal.SelectedIndex = 0; trkGold.Value = 55; trkOiii.Value = 115; trkMix.Value = 100; lblMix.Text = "Reverted all layers to original"; RefreshViewerWithAdjustments(); };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblPal, cmbPal, lblGold, trkGold, lblOiii, trkOiii, lblMix, trkMix, btnApply, btnReset, btnRevertAll, btnClose });
            StyleToolPopup(dlg); _dlgHubble = dlg; dlg.Show(this);
            RefreshViewerWithAdjustments();
        }

        private void OpenScnrTool()
        {
            if (_dlgScnr != null && !_dlgScnr.IsDisposed) { _dlgScnr.BringToFront(); return; }
            var adj = FitsImageRenderer.ActiveAdjust;
            adj.HasScnr = true;
            var dlg = new AstroForm { Text = "SCNR (Subtractive Chromatic Noise Reduction)", ClientSize = new Size(410, 250), MinimumSize = new Size(370, 230), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 85, Top + 145), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };

            var lblCol = new Label { Location = new Point(14, 16), AutoSize = true, Text = "Color to Remove:" };
            var cmbCol = new ComboBox { Location = new Point(145, 13), Size = new Size(245, 25), DropDownStyle = ComboBoxStyle.DropDownList, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            cmbCol.Items.AddRange(new object[] { "Red", "Green (Default - Bayer/OSC)", "Blue" });
            cmbCol.SelectedIndex = Math.Max(0, Math.Min(2, adj.ScnrColor));

            var lblMet = new Label { Location = new Point(14, 52), AutoSize = true, Text = "Protection Method:" };
            var cmbMet = new ComboBox { Location = new Point(145, 49), Size = new Size(245, 25), DropDownStyle = ComboBoxStyle.DropDownList, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            cmbMet.Items.AddRange(new object[] { "Average Neutral (Default)", "Maximum Neutral (Preserves OIII/Teal)", "Additive Mask" });
            cmbMet.SelectedIndex = Math.Max(0, Math.Min(2, adj.ScnrMethod));

            var lblAmt = new Label { Location = new Point(14, 92), Size = new Size(380, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = string.Format("Amount: {0:0.00}", adj.ScnrAmount) };
            var trkAmt = new AstroSlider { AutoSize = false, Location = new Point(10, 114), Size = new Size(390, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(0, Math.Min(100, (int)(adj.ScnrAmount * 100f))) };

            cmbCol.SelectedIndexChanged += (s, e) => { adj.HasScnr = true; adj.ScnrColor = cmbCol.SelectedIndex; RefreshViewerWithAdjustments(); };
            cmbMet.SelectedIndexChanged += (s, e) => { adj.HasScnr = true; adj.ScnrMethod = cmbMet.SelectedIndex; RefreshViewerWithAdjustments(); };
            trkAmt.Scroll += (s, e) => { adj.HasScnr = true; adj.ScnrAmount = trkAmt.Value / 100f; lblAmt.Text = string.Format("Amount: {0:0.00}", adj.ScnrAmount); RefreshViewerWithAdjustments(); };

            var btnApply = new Button { Text = "Apply (Layer)", Location = new Point(14, 200), Size = new Size(104, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnReset = new Button { Text = "Reset Pass", Location = new Point(124, 200), Size = new Size(84, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnRevertAll = new Button { Text = "Revert All", Location = new Point(214, 200), Size = new Size(80, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(320, 200), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            btnApply.Click += (s, e) => { adj.CommitCurrentAsLayer(); trkAmt.Value = 100; lblAmt.Text = "Applied Layer #" + adj.Layers.Count; RefreshViewerWithAdjustments(); };
            btnReset.Click += (s, e) => { adj.ResetScnr(); cmbCol.SelectedIndex = 1; cmbMet.SelectedIndex = 0; trkAmt.Value = 100; lblAmt.Text = "Amount: 1.00 (Reset)"; RefreshViewerWithAdjustments(); };
            btnRevertAll.Click += (s, e) => { adj.ResetAll(); cmbCol.SelectedIndex = 1; cmbMet.SelectedIndex = 0; trkAmt.Value = 100; lblAmt.Text = "Reverted all layers to original"; RefreshViewerWithAdjustments(); };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblCol, cmbCol, lblMet, cmbMet, lblAmt, trkAmt, btnApply, btnReset, btnRevertAll, btnClose });
            StyleToolPopup(dlg); _dlgScnr = dlg; dlg.Show(this);
            RefreshViewerWithAdjustments();
        }

        private void OpenSaturationTool()
        {
            if (_dlgSat != null && !_dlgSat.IsDisposed) { _dlgSat.BringToFront(); return; }
            var adj = FitsImageRenderer.ActiveAdjust;
            int dragHue = -1;
            var dlg = new AstroForm { Text = "ColorSaturation", ClientSize = new Size(450, 300), MinimumSize = new Size(400, 240), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 80, Top + 140), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblInfo = new Label { Location = new Point(14, 10), Size = new Size(392, 18), Font = new Font("Consolas", 8.5f), Text = "Drag hue nodes to boost/reduce specific colors" };
            var picSat = new PictureBox { Location = new Point(14, 30), Size = new Size(422, 185), BorderStyle = BorderStyle.FixedSingle, Cursor = Cursors.Hand, Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right };
            picSat.Resize += (s, e) => picSat.Invalidate();

            picSat.Paint += (s, e) => {
                bool dark = _settings.DarkMode; int W = picSat.Width - 1, H = picSat.Height - 16;
                e.Graphics.Clear(dark ? Color.FromArgb(14, 6, 6) : Color.FromArgb(24, 26, 30));
                int midY = H / 2;
                using (var gp = new Pen(dark ? Color.FromArgb(65, 22, 22) : Color.FromArgb(70, 75, 85))) e.Graphics.DrawLine(gp, 0, midY, W, midY);
                Color[] spec = { Color.Red, Color.Yellow, Color.Lime, Color.Cyan, Color.Blue, Color.Magenta, Color.Red };
                for (int x = 0; x <= W; x++) {
                    float t = (float)x / W * 6f; int i0 = Math.Min(5, (int)t); float f = t - i0;
                    Color c0 = spec[i0], c1 = spec[i0 + 1];
                    Color sc = dark ? Color.FromArgb((int)(c0.R * (1 - f) + c1.R * f), 15, 15) : Color.FromArgb((int)(c0.R * (1 - f) + c1.R * f), (int)(c0.G * (1 - f) + c1.G * f), (int)(c0.B * (1 - f) + c1.B * f));
                    using (var sp = new Pen(sc)) e.Graphics.DrawLine(sp, x, H + 1, x, picSat.Height - 1);
                }
                e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                using (var lp = new Pen(dark ? Color.FromArgb(238, 66, 66) : Color.White, 1.8f))
                    for (int i = 0; i < 6; i++) {
                        float x0 = i * W / 6f, x1 = (i + 1) * W / 6f;
                        float y0 = H - ((adj.HueSatGain[i] / 2f) * H), y1 = H - ((adj.HueSatGain[i + 1] / 2f) * H);
                        e.Graphics.DrawLine(lp, x0, y0, x1, y1);
                    }
                for (int i = 0; i <= 6; i++) {
                    float px = i * W / 6f, py = H - ((adj.HueSatGain[i] / 2f) * H);
                    using (var br = new SolidBrush(dark ? Color.FromArgb(40, 14, 14) : Color.Black)) e.Graphics.FillRectangle(br, px - 4, py - 4, 8, 8);
                    e.Graphics.DrawRectangle(dark ? Pens.Firebrick : Pens.White, px - 4, py - 4, 8, 8);
                }
            };

            picSat.MouseDown += (s, e) => {
                int W = picSat.Width - 1, H = picSat.Height - 16;
                for (int i = 0; i <= 6; i++) {
                    float dx = (i * W / 6f) - e.X, dy = (H - ((adj.HueSatGain[i] / 2f) * H)) - e.Y;
                    if (dx * dx + dy * dy <= 81f) { dragHue = i; break; }
                }
            };
            picSat.MouseMove += (s, e) => {
                if (dragHue < 0) return;
                int H = picSat.Height - 16;
                float gain = Math.Max(0f, Math.Min(2f, (1f - (float)e.Y / H) * 2f));
                adj.HueSatGain[dragHue] = gain;
                if (dragHue == 0) adj.HueSatGain[6] = gain;
                if (dragHue == 6) adj.HueSatGain[0] = gain;
                string[] hNames = { "Red (Ha/SII)", "Yellow", "Green", "Cyan (OIII)", "Blue", "Magenta", "Red (Ha/SII)" };
                lblInfo.Text = string.Format("Hue: {0}   Saturation Gain: {1:0.00}x", hNames[dragHue], gain);
                picSat.Invalidate(); RefreshViewerWithAdjustments();
            };
            picSat.MouseUp += (s, e) => { dragHue = -1; };

            var lblGlob = new Label { Location = new Point(14, 226), AutoSize = true, Text = "Master:", Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var trkGlob = new AstroSlider { Location = new Point(68, 220), Size = new Size(210, 30), Minimum = 0, Maximum = 250, TickStyle = TickStyle.None, Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(0, Math.Min(250, (int)(adj.GlobalSat * 100f))) };
            trkGlob.Scroll += (s, e) => { adj.GlobalSat = trkGlob.Value / 100f; lblInfo.Text = string.Format("Master Saturation: {0:0}%", adj.GlobalSat * 100f); RefreshViewerWithAdjustments(); };

            var btnApply = new Button { Text = "Apply (Layer)", Location = new Point(14, 258), Size = new Size(104, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnReset = new Button { Text = "Reset Pass", Location = new Point(124, 258), Size = new Size(84, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnRevertAll = new Button { Text = "Revert All", Location = new Point(214, 258), Size = new Size(80, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(366, 258), Size = new Size(70, 30), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            btnApply.Click += (s, e) => { adj.CommitCurrentAsLayer(); trkGlob.Value = 100; lblInfo.Text = "Applied Layer #" + adj.Layers.Count; picSat.Invalidate(); RefreshViewerWithAdjustments(); };
            btnReset.Click += (s, e) => { adj.ResetSat(); trkGlob.Value = 100; lblInfo.Text = "Reset pass to 1.00x"; picSat.Invalidate(); RefreshViewerWithAdjustments(); };
            btnRevertAll.Click += (s, e) => { adj.ResetAll(); trkGlob.Value = 100; lblInfo.Text = "Reverted all layers to original"; picSat.Invalidate(); RefreshViewerWithAdjustments(); };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblInfo, picSat, lblGlob, trkGlob, btnApply, btnReset, btnRevertAll, btnClose });
            StyleToolPopup(dlg); _dlgSat = dlg; dlg.Show(this);
        }

        private Form _dlgStars;

        private async Task<bool> RunStarNetSeparationAsync(Label statusLbl, Button runBtn)
        {
            string defaultRc = @"C:\Program Files\RC-Astro\CLI\rc-astro.exe";
            if ((string.IsNullOrWhiteSpace(_settings.StarNetExePath) || !File.Exists(_settings.StarNetExePath)) && File.Exists(defaultRc))
            {
                _settings.StarNetExePath = defaultRc; SaveSettings();
            }
            if (string.IsNullOrWhiteSpace(_settings.StarNetExePath) || !File.Exists(_settings.StarNetExePath))
            {
                using (var ofd = new OpenFileDialog { Title = "Locate RC-Astro CLI (rc-astro.exe) or StarNet++ CLI (starnet++.exe)", Filter = "Star Removal CLI (rc-astro.exe;starnet*.exe;StarXTerminator*.exe)|rc-astro.exe;starnet*.exe;StarXTerminator*.exe|All Executables (*.exe)|*.exe" })
                {
                    if (Night.File(ofd, this) != DialogResult.OK) return false;
                    _settings.StarNetExePath = ofd.FileName; SaveSettings();
                }
            }
            FitsPlaneData src = (!string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey)) ? _latestStacksByKey[_currentStackKey] : null;
            if (src == null && !string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                src = await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(_currentlyDisplayedFile));
            if (src == null) { NightBox.Show("Load a stack or FITS image first."); return false; }

            string exe = _settings.StarNetExePath;
            string exeName = Path.GetFileName(exe);
            bool isRcCli = exeName.Equals("rc-astro.exe", StringComparison.OrdinalIgnoreCase);
            bool isSxtLegacy = exeName.IndexOf("StarXTerminator", StringComparison.OrdinalIgnoreCase) >= 0;

            runBtn.Enabled = false;
            statusLbl.Text = "Preparing input image for " + Path.GetFileNameWithoutExtension(exe) + "...";
            string workDir = Path.Combine(Path.GetTempPath(), "AstroStarNet");
            Directory.CreateDirectory(workDir);
            string inFile = Path.Combine(workDir, isRcCli ? "sn_in.fit" : "sn_in.tif");
            string outFile = Path.Combine(workDir, isRcCli ? "sn_starless.fit" : "sn_starless.tif");
            string cliErr = "";
            int exitCode = 0;

            try {
                await Task.Run(() => {
                    if (File.Exists(inFile)) File.Delete(inFile);
                    if (File.Exists(outFile)) File.Delete(outFile);
                    if (isRcCli) FitsImageRenderer.SavePlanesToFits16(inFile, src, 1);
                    else FitsImageRenderer.SavePlanesToTiff16(inFile, src, true);
                });

                string args = isRcCli
                    ? string.Format("sxt \"{0}\" -o \"{1}\" --overwrite --json", inFile, outFile)
                    : (isSxtLegacy ? string.Format("-i \"{0}\" -o \"{1}\"", inFile, outFile) : string.Format("\"{0}\" \"{1}\"", inFile, outFile));

                await Task.Run(() => {
                    var psi = new System.Diagnostics.ProcessStartInfo {
                        FileName = exe,
                        Arguments = args,
                        WorkingDirectory = Path.GetDirectoryName(exe),
                        UseShellExecute = false,
                        RedirectStandardError = true,
                        RedirectStandardOutput = true,
                        CreateNoWindow = true
                    };
                    using (var proc = new System.Diagnostics.Process { StartInfo = psi }) {
                        proc.OutputDataReceived += (s, e) => {
                            if (string.IsNullOrWhiteSpace(e.Data)) return;
                            string line = e.Data.Trim();
                            string uiMsg = null;
                            if (line.Contains("\"topic\":\"modelDownload\"")) {
                                var mTot = Regex.Match(line, "\"total\":(\\d+)");
                                var mRec = Regex.Match(line, "\"received\":(\\d+)");
                                if (mTot.Success && mRec.Success) {
                                    long tot = long.Parse(mTot.Groups[1].Value), rec = long.Parse(mRec.Groups[1].Value);
                                    if (tot > 0) uiMsg = string.Format("Downloading SXT model: {0:0}% ({1:0.0} MB)...", rec * 100.0 / tot, rec / 1048576.0);
                                } else uiMsg = "Downloading SXT neural network model (first run)...";
                            } else if (line.Contains("\"event\":\"progress\"")) {
                                var mDone = Regex.Match(line, "\"done\":([0-9.]+)");
                                if (mDone.Success) uiMsg = string.Format("StarXTerminator processing: {0}%...", mDone.Groups[1].Value);
                            } else if (line.Contains("\"phase\":\"initializing\"")) {
                                uiMsg = "Initializing StarXTerminator GPU/CPU model...";
                            } else if (line.Contains("\"event\":\"error\"")) {
                                var mErr = Regex.Match(line, "\"message\":\"([^\"]+)\"");
                                cliErr = mErr.Success ? mErr.Groups[1].Value : line;
                            }
                            if (uiMsg != null && !statusLbl.IsDisposed)
                                BeginInvoke(new Action(() => { if (!statusLbl.IsDisposed) statusLbl.Text = uiMsg; }));
                        };
                        proc.ErrorDataReceived += (s, e) => { if (!string.IsNullOrWhiteSpace(e.Data) && string.IsNullOrEmpty(cliErr)) cliErr = e.Data.Trim(); };
                        proc.Start();
                        proc.BeginOutputReadLine();
                        proc.BeginErrorReadLine();
                        proc.WaitForExit();
                        exitCode = proc.ExitCode;
                    }
                });

                if (exitCode == 77) { statusLbl.Text = "RC-Astro SXT license required (run 'rc-astro license <code>' in terminal)."; return false; }
                if (!File.Exists(outFile)) { statusLbl.Text = string.IsNullOrEmpty(cliErr) ? ("CLI exited " + exitCode + " with no output.") : cliErr; return false; }

                statusLbl.Text = "Loading starless & stars layers into cache...";
                var basePlanes = isRcCli ? src : await Task.Run(() => FitsImageRenderer.LoadTiff16Planes(inFile, src.Width, src.Height, src.IsColor));
                var sl = isRcCli ? await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(outFile)) : await Task.Run(() => FitsImageRenderer.LoadTiff16Planes(outFile, src.Width, src.Height, src.IsColor));

                int len = src.Width * src.Height;
                float[] sR = new float[len], sG = src.IsColor ? new float[len] : null, sB = src.IsColor ? new float[len] : null;
                Parallel.For(0, len, i => {
                    sR[i] = Math.Max(0f, basePlanes.R[i] - sl.R[i]);
                    if (src.IsColor) { sG[i] = Math.Max(0f, basePlanes.G[i] - sl.G[i]); sB[i] = Math.Max(0f, basePlanes.B[i] - sl.B[i]); }
                });
                FitsImageRenderer.CachedStarless = sl;
                FitsImageRenderer.CachedStarsOnly = new FitsPlaneData { Width = src.Width, Height = src.Height, FullWidth = src.FullWidth, FullHeight = src.FullHeight, IsColor = src.IsColor, R = sR, G = sG, B = sB };
                FitsImageRenderer.StarlessPreview = true;
                statusLbl.Text = Path.GetFileNameWithoutExtension(exe) + " cached! Sliders now update instantaneously.";
                return true;
            }
            catch (Exception ex) { statusLbl.Text = "CLI error: " + ex.Message; return false; }
            finally { runBtn.Enabled = true; }
        }

        private Form _dlgBxt, _dlgNxt, _dlgSpcc, _dlgGrax;
        private readonly Dictionary<string, FitsPlaneData> _unprocessedStacksBackup = new Dictionary<string, FitsPlaneData>(StringComparer.OrdinalIgnoreCase);

        private async Task<bool> RunRcProductOnActiveImageAsync(string productKey, string productArgs, Label statusLbl, Button runBtn)
        {
            string defaultRc = @"C:\Program Files\RC-Astro\CLI\rc-astro.exe";
            if ((string.IsNullOrWhiteSpace(_settings.StarNetExePath) || !File.Exists(_settings.StarNetExePath)) && File.Exists(defaultRc))
            {
                _settings.StarNetExePath = defaultRc; SaveSettings();
            }
            string exe = _settings.StarNetExePath;
            if (string.IsNullOrWhiteSpace(exe) || !File.Exists(exe) || !Path.GetFileName(exe).Equals("rc-astro.exe", StringComparison.OrdinalIgnoreCase))
            {
                using (var ofd = new OpenFileDialog { Title = "Locate RC-Astro CLI (rc-astro.exe)", Filter = "RC-Astro CLI (rc-astro.exe)|rc-astro.exe|All Executables (*.exe)|*.exe" })
                {
                    if (Night.File(ofd, this) != DialogResult.OK) return false;
                    exe = _settings.StarNetExePath = ofd.FileName; SaveSettings();
                }
            }

            bool operatingOnStarless = FitsImageRenderer.StarlessPreview && FitsImageRenderer.CachedStarless != null;
            bool hasStack = !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey);
            FitsPlaneData src = operatingOnStarless
                ? FitsImageRenderer.CachedStarless
                : (hasStack ? _latestStacksByKey[_currentStackKey] : null);
            if (src == null && !string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                src = await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(_currentlyDisplayedFile));
            if (src == null) { NightBox.Show("Load a stack or FITS image first."); return false; }

            if (!operatingOnStarless && hasStack && !_unprocessedStacksBackup.ContainsKey(_currentStackKey))
                _unprocessedStacksBackup[_currentStackKey] = src;

            runBtn.Enabled = false;
            statusLbl.Text = string.Format("Preparing 16-bit FITS for {0}...", productKey.ToUpperInvariant());
            string workDir = Path.Combine(Path.GetTempPath(), "AstroStarNet"); Directory.CreateDirectory(workDir);
            string inFile = Path.Combine(workDir, "rc_in.fit"), outFile = Path.Combine(workDir, "rc_out.fit"), cliErr = "";
            int exitCode = 0;

            try {
                await Task.Run(() => {
                    if (File.Exists(inFile)) File.Delete(inFile);
                    if (File.Exists(outFile)) File.Delete(outFile);
                    FitsImageRenderer.SavePlanesToFits16(inFile, src, 1);
                });

                string fullArgs = string.Format("{0} \"{1}\" -o \"{2}\" {3} --overwrite --json", productKey, inFile, outFile, productArgs);
                await Task.Run(() => {
                    var psi = new System.Diagnostics.ProcessStartInfo { FileName = exe, Arguments = fullArgs, WorkingDirectory = Path.GetDirectoryName(exe), UseShellExecute = false, RedirectStandardError = true, RedirectStandardOutput = true, CreateNoWindow = true };
                    using (var proc = new System.Diagnostics.Process { StartInfo = psi }) {
                        proc.OutputDataReceived += (s, e) => {
                            if (string.IsNullOrWhiteSpace(e.Data)) return;
                            string line = e.Data.Trim(), uiMsg = null;
                            if (line.Contains("\"topic\":\"modelDownload\"")) uiMsg = "Downloading RC-Astro model (first run)...";
                            else if (line.Contains("\"phase\":\"initializing\"")) uiMsg = "Initializing " + productKey.ToUpperInvariant() + " GPU/CPU model...";
                            else if (line.Contains("\"event\":\"progress\"")) { var m = Regex.Match(line, "\"done\":([0-9.]+)"); if (m.Success) uiMsg = string.Format("{0} processing: {1}%...", productKey.ToUpperInvariant(), m.Groups[1].Value); }
                            else if (line.Contains("\"event\":\"error\"")) { var m = Regex.Match(line, "\"message\":\"([^\"]+)\""); cliErr = m.Success ? m.Groups[1].Value : line; }
                            if (uiMsg != null && !statusLbl.IsDisposed) BeginInvoke(new Action(() => { if (!statusLbl.IsDisposed) statusLbl.Text = uiMsg; }));
                        };
                        proc.ErrorDataReceived += (s, e) => { if (!string.IsNullOrWhiteSpace(e.Data) && string.IsNullOrEmpty(cliErr)) cliErr = e.Data.Trim(); };
                        proc.Start(); proc.BeginOutputReadLine(); proc.BeginErrorReadLine(); proc.WaitForExit(); exitCode = proc.ExitCode;
                    }
                });

                if (exitCode == 77) { statusLbl.Text = "License required (run 'rc-astro license <code>' in terminal)."; return false; }
                if (!File.Exists(outFile)) { statusLbl.Text = string.IsNullOrEmpty(cliErr) ? ("CLI exited " + exitCode) : cliErr; return false; }

                var resultPlanes = await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(outFile));
                resultPlanes.ObjectName = src.ObjectName; resultPlanes.Filter = src.Filter; resultPlanes.ExposureSec = src.ExposureSec;
                resultPlanes.FileName = src.FileName + " [" + productKey.ToUpperInvariant() + "]";
                if (operatingOnStarless)
                {
                    FitsImageRenderer.CachedStarless = resultPlanes;
                    RefreshViewerWithAdjustments();
                    statusLbl.Text = productKey.ToUpperInvariant() + " applied to starless layer (stars preserved)!";
                }
                else
                {
                    FitsImageRenderer.ClearStarCache();
                    if (hasStack) { _latestStacksByKey[_currentStackKey] = resultPlanes; chkLiveStackMode.Checked = true; }
                    RenderPlanesToViewer(resultPlanes, productKey.ToUpperInvariant());
                    statusLbl.Text = productKey.ToUpperInvariant() + " applied! Click 'Save...' to export 16-bit FITS.";
                }
                return true;
            }
            catch (Exception ex) { statusLbl.Text = "Error: " + ex.Message; return false; }
            finally { runBtn.Enabled = true; }
        }

        private void OpenGraXpertTool()
        {
            if (_dlgGrax != null && !_dlgGrax.IsDisposed) { _dlgGrax.BringToFront(); return; }
            var dlg = new AstroForm { Text = "GraXpert / Automatic Background Extraction", ClientSize = new Size(450, 265), MinimumSize = new Size(400, 240), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 60, Top + 105), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblStatusGx = new Label { Location = new Point(14, 12), Size = new Size(422, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Removes light pollution and other gradients from the sky" };

            var lblEngine = new Label { Location = new Point(14, 44), AutoSize = true, Text = "Extraction Engine:" };
            var cmbEngine = new ComboBox { Location = new Point(135, 41), Size = new Size(215, 25), DropDownStyle = ComboBoxStyle.DropDownList, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            cmbEngine.Items.AddRange(new object[] { "Built-in (nothing to install)", "GraXpert (AI, separate program)" });
            cmbEngine.SelectedIndex = (!string.IsNullOrWhiteSpace(_settings.GraXpertExePath) && File.Exists(_settings.GraXpertExePath)) ? 1 : 0;

            var btnPickGx = new Button { Text = "GraXpert...", Location = new Point(356, 40), Size = new Size(80, 27), Anchor = AnchorStyles.Top | AnchorStyles.Right };
            btnPickGx.Click += (s, e) => { using (var ofd = new OpenFileDialog { Title = "Locate GraXpert.exe", Filter = "GraXpert Executable (GraXpert*.exe)|GraXpert*.exe|All Executables (*.exe)|*.exe" }) { if (Night.File(ofd, dlg) == DialogResult.OK) { _settings.GraXpertExePath = ofd.FileName; SaveSettings(); cmbEngine.SelectedIndex = 1; lblStatusGx.Text = "GraXpert set: " + Path.GetFileName(ofd.FileName); } } };

            var lblSmooth = new Label { Location = new Point(14, 84), Size = new Size(422, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Smoothing: 0.50" };
            var trkSmooth = new AstroSlider { AutoSize = false, Location = new Point(10, 106), Size = new Size(430, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Value = 50, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            trkSmooth.Scroll += (s, e) => { lblSmooth.Text = string.Format("Smoothing: {0:0.00}", trkSmooth.Value / 100f); };

            var lblCorr = new Label { Location = new Point(14, 148), AutoSize = true, Text = "Correction:" };
            var cmbCorr = new ComboBox { Location = new Point(135, 145), Size = new Size(165, 25), DropDownStyle = ComboBoxStyle.DropDownList };
            cmbCorr.Items.AddRange(new object[] { "Subtraction", "Division" });
            cmbCorr.SelectedIndex = 0;

            var btnRun = new Button { Text = "Run Background Extraction", Location = new Point(14, 214), Size = new Size(190, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnRevert = new Button { Text = "Revert Stack", Location = new Point(212, 214), Size = new Size(98, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(360, 214), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            btnRun.Click += async (s, e) => {
                btnRun.Enabled = false;
                try {
                    if (cmbEngine.SelectedIndex == 0) {
                        bool onStarless = FitsImageRenderer.StarlessPreview && FitsImageRenderer.CachedStarless != null;
                        bool haveStack = !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey);
                        FitsPlaneData src = onStarless ? FitsImageRenderer.CachedStarless : (haveStack ? _latestStacksByKey[_currentStackKey] : null);
                        if (src == null) { lblStatusGx.Text = "Stack some images first, or use Stacker > Stack Folder."; return; }
                        float sm = trkSmooth.Value / 100f; bool divide = cmbCorr.SelectedIndex == 1;
                        lblStatusGx.Text = "Measuring the sky background...";
                        if (haveStack && !_unprocessedStacksBackup.ContainsKey(_currentStackKey)) _unprocessedStacksBackup[_currentStackKey] = _latestStacksByKey[_currentStackKey];
                        FitsPlaneData made = null;
                        string res = await Task.Run(() => {
                            made = new FitsPlaneData { Width = src.Width, Height = src.Height, FullWidth = src.FullWidth, FullHeight = src.FullHeight, IsColor = src.IsColor, BayerPattern = src.BayerPattern, Filter = src.Filter, ObjectName = src.ObjectName, ExposureSec = src.ExposureSec, FileName = src.FileName,
                                R = (float[])src.R.Clone(), G = src.G != null ? (float[])src.G.Clone() : null, B = src.B != null ? (float[])src.B.Clone() : null };
                            return FitsImageRenderer.ApplyBuiltInBackgroundExtraction(made, sm, divide);
                        });
                        if (onStarless) FitsImageRenderer.CachedStarless = made; else { _latestStacksByKey[_currentStackKey] = made; chkLiveStackMode.Checked = true; }
                        RefreshViewerWithAdjustments();
                        lblStatusGx.Text = res;
                        return;
                    }
                    if (FitsImageRenderer.CachedStarless == null) {
                        lblStatusGx.Text = "Separating stars first so GraXpert runs only on starless image...";
                        bool sepOk = await RunStarNetSeparationAsync(lblStatusGx, btnRun);
                        if (!sepOk || FitsImageRenderer.CachedStarless == null) return;
                        btnRun.Enabled = false;
                    }

                    FitsPlaneData sl = FitsImageRenderer.CachedStarless;
                    float smooth = trkSmooth.Value / 100f;
                    string corrMode = cmbCorr.SelectedIndex == 1 ? "Division" : "Subtraction";

                    {
                        string gxExe = _settings.GraXpertExePath;
                        if (string.IsNullOrWhiteSpace(gxExe) || !File.Exists(gxExe)) {
                            using (var ofd = new OpenFileDialog { Title = "Locate GraXpert.exe", Filter = "GraXpert Executable (GraXpert*.exe)|GraXpert*.exe|All Executables (*.exe)|*.exe" }) {
                                if (Night.File(ofd, dlg) != DialogResult.OK) return;
                                gxExe = _settings.GraXpertExePath = ofd.FileName; SaveSettings();
                            }
                        }
                        lblStatusGx.Text = "Running GraXpert AI silently on starless nebula...";
                        string workDir = Path.Combine(Path.GetTempPath(), "AstroStarNet"); Directory.CreateDirectory(workDir);
                        string inFile = Path.Combine(workDir, "gx_in.fit"), outFile = Path.Combine(workDir, "gx_out.fit"), gxErr = "";
                        await Task.Run(() => {
                            if (File.Exists(inFile)) File.Delete(inFile); if (File.Exists(outFile)) File.Delete(outFile);
                            FitsImageRenderer.SavePlanesToFits16(inFile, sl, 1);
                            string args = string.Format(System.Globalization.CultureInfo.InvariantCulture, "-cli -cmd background-extraction \"{0}\" -o \"{1}\" -smoothing {2:0.00} -correction {3}", inFile, outFile, smooth, corrMode);
                            var psi = new System.Diagnostics.ProcessStartInfo { FileName = gxExe, Arguments = args, WorkingDirectory = Path.GetDirectoryName(gxExe), UseShellExecute = false, RedirectStandardError = true, RedirectStandardOutput = true, CreateNoWindow = true, WindowStyle = System.Diagnostics.ProcessWindowStyle.Hidden };
                            using (var proc = System.Diagnostics.Process.Start(psi)) {
                                string se = proc.StandardError.ReadToEnd();
                                string so = proc.StandardOutput.ReadToEnd();
                                proc.WaitForExit();
                                gxErr = !string.IsNullOrWhiteSpace(se) ? se.Trim() : so.Trim();
                            }
                        });
                        if (!File.Exists(outFile)) { lblStatusGx.Text = string.IsNullOrEmpty(gxErr) ? "GraXpert CLI did not produce output." : gxErr.Split('\n')[0].Trim(); return; }
                        var resPlanes = await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(outFile));
                        resPlanes.ObjectName = sl.ObjectName; resPlanes.Filter = sl.Filter; resPlanes.ExposureSec = sl.ExposureSec; resPlanes.FileName = sl.FileName + " [GraXpert]";
                        FitsImageRenderer.CachedStarless = resPlanes;
                        FitsImageRenderer.StarlessPreview = true;
                        RefreshViewerWithAdjustments();
                        lblStatusGx.Text = "GraXpert AI background extraction applied to starless layer!";
                    }
                } catch (Exception ex) { lblStatusGx.Text = "Error: " + ex.Message; }
                finally { btnRun.Enabled = true; }
            };

            btnRevert.Click += (s, e) => {
                if (!string.IsNullOrEmpty(_currentStackKey) && _unprocessedStacksBackup.ContainsKey(_currentStackKey)) {
                    _latestStacksByKey[_currentStackKey] = _unprocessedStacksBackup[_currentStackKey];
                    FitsImageRenderer.ClearStarCache(); RefreshViewerWithAdjustments();
                    lblStatusGx.Text = "Reverted to original unprocessed stack.";
                }
            };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblStatusGx, lblEngine, cmbEngine, btnPickGx, lblSmooth, trkSmooth, lblCorr, cmbCorr, btnRun, btnRevert, btnClose });
            StyleToolPopup(dlg); _dlgGrax = dlg; dlg.Show(this);
        }

        private void OpenSpccTool()
        {
            if (_dlgSpcc != null && !_dlgSpcc.IsDisposed) { _dlgSpcc.BringToFront(); return; }
            var dlg = new AstroForm { Text = "Color Calibration (Star Photometry)", ClientSize = new Size(440, 225), MinimumSize = new Size(390, 205), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 65, Top + 115), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblStatusSpcc = new Label { Location = new Point(14, 12), Size = new Size(412, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Calibrates white balance from unsaturated stars + neutralizes sky" };

            var lblRef = new Label { Location = new Point(14, 46), AutoSize = true, Text = "White Reference / Sensor:" };
            var cmbRef = new ComboBox { Location = new Point(175, 43), Size = new Size(250, 25), DropDownStyle = ComboBoxStyle.DropDownList, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            cmbRef.Items.AddRange(new object[] { "Broadband OSC / RGB (G2V Star Reference)", "Dual-Band Ha/OIII (Seestar LP / L-eXtreme)", "Galaxy / Warm Starfield Reference" });
            cmbRef.SelectedIndex = (CurrentRig != null && CurrentRig.IsSeestarMode) ? 1 : 0;

            var chkBgNeut = new CheckBox { Text = "Background Neutralization (align R/G/B sky pedestals)", Location = new Point(14, 82), AutoSize = true, Checked = true };

            var btnRun = new Button { Text = "Run Color Calibration", Location = new Point(14, 174), Size = new Size(165, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnRevert = new Button { Text = "Revert Stack", Location = new Point(187, 174), Size = new Size(98, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(350, 174), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            btnRun.Click += async (s, e) => {
                bool hasStack = !string.IsNullOrEmpty(_currentStackKey) && _latestStacksByKey.ContainsKey(_currentStackKey);
                FitsPlaneData src = hasStack ? _latestStacksByKey[_currentStackKey] : null;
                if (src == null && !string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
                    src = await Task.Run(() => FitsImageRenderer.LoadFitsPlanes(_currentlyDisplayedFile));
                if (src == null) { NightBox.Show("Load a stack or FITS image first."); return; }

                if (hasStack && !_unprocessedStacksBackup.ContainsKey(_currentStackKey))
                {
                    _unprocessedStacksBackup[_currentStackKey] = new FitsPlaneData {
                        Width = src.Width, Height = src.Height, FullWidth = src.FullWidth, FullHeight = src.FullHeight,
                        IsColor = src.IsColor, BayerPattern = src.BayerPattern, Filter = src.Filter, ObjectName = src.ObjectName,
                        ExposureSec = src.ExposureSec, FileName = src.FileName,
                        R = (float[])src.R.Clone(), G = src.G != null ? (float[])src.G.Clone() : null, B = src.B != null ? (float[])src.B.Clone() : null
                    };
                }

                btnRun.Enabled = false;
                lblStatusSpcc.Text = "Running star photometry & background neutralization...";
                int prof = cmbRef.SelectedIndex; bool doBg = chkBgNeut.Checked;
                string summary = await Task.Run(() => FitsImageRenderer.ApplyPhotometricColorCalibration(src, prof, doBg));
                lblStatusSpcc.Text = summary;
                FitsImageRenderer.ClearStarCache();
                if (hasStack) { _latestStacksByKey[_currentStackKey] = src; chkLiveStackMode.Checked = true; }
                RenderPlanesToViewer(src, "Color calibrated");
                btnRun.Enabled = true;
            };

            btnRevert.Click += (s, e) => {
                if (!string.IsNullOrEmpty(_currentStackKey) && _unprocessedStacksBackup.ContainsKey(_currentStackKey)) {
                    _latestStacksByKey[_currentStackKey] = _unprocessedStacksBackup[_currentStackKey];
                    FitsImageRenderer.ClearStarCache();
                    RefreshViewerWithAdjustments();
                    lblStatusSpcc.Text = "Reverted to original unprocessed stack.";
                }
            };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblStatusSpcc, lblRef, cmbRef, chkBgNeut, btnRun, btnRevert, btnClose });
            StyleToolPopup(dlg); _dlgSpcc = dlg; dlg.Show(this);
        }

        private void OpenBxtTool()
        {
            if (_dlgBxt != null && !_dlgBxt.IsDisposed) { _dlgBxt.BringToFront(); return; }
            var dlg = new AstroForm { Text = "BlurXTerminator (RC-Astro Deconvolution)", ClientSize = new Size(430, 360), MinimumSize = new Size(380, 340), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 70, Top + 120), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblStatusBxt = new Label { Location = new Point(14, 12), Size = new Size(402, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Deconvolve stars & nebulosity on active stack/FITS" };

            var chkCorrectOnly = new CheckBox { Text = "Correct Only (Fix coma/astigmatism without sharpening)", Location = new Point(14, 38), AutoSize = true };
            var lblSs = new Label { Location = new Point(14, 70), Size = new Size(402, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Sharpen Stars: 0.25" };
            var trkSs = new AstroSlider { AutoSize = false, Location = new Point(10, 90), Size = new Size(410, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Value = 25, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            var lblSn = new Label { Location = new Point(14, 134), Size = new Size(402, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Sharpen Nonstellar (Nebula/Galaxy): 0.50" };
            var trkSn = new AstroSlider { AutoSize = false, Location = new Point(10, 154), Size = new Size(410, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Value = 50, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };
            var lblAsh = new Label { Location = new Point(14, 198), Size = new Size(402, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Adjust Star Halos: 0.00" };
            var trkAsh = new AstroSlider { AutoSize = false, Location = new Point(10, 218), Size = new Size(410, 32), Minimum = -50, Maximum = 50, TickStyle = TickStyle.None, Value = 0, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };

            chkCorrectOnly.CheckedChanged += (s, e) => { trkSs.Enabled = trkSn.Enabled = trkAsh.Enabled = !chkCorrectOnly.Checked; };
            trkSs.Scroll += (s, e) => { lblSs.Text = string.Format("Sharpen Stars: {0:0.00}", trkSs.Value / 100f); };
            trkSn.Scroll += (s, e) => { lblSn.Text = string.Format("Sharpen Nonstellar (Nebula/Galaxy): {0:0.00}", trkSn.Value / 100f); };
            trkAsh.Scroll += (s, e) => { lblAsh.Text = string.Format("Adjust Star Halos: {0:+0.00;-0.00;0.00}", trkAsh.Value / 100f); };

            var btnApply = new Button { Text = "Run BlurXTerminator", Location = new Point(14, 312), Size = new Size(165, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnRevert = new Button { Text = "Revert Stack", Location = new Point(187, 312), Size = new Size(98, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(340, 312), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            btnApply.Click += async (s, e) => {
                string args = chkCorrectOnly.Checked
                    ? "--correct-only"
                    : string.Format(System.Globalization.CultureInfo.InvariantCulture, "--ss {0:0.00} --sn {1:0.00} --ash {2:0.00}", trkSs.Value / 100f, trkSn.Value / 100f, trkAsh.Value / 100f);
                await RunRcProductOnActiveImageAsync("bxt", args, lblStatusBxt, btnApply);
            };
            btnRevert.Click += (s, e) => {
                if (!string.IsNullOrEmpty(_currentStackKey) && _unprocessedStacksBackup.ContainsKey(_currentStackKey)) {
                    _latestStacksByKey[_currentStackKey] = _unprocessedStacksBackup[_currentStackKey];
                    FitsImageRenderer.ClearStarCache();
                    RefreshViewerWithAdjustments();
                    lblStatusBxt.Text = "Reverted to original unprocessed stack.";
                }
            };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblStatusBxt, chkCorrectOnly, lblSs, trkSs, lblSn, trkSn, lblAsh, trkAsh, btnApply, btnRevert, btnClose });
            StyleToolPopup(dlg); _dlgBxt = dlg; dlg.Show(this);
        }

        private void OpenNxtTool()
        {
            if (_dlgNxt != null && !_dlgNxt.IsDisposed) { _dlgNxt.BringToFront(); return; }
            var dlg = new AstroForm { Text = "NoiseXTerminator (RC-Astro Denoise)", ClientSize = new Size(420, 325), MinimumSize = new Size(370, 300), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 80, Top + 140), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };
            var lblStatusNxt = new Label { Location = new Point(14, 12), Size = new Size(392, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "AI noise reduction on active stack/FITS" };

            var lblDn = new Label { Location = new Point(14, 44), Size = new Size(392, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Denoise Strength (Intensity): 0.85" };
            var trkDn = new AstroSlider { AutoSize = false, Location = new Point(10, 66), Size = new Size(400, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Value = 85, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };

            var lblDc = new Label { Location = new Point(14, 112), Size = new Size(392, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Color / Chrominance Denoise: 0.90" };
            var trkDc = new AstroSlider { AutoSize = false, Location = new Point(10, 134), Size = new Size(400, 32), Minimum = 0, Maximum = 100, TickStyle = TickStyle.None, Value = 90, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };

            var lblIt = new Label { Location = new Point(14, 180), Size = new Size(392, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = "Iterations (1 - 5): 2" };
            var trkIt = new AstroSlider { AutoSize = false, Location = new Point(10, 202), Size = new Size(400, 32), Minimum = 1, Maximum = 5, TickStyle = TickStyle.None, Value = 2, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right };

            trkDn.Scroll += (s, e) => { lblDn.Text = string.Format("Denoise Strength (Intensity): {0:0.00}", trkDn.Value / 100f); };
            trkDc.Scroll += (s, e) => { lblDc.Text = string.Format("Color / Chrominance Denoise: {0:0.00}", trkDc.Value / 100f); };
            trkIt.Scroll += (s, e) => { lblIt.Text = string.Format("Iterations (1 - 5): {0}", trkIt.Value); };

            var btnApply = new Button { Text = "Run NoiseXTerminator", Location = new Point(14, 276), Size = new Size(170, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left, Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnRevert = new Button { Text = "Revert Stack", Location = new Point(192, 276), Size = new Size(98, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(330, 276), Size = new Size(76, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };

            btnApply.Click += async (s, e) => {
                string args = string.Format(System.Globalization.CultureInfo.InvariantCulture, "--di {0:0.00} --dc {1:0.00} --it {2}", trkDn.Value / 100f, trkDc.Value / 100f, trkIt.Value);
                await RunRcProductOnActiveImageAsync("nxt", args, lblStatusNxt, btnApply);
            };
            btnRevert.Click += (s, e) => {
                if (!string.IsNullOrEmpty(_currentStackKey) && _unprocessedStacksBackup.ContainsKey(_currentStackKey)) {
                    _latestStacksByKey[_currentStackKey] = _unprocessedStacksBackup[_currentStackKey];
                    FitsImageRenderer.ClearStarCache();
                    RefreshViewerWithAdjustments();
                    lblStatusNxt.Text = "Reverted to original unprocessed stack.";
                }
            };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblStatusNxt, lblDn, trkDn, lblDc, trkDc, lblIt, trkIt, btnApply, btnRevert, btnClose });
            StyleToolPopup(dlg); _dlgNxt = dlg; dlg.Show(this);
        }

        private void OpenStarBlendTool()
        {
            if (_dlgStars != null && !_dlgStars.IsDisposed) { _dlgStars.BringToFront(); return; }
            var dlg = new AstroForm { Text = "Star Separation & Recombination (StarNet++ / StarXTerminator)", ClientSize = new Size(440, 265), MinimumSize = new Size(380, 240), StartPosition = FormStartPosition.Manual, Location = new Point(Left + 90, Top + 160), FormBorderStyle = FormBorderStyle.Sizable, MaximizeBox = true, TopMost = true };

            var lblStatusSn = new Label { Location = new Point(14, 12), Size = new Size(412, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = FitsImageRenderer.CachedStarless != null ? "Stars are separated. Adjust the sliders freely." : "Run Star Separation once, then adjust the sliders freely" };
            var btnRunSn = new Button { Text = "Run Star Separation", Location = new Point(14, 34), Size = new Size(150, 28), Font = new Font("Segoe UI", 9f, FontStyle.Bold) };
            var btnPickExe = new Button { Text = "Engine...", Location = new Point(170, 34), Size = new Size(74, 28) };
            btnPickExe.Click += (s, e) => { using (var ofd = new OpenFileDialog { Title = "Select StarNet++ or StarXTerminator CLI (.exe)", Filter = "Star Removal CLI (rc-astro.exe;starnet*.exe;StarXTerminator*.exe)|rc-astro.exe;starnet*.exe;StarXTerminator*.exe|All Executables (*.exe)|*.exe" }) { if (Night.File(ofd, dlg) == DialogResult.OK) { _settings.StarNetExePath = ofd.FileName; SaveSettings(); lblStatusSn.Text = "Engine: " + Path.GetFileName(ofd.FileName); } } };
            var chkEnable = new CheckBox { Text = "Enable Blend", Location = new Point(252, 39), AutoSize = true, Checked = FitsImageRenderer.StarlessPreview };

            var lblBlend = new Label { Location = new Point(14, 76), Size = new Size(412, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = string.Format("Star Brightness / Screen Blend: {0:0}%  (0% = Starless)", FitsImageRenderer.StarBlendAmount * 100f) };
            var trkBlend = new AstroSlider { Location = new Point(10, 96), Size = new Size(420, 32), Minimum = 0, Maximum = 150, TickStyle = TickStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(0, Math.Min(150, (int)(FitsImageRenderer.StarBlendAmount * 100f))) };

            var lblSat = new Label { Location = new Point(14, 142), Size = new Size(412, 18), Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Text = string.Format("Stars-Only Color Saturation: {0:0}%", FitsImageRenderer.StarSaturation * 100f) };
            var trkSat = new AstroSlider { Location = new Point(10, 162), Size = new Size(420, 32), Minimum = 0, Maximum = 250, TickStyle = TickStyle.None, Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right, Value = Math.Max(0, Math.Min(250, (int)(FitsImageRenderer.StarSaturation * 100f))) };

            btnRunSn.Click += async (s, e) => { if (await RunStarNetSeparationAsync(lblStatusSn, btnRunSn)) { chkEnable.Checked = true; RefreshViewerWithAdjustments(); } };
            chkEnable.CheckedChanged += (s, e) => { FitsImageRenderer.StarlessPreview = chkEnable.Checked; RefreshViewerWithAdjustments(); };
            trkBlend.Scroll += (s, e) => { FitsImageRenderer.StarBlendAmount = trkBlend.Value / 100f; lblBlend.Text = string.Format("Star Brightness / Screen Blend: {0:0}%  (0% = Starless)", FitsImageRenderer.StarBlendAmount * 100f); if (chkEnable.Checked && FitsImageRenderer.CachedStarless != null) RefreshViewerWithAdjustments(); };
            trkSat.Scroll += (s, e) => { FitsImageRenderer.StarSaturation = trkSat.Value / 100f; lblSat.Text = string.Format("Stars-Only Color Saturation: {0:0}%", FitsImageRenderer.StarSaturation * 100f); if (chkEnable.Checked && FitsImageRenderer.CachedStarless != null && trkBlend.Value > 0) RefreshViewerWithAdjustments(); };

            var btnStarless = new Button { Text = "0% (Starless)", Location = new Point(14, 214), Size = new Size(96, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnNatural = new Button { Text = "100% Blend", Location = new Point(116, 214), Size = new Size(92, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Left };
            var btnClose = new Button { Text = "Close", Location = new Point(346, 214), Size = new Size(80, 32), Anchor = AnchorStyles.Bottom | AnchorStyles.Right };
            btnStarless.Click += (s, e) => { trkBlend.Value = 0; FitsImageRenderer.StarBlendAmount = 0f; lblBlend.Text = "Star Brightness / Screen Blend: 0%  (0% = Starless)"; if (FitsImageRenderer.CachedStarless != null) RefreshViewerWithAdjustments(); };
            btnNatural.Click += (s, e) => { trkBlend.Value = 100; FitsImageRenderer.StarBlendAmount = 1.0f; lblBlend.Text = "Star Brightness / Screen Blend: 100%  (0% = Starless)"; if (FitsImageRenderer.CachedStarless != null) RefreshViewerWithAdjustments(); };
            btnClose.Click += (s, e) => dlg.Close();

            dlg.Controls.AddRange(new Control[] { lblStatusSn, btnRunSn, btnPickExe, chkEnable, lblBlend, trkBlend, lblSat, trkSat, btnStarless, btnNatural, btnClose });
            StyleToolPopup(dlg); _dlgStars = dlg; dlg.Show(this);
        }

        private void SetDarkMode(bool enabled)
        {
            _settings.DarkMode = enabled;
            SaveSettings();
            _isLoadingUI = true;
            if (mnuOptDarkMode != null) mnuOptDarkMode.Checked = enabled;
            if (btnTopDarkMode != null) btnTopDarkMode.Text = enabled ? "Day Mode" : "Night Mode";
            _isLoadingUI = false;
            Night.On = enabled;
            ApplyTheme();
            var open = new List<Form>(); foreach (Form x in Application.OpenForms) open.Add(x);
            foreach (Form f in open) if (f != this) { ThemeWindow(f); f.Invalidate(true); }
            ShowViewerImage();
            Night.Refresh();
            if (_guideForm != null && !_guideForm.IsDisposed) LoadGuide(null);
        }

        private static Bitmap HelpIcon(bool dark)
        {
            var bmp = new Bitmap(22, 22);
            using (var g = Graphics.FromImage(bmp))
            {
                g.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                using (var br = new SolidBrush(dark ? Color.FromArgb(110, 24, 24) : Color.FromArgb(0, 115, 220)))
                using (var tb = new SolidBrush(dark ? Night.Bright : Color.White))
                using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                using (var fnt = new Font("Segoe UI", 10f, FontStyle.Bold))
                {
                    g.FillEllipse(br, 1, 1, 19, 19);
                    g.DrawString("?", fnt, tb, new RectangleF(1, 1, 19, 20), sf);
                }
            }
            return bmp;
        }

        private readonly HashSet<Form> _themed = new HashSet<Form>();

        // Applies the current mode to a pop-up window
        private void ThemeWindow(Form f)
        {
            bool dark = _settings.DarkMode;
            Night.TitleBar(f);
            if (!dark && !_themed.Contains(f)) return;
            if (_themed.Add(f)) f.Disposed += (s, e) => _themed.Remove(f);
            f.BackColor = dark ? Night.Back : SystemColors.Control;
            f.ForeColor = dark ? Night.Text : SystemColors.ControlText;
            ApplyThemeRecursive(f, dark, dark ? Night.Back : SystemColors.Control, dark ? Night.Input : SystemColors.Window, dark ? Night.Button : SystemColors.Control, f.ForeColor, dark ? Night.Dim : Color.DimGray);
        }

        public void PrepareWindow(Form f)
        {
            ThemeWindow(f);
            foreach (Control c in f.Controls) { var lb = c as Label; if (lb != null && !lb.Text.Contains("&&")) lb.UseMnemonic = false; }
            f.Shown += (s, e) => { if (Night.On) foreach (Control c in f.Controls) { var tb = c as TextBox; if (tb != null) { tb.SelectionStart = tb.TextLength; tb.SelectionLength = 0; } } };
            var tip = new NightTip();
            f.Disposed += (s, e) => tip.Dispose();
            string label = "";
            var counts = new Dictionary<string, int>();
            var all = new List<Control>(); foreach (Control c in f.Controls) all.Add(c);
            // Buttons that were added first still follow the label order, so text-less controls use the label before them
            foreach (Control c in all)
            {
                if (c is NightCover) continue;
                string kind = c.GetType().Name; int n; counts.TryGetValue(kind, out n); counts[kind] = n + 1;
                string own = c is Label || c is ButtonBase ? c.Text : "";
                string t = FindTip(f.Text, own != "" ? own : "#" + kind + n);
                if (t == null && !(c is Label)) t = FindTip(f.Text, label);
                if (t == null && !(c is Label) && !(c is TextBoxBase)) t = FindTip(f.Text, "#" + kind + n);
                if (c is Label) { label = c.Text; if (t == null) t = FindTip(f.Text, "#Label" + n); }
                if (t == null) continue;
                tip.Set(c, t);
                foreach (Control k in f.Controls) if (k is NightCover && ((NightCover)k).Target == c) tip.Set(k, t);
            }
            Tips[f] = tip; f.Disposed += (s, e) => Tips.Remove(f);
        }
        public readonly Dictionary<Form, NightTip> Tips = new Dictionary<Form, NightTip>();

        private static string FindTip(string title, string text)
        {
            if (string.IsNullOrEmpty(text)) return null;
            string any = null;
            foreach (string raw in DialogTipText.Split('\n'))
            {
                string line = raw.Trim('\r'); int a = line.IndexOf('|'), b = line.IndexOf('|', a + 1); if (b < 0) continue;
                string w = line.Substring(0, a), k = line.Substring(a + 1, b - a - 1);
                bool hit = k.Length <= 2 || w == "*" && k != "Black point:" ? text == k : text.StartsWith(k, StringComparison.Ordinal);
                if (!hit) continue;
                if (w == "*") any = line.Substring(b + 1); else if (title.StartsWith(w, StringComparison.OrdinalIgnoreCase)) return line.Substring(b + 1);
            }
            return any;
        }

        private NightTip _menuTip;
        private void SetupMenuTips()
        {
            _menuTip = new NightTip();
            var map = new Dictionary<string, string>();
            foreach (string raw in MenuTipText.Split('\n')) { string line = raw.Trim('\r'); int a = line.IndexOf('|'); if (a > 0) map[line.Substring(0, a)] = line.Substring(a + 1); }
            Action<ToolStripItemCollection> walk = null;
            walk = items =>
            {
                foreach (ToolStripItem it in items)
                {
                    if (it is ToolStripSeparator) continue;
                    string key = (it.Text ?? "").Replace("&&", "\u0001").Replace("&", "").Replace("\u0001", "&"), t;
                    if (it == btnTopHelp) t = "Opens the user guide (F1).";
                    else if (!map.TryGetValue(key, out t)) { MissingMenuTips.Add(key); continue; }
                    it.Tag = t; it.ToolTipText = ""; it.AutoToolTip = false;
                    ToolStripItem item = it;
                    item.MouseHover += (s, e) =>
                    {
                        var host = item.GetCurrentParent(); if (host == null || !host.Visible) return;
                        string text = item == btnTopDarkMode ? (Night.On ? map["Day Mode"] : map["Night Mode"]) : (string)item.Tag;
                        bool drop = host is ToolStripDropDown;
                        _menuTip.Show(NightTip.Wrap(text), host, drop ? host.Width + 4 : item.Bounds.X, drop ? item.Bounds.Y : host.Height + 4, 20000);
                    };
                    item.MouseLeave += (s, e) => { var host = item.GetCurrentParent(); if (host != null) _menuTip.Hide(host); };
                    item.Click += (s, e) => { var host = item.GetCurrentParent(); if (host != null) _menuTip.Hide(host); };
                    var dd = it as ToolStripDropDownItem; if (dd != null) { dd.DropDown.ShowItemToolTips = false; walk(dd.DropDownItems); }
                }
            };
            menuMain.ShowItemToolTips = false; mnuRestack.ShowItemToolTips = false;
            walk(menuMain.Items); walk(mnuRestack.Items);
        }
        public readonly List<string> MissingMenuTips = new List<string>();

        private const string MenuTipText = @"File|Open, save and exit.
Rigs|Add, connect and manage your ASIAIR, Seestar and N.I.N.A. devices.
Tools|Check, repair and organize your saved files.
Stacker|Stack your images and adjust how they look.
Options|App settings and night mode options.
Help|User guide, tour, tips and updates.
Open FITS / Image...|Opens one image from this PC in the live preview.
Save Stack FITS / Preview...|Saves the current stack or image as FITS, TIFF, PNG or JPG.
Save App Log...|Saves the activity log to a text file.
Exit|Closes AstroPull. Monitoring stops.
Auto-Discover Devices on Network...|Scans your network for ASIAIR and Seestar devices that are not set up yet.
Add New Rig...|Adds an empty rig that you fill in yourself. Use this if the scan finds nothing.
Add N.I.N.A. PC...|Sets up a PC running N.I.N.A., with step-by-step instructions.
Rename Selected Rig...|Changes the name of the rig shown in the list.
Remove Selected Rig|Removes the rig from the list. Your images are not deleted.
Login / Connect to Rig...|Signs in to the selected device and can remember the login.
Fetch Device Session Logs Now|Copies the ASIAIR or Seestar logs to this PC.
Blink & Grade...|Shows your light frames one after another, stretched, and grades each one by star size, star shape, clouds, trails and sky brightness. You choose which frames to move out.
Review Bad Frames...|Shows the frames that were set aside, so you can keep them or send them to the Recycle Bin.
Verify & Repair Damaged Files...|Checks a folder for incomplete or scrambled images, and replaces them from the device if it is connected.
Open Session Folder in AstroTidy...|Opens the current target's folder in AstroTidy.
Sort Existing Folder by Night...|Sorts Light frames that you already have into Night_1, Night_2 and so on.
Apply Siril Ready Preset...|Uses the layout that Siril's scripts expect, inside the Frames folder.
Apply PixInsight (WBPP) Preset...|Uses a folder layout that suits PixInsight's WBPP script.
Re-stack Current Session|Stacks this session again and removes satellite trails. Use it after changing darks or flats.
Re-stack All Object Sessions|Stacks every saved night of this object and filter.
Stack Folder...|Stacks all Light frames in a folder you choose.
GraXpert / Background Extraction...|Removes light pollution and other sky gradients.
Photometric Color Calibration...|Balances the colors using the stars in the image.
Histogram Transformation...|Adjusts the black point, midtones and white point.
Curves Transformation...|Adjusts contrast with a curve, for all colors or one at a time.
Color Saturation...|Makes colors stronger or weaker, all together or one at a time.
False Hubble Palette (SHO / HOO / Foraxx)...|Gives narrowband or dual-band images Hubble-style colors.
SCNR (Remove Green/Color Cast)...|Removes a green, red or blue color cast.
Invert Image (Commit Layer)|Shows the image as a negative, which can make faint detail easier to see.
BlurXTerminator (Deconvolution)...|Sharpens stars and nebula. Needs RC-Astro's separate paid program.
NoiseXTerminator (Denoise)...|Removes noise. Needs RC-Astro's separate paid program.
Star Separation & Recombination...|Splits stars and nebula so you can adjust them separately. Needs StarNet++ or StarXTerminator.
Cycle Stretch (STF / STF+ / STF++)|Changes how strongly faint detail is brightened on screen.
Reset Live Stack Buffer|Empties the live stack and starts again with the next image. Saved files are not touched.
Download ASIAIR/Seestar session logs on Stop|Copies the device logs each time you stop monitoring.
Auto-save App Log to object Logs folder on Stop|Saves the activity log each time you stop monitoring.
Night: show preview in true color|In night mode, shows the image in its real colors instead of red. This is brighter for your eyes.
Night: turn the whole screen red|In night mode, turns everything on the screen red, including other programs. It goes back to normal when you turn this off or close AstroPull.
Clouds and Obstructions|Finds light frames with clouds, or with something blocking the view, and moves them to the _Obstructed folder of the object.
Off|Does not check for clouds or obstructions.
Relaxed: only frames that are almost lost|Moves a frame only when most of the stars are gone.
Normal (recommended)|Moves a frame when its stars are less than half as bright as in your clear frames, or part of the view is blocked.
Strict: thin clouds too|Also moves frames with thin clouds. Good frames taken low in the sky can be moved too.
What's New...|Lists what is new and what was fixed in this version.
License Agreement...|Shows the license terms again.
Open Complete User Guide...|Opens the full guide, including how to connect each device by hand.
Run Interactive Guided Tour...|A short walk through the main window.
Tips & Tricks (ASIAIR, Seestar, Siril & PixInsight)...|Helpful tips for everyday use.
Keyboard Shortcuts & Controls...|Lists the keyboard shortcuts and mouse controls.
Check for Updates...|Looks for a newer version of AstroPull.
About AstroPull|Shows the version number.
Re-stack Current Session (apply new calibration)|Stacks this session again and removes satellite trails. Use it after changing darks or flats.
Re-stack All Object Sessions (include previous nights)|Stacks every saved night of this object and filter.
Build Color From All Saved Filters (this object)|Stacks each saved filter of this object, then combines them using the Color box setting.
Night Mode|Switches the whole app to dim red to protect your night vision.
Day Mode|Switches back to normal colors.
Reset All Image Adjustments|Removes every image adjustment and shows the original stack.";

        private const string DialogTipText = @"Blink|P: play|Keyboard shortcuts for this window.
Blink|Show:|Shows only one filter, one grade, frames with trails, or the frames you have checked.
Blink|Check frames that score|Type a score, then click Check to mark every shown frame below it.
Blink|Check|Marks every shown frame that scores below this number. Nothing moves until you click Execute.
Blink|Uncheck All|Takes the mark off every shown frame.
Blink|Previous|Shows the previous frame. Shortcut: Left arrow.
Blink|Play|Shows the frames in the list one after another. Shortcut: P.
Blink|Next|Shows the next frame. Shortcut: Right arrow.
Blink|Images per second|How fast the frames change.
Blink|Zoom:|Switches between the whole image and full size. At full size, drag to look around. Shortcut: Z.
Blink|Mark trails|Draws dashed lines beside satellite and airplane trails. Shortcut: T.
Blink|Move the discarded|Choose where the checked frames go. Nothing is deleted.
Blink|A ""_Rejected""|Moves them to a _Rejected folder directly inside the object folder, sorted by filter.
Blink|This folder:|Moves them to a folder that you choose.
Blink|Browse...|Chooses the folder for the discarded frames.
Blink|Save This List...|Saves the grades, measurements and reasons as a spreadsheet.
Blink|Execute:|Asks if you are sure, then moves the checked frames.
Blink|Close|Closes this window. Frames you have not moved stay where they are.
Blink|#DataGridView0|Click a line to see the frame. Click a column title to sort. Check a frame to discard it.
Blink|#TextBox0|The score of this frame and the reasons for it.
Blink|#NumericUpDown0|Frames that score below this number are checked.
Blink|#ComboBox0|Shows only one filter, one grade, frames with trails, or the frames you have checked.
*|I have read the license terms and I accept them|Check this box to be able to continue.
*|I Accept|Accepts the license and opens AstroPull.
*|Decline|Closes AstroPull.
*|Got It|Closes this window. You can open it again from the Help menu.
Review Bad Frames|Previous|Shows the previous frame. Shortcut: Left arrow.
Review Bad Frames|Next|Shows the next frame. Shortcut: Right arrow.
Review Bad Frames|Keep (K)|Marks this frame to keep and goes to the next one. Frames that were set aside go back into Frames.
Review Bad Frames|Discard (D)|Marks this frame for the Recycle Bin and goes to the next one.
Review Bad Frames|No Choice (U)|Takes the mark off. The frame stays where it is.
Review Bad Frames|Stretch:|Changes how strongly faint detail is brightened: STF, STF+ or STF++. Shortcut: S.
Review Bad Frames|Zoom:|Switches between the whole image and full size. At full size, drag to look around. Shortcut: Z.
Review Bad Frames|Keep All|Marks every frame in the list to keep.
Review Bad Frames|Discard All|Marks every frame in the list for the Recycle Bin.
Review Bad Frames|Other Folder...|Looks through the frames in another folder.
Review Bad Frames|Apply My Choices...|Moves kept frames back and sends discarded ones to the Recycle Bin. It asks first.
Review Bad Frames|Close|Closes this window. It asks if you marked frames and have not applied them.
Review Bad Frames|#ListBox0|The frames to review. Press Space to switch between Keep and Discard.
*|#TextBox0|Scroll down to read everything.
*|Apply (Layer)|Keeps this change and starts a fresh pass on top of it. You can stack several passes. The original data is never altered.
*|Reset Pass|Undoes only the change you are making now. Passes you have already applied stay.
*|Reset Curve|Puts the curve back to a straight line. Passes you have already applied stay.
*|Revert All|Removes every pass from all of the image tools and goes back to the original look.
*|Revert Stack|Puts back the stack as it was before background, color, sharpening or denoise tools were run.
*|Close|Closes this window.
*|Cancel|Closes this window without changing anything.
*|OK|Accepts and closes this window.
*|Yes|Answers yes to the question above.
*|No|Answers no to the question above.
*|RGB/K|Works on all colors together. Use this one first, or for mono images.
*|R|Works on the red channel only.
*|G|Works on the green channel only.
*|B|Works on the blue channel only.
*|Black point:|Drag right to darken the sky. Everything at or below this level becomes black. Double-click the slider for the default.
Histogram|Auto STF|Sets the shadows and midtones automatically from your image. A good starting point.
Histogram|#PictureBox0|How the tones look after all adjustments.
Histogram|#PictureBox1|How the tones look before this pass. Drag the three triangles: left is the black point, middle is the brightness, right is the white point.
Histogram|#Label0|The channel, the number of applied passes and the current slider values.
Curves|#PictureBox0|Click to add a point and drag it. Up brightens, down darkens. Drag the end points sideways for the black and white points. Right-click a point to remove it.
Curves|#Label0|The input and output level under the mouse.
False|Narrowband Palette:|Which color recipe to use. It is made for narrowband data, or for color cameras with a dual-band filter.
False|Ha ->|How far the hydrogen signal moves from green toward gold.
False|OIII|How strong the blue (oxygen) signal is.
False|Palette Blend|How much of the palette is mixed with the original colors.
SCNR|Color to Remove:|The color cast to remove. Green is almost always the right choice.
SCNR|Protection Method:|Average Neutral suits most images. Maximum Neutral is gentler and keeps teal (OIII) areas. Additive Mask is the gentlest.
SCNR|Amount|How strongly the color is removed. Image brightness is preserved.
ColorSaturation|#PictureBox0|Drag a point up to make that color stronger, or down to make it weaker.
ColorSaturation|Master:|Color strength for the whole image. The dark sky is protected, so color noise is not boosted.
ColorSaturation|#Label0|Shows the color and strength you are changing.
GraXpert|Extraction Engine:|The built-in engine is fast and needs nothing installed. GraXpert is a free separate program that uses an AI model.
GraXpert|GraXpert...|Choose where GraXpert.exe is on this PC.
GraXpert|Smoothing|Higher values follow only large, gentle gradients. Lower values follow more complex ones, but can start to remove faint nebula.
GraXpert|Correction:|Subtraction removes light pollution. Division corrects dark corners caused by the telescope (vignetting).
GraXpert|Run Background Extraction|Removes sky gradients from the image. Use Revert Stack to undo it.
Color Calibration|White Reference / Sensor:|What kind of image this is, so the star colors are balanced correctly.
Color Calibration|Background Neutralization|Also makes the sky background a neutral gray. Recommended.
Color Calibration|Run Color Calibration|Balances the colors using the stars in your image. Works on color images only.
BlurXTerminator|Correct Only|Fixes misshapen stars without sharpening anything.
BlurXTerminator|Sharpen Stars|How much to tighten the stars. About 0.25 looks natural.
BlurXTerminator|Sharpen Nonstellar|How much to sharpen nebulae and galaxies.
BlurXTerminator|Adjust Star Halos|Negative values shrink the glow around stars. Positive values enlarge it.
BlurXTerminator|Run BlurXTerminator|Sharpens the stack. Needs RC-Astro's separate paid program on this PC.
NoiseXTerminator|Denoise Strength|How much noise to remove. Lower it if the image starts to look plastic.
NoiseXTerminator|Color / Chrominance|How much color noise to remove.
NoiseXTerminator|Iterations|More iterations clean up more thoroughly but take longer. 2 is usually enough.
NoiseXTerminator|Run NoiseXTerminator|Removes noise from the stack. Needs RC-Astro's separate paid program on this PC.
Star Separation|Run Star Separation|Splits the image into stars and nebula, so you can adjust each one. Needs StarNet++ (free) or StarXTerminator (paid) on this PC.
Star Separation|Engine...|Choose the star removal program on this PC.
Star Separation|Enable Blend|Shows the image rebuilt from the separate star and nebula layers.
Star Separation|Star Brightness|How bright the stars are when added back. 0% shows only the nebula.
Star Separation|Stars-Only|How colorful the stars are.
Star Separation|0% (Starless)|Shows the nebula without any stars.
Star Separation|100% Blend|Puts the stars back at their normal brightness.
Discovered|Add Selected Rig(s)|Adds the checked devices to your rig list.
Discovered|Multiple devices|Check only your own equipment. At a star party, other people's devices can appear here.
Discovered|Select the device|Check the device you want to add.
Connect to|Device Network Path:|The network address and folder of the device, for example \\ASIAIR\EMMC Images.
Connect to|User name|For an ASIAIR or Seestar, try guest with no password. For a N.I.N.A. PC, use the Windows user name of that PC.
Connect to|Password:|Leave this empty for guest. For a N.I.N.A. PC, use its Windows password, not the PIN.
Connect to|Save credentials|Remembers the login, encrypted for your Windows account, so monitoring can connect by itself.
Connect to|Connect Now|Connects using the details above.
Add a N.I.N.A.|Mini PC's name|The mini PC's name is in its Settings > System > About, next to Device name.
Add a N.I.N.A.|Windows user name|The user name you sign in with on the mini PC. For a Microsoft account, use its email address.
Add a N.I.N.A.|Windows password|The full Windows password. The PIN does not work over the network.
Add a N.I.N.A.|Find Shared Folders|Looks up the folders that the mini PC shares.
Add a N.I.N.A.|N.I.N.A. image folder|The shared folder where N.I.N.A. saves its images.
Add a N.I.N.A.|Connect|Checks that the folder can be opened, then continues.
Welcome|Skip Tour|Closes the tour. You can run it again from the Help menu.
Welcome|< Back|Goes back one step.
Welcome|Next >|Goes to the next step.
Welcome|Finish|Closes the tour.";

        // Red outlines for the controls inside a window, drawn by the window itself
        private void DrawFrames(Control parent, Graphics g)
        {
            if (!_settings.DarkMode) return;
            using (var pen = new Pen(Night.Line))
                foreach (Control c in parent.Controls)
                    if (c.Visible && _framed.Contains(c)) g.DrawRectangle(pen, c.Left - 1, c.Top - 1, c.Width + 1, c.Height + 1);
        }
        private readonly HashSet<Control> _framed = new HashSet<Control>();
        private void NightParentPaint(object s, PaintEventArgs e) { DrawFrames((Control)s, e.Graphics); }
        private void Frame(Control c)
        {
            if (_framed.Add(c)) c.Disposed += (s, e) => _framed.Remove(c);
            if (c.Parent != null && !(c.Parent is GroupBox)) { c.Parent.Paint -= NightParentPaint; if (_settings.DarkMode) c.Parent.Paint += NightParentPaint; }
        }

        private void DarkListDraw(object s, DrawItemEventArgs e)
        {
            var lb = (ListBox)s; if (e.Index < 0 || e.Index >= lb.Items.Count) return;
            bool sel = (e.State & DrawItemState.Selected) != 0;
            using (var b = new SolidBrush(sel ? Night.Hot : Night.Input)) e.Graphics.FillRectangle(b, e.Bounds);
            TextRenderer.DrawText(e.Graphics, lb.GetItemText(lb.Items[e.Index]), lb.Font, new Point(e.Bounds.X + 1, e.Bounds.Y), sel ? Night.Bright : Night.Text, TextFormatFlags.NoPrefix);
        }

        private void Cover(Control target)
        {
            NightCover cover = null;
            foreach (Control c in target.Parent.Controls) if (c is NightCover && ((NightCover)c).Target == target) cover = (NightCover)c;
            if (cover == null)
            {
                if (!_settings.DarkMode) return;
                cover = new NightCover(target);
                target.Parent.Controls.Add(cover);
                if (_toolTip != null && target.FindForm() == this) cover.Paint += (s, e) => { if (cover.Tag == null) { cover.Tag = "tip"; string t = _toolTip.GetToolTip(target); if (!string.IsNullOrEmpty(t)) _toolTip.SetToolTip(cover, t); } };
            }
            cover.Place(); cover.Font = target.Font;
            cover.Visible = _settings.DarkMode && (target is ComboBox || !target.Enabled);
            if (cover.Visible) cover.BringToFront();
        }

        private void ApplyTheme()
        {
            bool dark = _settings.DarkMode;
            Night.On = dark;
            Night.SystemParts();
            Color bgForm = dark ? Color.FromArgb(14, 4, 4) : SystemColors.Control;
            Color bgBox = dark ? Color.FromArgb(24, 10, 10) : SystemColors.Control;
            Color bgInput = dark ? Color.FromArgb(34, 14, 14) : SystemColors.Window;
            Color bgBtn = dark ? Color.FromArgb(52, 18, 18) : SystemColors.Control;
            Color fgMain = dark ? Color.FromArgb(224, 56, 56) : SystemColors.ControlText;
            Color fgDim = dark ? Color.FromArgb(170, 44, 44) : Color.DimGray;

            BackColor = bgForm;
            ForeColor = fgMain;
            Night.TitleBar(this);
            if (btnTopHelp != null) btnTopHelp.Image = HelpIcon(dark);
            pnlNewDeviceBanner.BackColor = dark ? Color.FromArgb(44, 10, 10) : Color.FromArgb(225, 245, 228);
            lblNewDeviceText.ForeColor = dark ? Night.Bright : Color.FromArgb(20, 90, 35);
            btnJoinNewDevice.BackColor = dark ? Color.FromArgb(96, 22, 22) : Color.FromArgb(30, 140, 55);
            btnJoinNewDevice.ForeColor = dark ? Night.Bright : Color.White;
            btnIgnoreNewDevice.BackColor = dark ? Night.Button : SystemColors.Control; btnIgnoreNewDevice.ForeColor = dark ? Night.Text : SystemColors.ControlText;
            foreach (var bb in new[] { btnJoinNewDevice, btnIgnoreNewDevice }) { if (bb == btnIgnoreNewDevice) bb.FlatStyle = dark ? FlatStyle.Flat : FlatStyle.Standard; if (dark) bb.FlatAppearance.BorderColor = Night.Line; }
            pnlImageHost.BackColor = picPreview.BackColor = dark ? Color.FromArgb(10, 2, 2) : Color.FromArgb(18, 18, 22);
            pnlImageHost.BorderStyle = dark ? BorderStyle.None : BorderStyle.FixedSingle;
            Frame(pnlImageHost);
            if (mnuRestack != null) { mnuRestack.Renderer = dark ? new NightMenuRenderer() : new ToolStripProfessionalRenderer(); mnuRestack.BackColor = dark ? Color.FromArgb(24, 7, 7) : SystemColors.Menu; foreach (ToolStripItem it in mnuRestack.Items) it.ForeColor = dark ? Night.Text : SystemColors.ControlText; }

            if (menuMain != null)
            {
                menuMain.Renderer = dark ? new NightMenuRenderer() : new ToolStripProfessionalRenderer();
                menuMain.BackColor = dark ? Color.FromArgb(28, 11, 11) : SystemColors.MenuBar;
                menuMain.ForeColor = fgMain;
                foreach (ToolStripItem item in menuMain.Items)
                {
                    item.ForeColor = fgMain;
                    var dd = item as ToolStripDropDownItem;
                    if (dd != null)
                    {
                        dd.DropDown.Renderer = menuMain.Renderer;
                        dd.DropDown.BackColor = dark ? Color.FromArgb(24, 7, 7) : SystemColors.Menu;
                        foreach (ToolStripItem sub in dd.DropDownItems)
                            sub.ForeColor = fgMain;
                    }
                }
            }

            ApplyThemeRecursive(this, dark, bgBox, bgInput, bgBtn, fgMain, fgDim);
            UpdatePresetButtonHighlights();
            if (_isMonitoring)
            {
                btnStart.BackColor = dark ? Color.FromArgb(120, 26, 26) : Color.FromArgb(89, 227, 98);
                btnStart.ForeColor = dark ? Color.FromArgb(240, 80, 80) : Color.White;
                btnStop.BackColor = dark ? Color.FromArgb(145, 30, 30) : Color.FromArgb(210, 65, 65);
                btnStop.ForeColor = dark ? Night.Bright : Color.White;
            }
            else
            {
                btnStart.BackColor = dark ? Color.FromArgb(115, 28, 28) : Color.FromArgb(0, 120, 215);
                btnStart.ForeColor = dark ? Color.FromArgb(240, 80, 80) : Color.White;
            }
        }

                private void AttachDarkArrowOverlay(Control target, string glyph, bool isSpinner)
        {
            Control host = isSpinner ? target.Parent.Parent : target.Parent;
            if (host == null) return;
            string tag = "_darkOv_" + target.GetHashCode();
            Control existing = null;
            foreach (Control child in host.Controls)
                if (tag.Equals(child.Tag)) { existing = child; break; }

            if (!_settings.DarkMode)
            {
                if (existing != null) existing.Visible = false;
                return;
            }

            if (existing == null)
            {
                var lbl = new Label
                {
                    Tag = tag,
                    Text = "",
                    TextAlign = ContentAlignment.MiddleCenter,
                    Font = new Font("Segoe UI", isSpinner ? 5.5f : 6.5f),
                    Cursor = Cursors.Default
                };
                lbl.Paint += (s, e) => {
                    Night.Arrow(e.Graphics, new Rectangle(0, 0, lbl.Width, lbl.Height / 2), Night.Text, true);
                    Night.Arrow(e.Graphics, new Rectangle(0, lbl.Height / 2, lbl.Width, lbl.Height / 2), Night.Text, false);
                };
                if (!isSpinner && target is ComboBox)
                    lbl.Click += (s, e) => { ((ComboBox)target).DroppedDown = true; };
                else if (isSpinner)
                    lbl.MouseDown += (s, e) => {
                        var nud = (NumericUpDown)target.Parent;
                        if (e.Y < lbl.Height / 2) nud.UpButton();
                        else nud.DownButton();
                    };
                host.Controls.Add(lbl);
                existing = lbl;
            }

            existing.BackColor = Color.FromArgb(48, 17, 17);
            existing.ForeColor = Color.FromArgb(224, 56, 56);
            if (isSpinner)
            {
                Control nud = target.Parent;
                existing.Bounds = new Rectangle(nud.Right - 17, nud.Top + 1, 16, nud.Height - 2);
            }
            else
            {
                existing.Bounds = new Rectangle(target.Right - 18, target.Top + 1, 17, target.Height - 2);
            }
            existing.BringToFront();
            existing.Visible = true;
        }

        private void DarkGroupPaint(object s, PaintEventArgs e)
        {
            var g = s as GroupBox;
            if (g == null || !_settings.DarkMode) return;
            e.Graphics.Clear(g.BackColor);
            DrawFrames(g, e.Graphics);
            Size txtSz = TextRenderer.MeasureText(g.Text, g.Font);
            var rect = new Rectangle(0, txtSz.Height / 2, g.Width - 1, g.Height - (txtSz.Height / 2) - 1);
            using (var pen = new Pen(Color.FromArgb(110, 28, 28))) e.Graphics.DrawRectangle(pen, rect);
            using (var br = new SolidBrush(g.BackColor)) e.Graphics.FillRectangle(br, 8, 0, txtSz.Width + 4, txtSz.Height);
            TextRenderer.DrawText(e.Graphics, g.Text, g.Font, new Point(10, 0), Color.FromArgb(224, 56, 56));
        }

        private void DarkBtnPaint(object s, PaintEventArgs e)
        {
            var b = s as Button;
            if (b == null || !_settings.DarkMode || b.Enabled) return;
            using (var br = new SolidBrush(Color.FromArgb(30, 12, 12))) e.Graphics.FillRectangle(br, b.ClientRectangle);
            using (var pen = new Pen(Color.FromArgb(110, 28, 28))) e.Graphics.DrawRectangle(pen, 0, 0, b.Width - 1, b.Height - 1);
            TextRenderer.DrawText(e.Graphics, b.Text, b.Font, b.ClientRectangle, Color.FromArgb(185, 65, 65), TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
        }

        private void DarkComboDraw(object s, DrawItemEventArgs e)
        {
            var cb = s as ComboBox;
            if (cb == null) return;
            bool dark = _settings.DarkMode;
            Color bg = dark ? ((e.State & DrawItemState.Selected) != 0 ? Color.FromArgb(75, 22, 22) : Color.FromArgb(32, 13, 13)) : SystemColors.Window;
            Color fg = dark ? Color.FromArgb(224, 56, 56) : SystemColors.ControlText;
            using (var br = new SolidBrush(bg)) e.Graphics.FillRectangle(br, e.Bounds);
            if (e.Index >= 0 && e.Index < cb.Items.Count)
                TextRenderer.DrawText(e.Graphics, cb.GetItemText(cb.Items[e.Index]), cb.Font, new Rectangle(e.Bounds.X + 3, e.Bounds.Y, e.Bounds.Width - 6, e.Bounds.Height), fg, TextFormatFlags.Left | TextFormatFlags.VerticalCenter);
        }

                private void DarkPaint(object s, PaintEventArgs e)
        {
            var ctrl = s as Control;
            if (ctrl == null || !_settings.DarkMode) return;
            Color bg = ctrl.Parent != null ? ctrl.Parent.BackColor : Color.FromArgb(22, 9, 9);
            Color fg = ctrl.Enabled ? Color.FromArgb(224, 56, 56) : Color.FromArgb(170, 60, 60);
            Color border = ctrl.Enabled ? Color.FromArgb(176, 46, 46) : Color.FromArgb(130, 45, 45);
            using (var br = new SolidBrush(bg)) e.Graphics.FillRectangle(br, ctrl.ClientRectangle);
            var cb = ctrl as CheckBox;
            var rb = ctrl as RadioButton;
            if (cb != null)
            {
                var box = new Rectangle(1, (ctrl.Height - 13) / 2, 13, 13);
                using (var brIn = new SolidBrush(Color.FromArgb(34, 13, 13))) e.Graphics.FillRectangle(brIn, box);
                using (var pen = new Pen(border)) e.Graphics.DrawRectangle(pen, box);
                if (cb.Checked)
                {
                    using (var penChk = new Pen(Color.FromArgb(238, 66, 66), 2f))
                    {
                        e.Graphics.DrawLine(penChk, box.X + 3, box.Y + 6, box.X + 5, box.Y + 9);
                        e.Graphics.DrawLine(penChk, box.X + 5, box.Y + 9, box.X + 10, box.Y + 3);
                    }
                }
                TextRenderer.DrawText(e.Graphics, cb.Text, cb.Font, new Point(18, (ctrl.Height - cb.Font.Height) / 2), fg);
            }
            else if (rb != null)
            {
                e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                var circ = new Rectangle(1, (ctrl.Height - 13) / 2, 13, 13);
                using (var brIn = new SolidBrush(Color.FromArgb(34, 13, 13))) e.Graphics.FillEllipse(brIn, circ);
                using (var pen = new Pen(border)) e.Graphics.DrawEllipse(pen, circ);
                if (rb.Checked)
                    using (var brDot = new SolidBrush(Color.FromArgb(238, 66, 66))) e.Graphics.FillEllipse(brDot, circ.X + 3, circ.Y + 3, 7, 7);
                TextRenderer.DrawText(e.Graphics, rb.Text, rb.Font, new Point(18, (ctrl.Height - rb.Font.Height) / 2), fg);
            }
        }

        private void ApplyThemeRecursive(Control parent, bool dark, Color bgBox, Color bgInput, Color bgBtn, Color fgMain, Color fgDim)
        {
            var children = new List<Control>(); foreach (Control ch in parent.Controls) children.Add(ch); foreach (Control c in children) { if (c == menuMain || c == pnlImageHost || c == picPreview || c == pnlNewDeviceBanner || (c.Tag != null && c.Tag.ToString().StartsWith("_darkOv_")) || c is NightCover || c is AstroSlider || c is WebBrowser) continue;
                if (c is GroupBox) { c.BackColor = bgBox; c.ForeColor = fgMain; c.Paint -= DarkGroupPaint; if (dark) c.Paint += DarkGroupPaint; }
                else if (c is TextBox) { var tb = (TextBox)c; tb.BackColor = bgInput; tb.ForeColor = fgMain; int th = tb.Height; if (dark && !tb.Multiline) tb.AutoSize = false; tb.BorderStyle = dark ? BorderStyle.None : BorderStyle.Fixed3D; if (dark) tb.Height = th; else tb.AutoSize = true; Frame(tb); if (tb.Multiline) Night.ScrollBars(tb); else Cover(tb); }
                else if (c is ListBox) { var lb = (ListBox)c; lb.BackColor = bgInput; lb.ForeColor = fgMain; lb.BorderStyle = dark ? BorderStyle.None : BorderStyle.Fixed3D; Frame(lb); Night.ScrollBars(lb); if (!(lb is CheckedListBox)) { int ext = lb.HorizontalExtent; lb.DrawItem -= DarkListDraw; lb.DrawMode = dark ? DrawMode.OwnerDrawFixed : DrawMode.Normal; if (dark) { lb.ItemHeight = lb.Font.Height + 1; lb.DrawItem += DarkListDraw; } lb.HorizontalExtent = ext; } }
                else if (c is PictureBox) { var pb = (PictureBox)c; if (pb.BorderStyle == BorderStyle.FixedSingle || _framed.Contains(pb)) { pb.BorderStyle = dark ? BorderStyle.None : BorderStyle.FixedSingle; Frame(pb); } }
                else if (c is ComboBox) { var cb = (ComboBox)c; cb.BackColor = bgInput; cb.ForeColor = fgMain; cb.FlatStyle = dark ? FlatStyle.Flat : FlatStyle.Standard; cb.DrawMode = dark ? DrawMode.OwnerDrawFixed : DrawMode.Normal; cb.DrawItem -= DarkComboDraw; if (dark) cb.DrawItem += DarkComboDraw; if (cb.DropDownStyle == ComboBoxStyle.DropDownList) Cover(cb); else { cb.Region = dark ? new Region(new Rectangle(2, 2, cb.Width - 4, cb.Height - 4)) : null; Frame(cb); Cover(cb); } }
                else if (c is NumericUpDown) { var n = (NumericUpDown)c; n.BackColor = bgInput; n.ForeColor = fgMain; n.BorderStyle = dark ? BorderStyle.None : BorderStyle.Fixed3D; Frame(n); if (n.Controls.Count > 0) { n.Controls[0].Visible = !dark; AttachDarkArrowOverlay(n.Controls[0], "", true); } }
                else if (c is Button) { var b = (Button)c; b.BackColor = dark ? (b.Enabled ? bgBtn : Color.FromArgb(28, 11, 11)) : bgBtn; b.ForeColor = dark ? (b.Enabled ? fgMain : Color.FromArgb(165, 58, 58)) : fgMain; b.FlatStyle = dark ? FlatStyle.Flat : FlatStyle.Standard; if (dark) { b.FlatAppearance.BorderColor = Color.FromArgb(110, 28, 28); b.FlatAppearance.MouseOverBackColor = Night.Hot; b.FlatAppearance.MouseDownBackColor = Color.FromArgb(96, 24, 24); } b.Paint -= DarkBtnPaint; if (dark) b.Paint += DarkBtnPaint; }
                else if (c is CheckBox || c is RadioButton) { ((ButtonBase)c).FlatStyle = dark ? FlatStyle.Flat : FlatStyle.Standard; c.BackColor = bgBox; c.ForeColor = dark ? (c.Enabled ? fgMain : Color.FromArgb(175, 62, 62)) : fgMain; c.Paint -= DarkPaint; if (dark) c.Paint += DarkPaint; }
                else if (c is Label) { c.ForeColor = (c == lblStatus || c == lblImageInfo) ? (dark ? Color.FromArgb(238, 66, 66) : (c == lblStatus ? Color.FromArgb(0, 102, 204) : fgDim)) : fgMain; }
                if (c.HasChildren && !(c is ComboBox) && !(c is NumericUpDown)) ApplyThemeRecursive(c, dark, bgBox, bgInput, bgBtn, fgMain, fgDim);
            }
        }

        private async void RunGuidedTour(bool isFirstRun)
        {
            var steps = new List<Tuple<string, string, Control>>
            {
                Tuple.Create("1. Multi-Rig Profiles & Auto-Discovery",
                    "Configure one or multiple ASIAIR and Seestar rigs here, then run them all simultaneously.\n\nUse 'Rigs -> Auto-Discover Devices on Network...' (Ctrl+D) to automatically scan your home Wi-Fi or field hotspot, detect each telescope, and give each rig a permanent custom name.",
                    (Control)cmbRigs.Parent),
                Tuple.Create("2. Paths, Credentials & Telescope Label",
                    "Set each rig's Device Network Path (e.g., \\\\SeeStar\\EMMC Images\\MyWorks or \\\\ASIAIR\\EMMC Images) and local Destination Folder.\n\nClick 'Login / Connect...' once to save your credentials securely so future sessions auto-connect.",
                    (Control)grpPaths),
                Tuple.Create("3. Optional Live Calibration (Raw FITS Stay Untouched)",
                    "Select a Master Dark and Master Flat (.fit/.fits/.xisf or folder of filter flats) to calibrate your live previews and stacks on the fly.\n\nYour downloaded raw sub-frames remain 100% untouched for PixInsight or Siril.",
                    (Control)grpCal),
                Tuple.Create("4. One-Click Siril & PixInsight (WBPP) Layouts",
                    "All your frames go into one [Frames] folder. Click 'Siril Ready' for lights/darks/flats/biases + process inside it, or 'PixInsight (WBPP)' for [Frames/Stacked] sorted by filter, night and exposure, such as H\\Night_1\\300s. AstroTidy uses the same folders.",
                    (Control)grpFolders),
                Tuple.Create("5. Full-Resolution Live Stacker & Safeguards",
                    "Incoming Light frames are automatically verified for FITS completeness, star-aligned, and stacked at full native resolution.\n\nUse the Mouse Wheel to zoom 1:1, click 'STF' to cycle STF / STF+ / STF++ for faint nebulosity, and click 'Save...' to export a 16-bit linear FITS stack.",
                    (Control)pnlImageHost.Parent)
            };

            using (var tour = new GuidedTourDialog(this, steps))
            {
                tour.ShowDialog(this);
            }

            if (!_settings.HasCompletedGuidedTour)
            {
                _settings.HasCompletedGuidedTour = true;
                SaveSettings();
            }

            if (isFirstRun && _settings.Rigs.Count == 0)
            {
                if (NightBox.Show(this, "Tour complete! Would you like to scan your network now to auto-discover your ASIAIR or Seestar?", "Auto-Discover Devices", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                    await RunNetworkDiscoveryWizardAsync();
            }
        }

        private Form _guideForm;
        private void ShowUserGuide(string sectionAnchor) {
            if (_guideForm != null && !_guideForm.IsDisposed) {
                _guideForm.BringToFront();
                return;
            }
            _guideForm = new AstroForm {
                Text = "AstroPull v1.2.1   User Guide",
                Size = new Size(1080, 750), MinimumSize = new Size(760, 520),
                StartPosition = FormStartPosition.CenterScreen, ShowIcon = true
            };
            try { _guideForm.Icon = this.Icon; } catch { }
            _guideForm.BackColor = Night.On ? Night.Back : Color.White;
            _guideBrowser = new WebBrowser { Dock = DockStyle.Fill, IsWebBrowserContextMenuEnabled = true, WebBrowserShortcutsEnabled = true, Visible = false };
            _guideForm.Controls.Add(_guideBrowser);
            _guideBrowser.DocumentCompleted += (s, e) =>
            {
                try { if (!string.IsNullOrEmpty(_guideAnchor)) { var el = _guideBrowser.Document.GetElementById(_guideAnchor); if (el != null) el.ScrollIntoView(true); } } catch { }
                _guideAnchor = null; _guideBrowser.Visible = true;
            };
            LoadGuide(sectionAnchor);
            _guideForm.Show(this);
        }

        private WebBrowser _guideBrowser;
        private string _guideAnchor;

        private void LoadGuide(string anchor)
        {
            _guideAnchor = anchor;
            _guideForm.BackColor = Night.On ? Night.Back : Color.White;
            _guideBrowser.Visible = false; // no white flash while the page loads
            _guideBrowser.DocumentText = BuildGuideHtml(Night.On);
        }

        private static string BuildGuideHtml(bool night) {
            string css = !night ? "" : @"
html{scrollbar-base-color:#2a0909;scrollbar-face-color:#5a1616;scrollbar-track-color:#150505;scrollbar-arrow-color:#e03838;scrollbar-shadow-color:#2a0909;scrollbar-3dlight-color:#2a0909;scrollbar-highlight-color:#2a0909;scrollbar-darkshadow-color:#150505;}
body{color:#d23434;background:#0e0404;}
#nav{background:#180606;color:#c83232;scrollbar-face-color:#5a1616;scrollbar-track-color:#150505;scrollbar-arrow-color:#e03838;}
#nav h2,#nav a:hover{color:#ee4242;} #nav .sub{color:#962626;border-bottom-color:#3c1010;} #nav a{color:#c83232;} #nav a:hover{background:#3c1010;} #nav .sec{color:#962626;}
h1,h2,h3,b,th{color:#ee4242;} h1{border-bottom-color:#8c2222;} h2{border-bottom-color:#4c1414;}
.card,.warn,.tip{background:#1a0707;border-color:#4c1414;border-left-color:#b02c2c;} .warn{border-left-color:#ee4242;} .tip{border-left-color:#8c2222;}
code{background:#2a0b0b;border-color:#4c1414;color:#e03838;} table{background:#160606;} th,td{border-color:#4c1414;} th{background:#2a0b0b;} a{color:#ee4242;}
::selection{background:#6e1c1c;color:#ee4242;}";
            return @"<!DOCTYPE html><html><head><meta http-equiv='X-UA-Compatible' content='IE=edge'><meta charset='utf-8'><style>
body{margin:0;font-family:'Segoe UI',Calibri,sans-serif;color:#1e293b;background:#f8fafc;line-height:1.55;}
#nav{position:fixed;top:0;left:0;bottom:0;width:260px;background:#0f172a;color:#e2e8f0;overflow-y:auto;padding:18px 14px;box-sizing:border-box;}
#nav h2{margin:0 0 6px;font-size:15.5px;color:#38bdf8;}
#nav .sub{font-size:11px;color:#94a3b8;margin-bottom:14px;border-bottom:1px solid #1e293b;padding-bottom:10px;}
#nav a{display:block;color:#cbd5e1;text-decoration:none;padding:5px 8px;border-radius:4px;font-size:12.5px;margin-bottom:2px;}
#nav a:hover{background:#1e293b;color:#38bdf8;}
#nav .sec{font-size:11px;text-transform:uppercase;letter-spacing:.06em;color:#64748b;margin:12px 0 4px 8px;font-weight:bold;}
#main{margin-left:260px;padding:26px 34px;max-width:880px;}
h1{margin-top:0;color:#0f172a;border-bottom:2px solid #0078d7;padding-bottom:8px;font-size:23px;}
h2{color:#0066cc;margin-top:30px;border-bottom:1px solid #cbd5e1;padding-bottom:4px;font-size:18.5px;}
.card{background:#fff;border:1px solid #e2e8f0;border-left:4px solid #0078d7;border-radius:6px;padding:12px 16px;margin:12px 0;}
.warn{border-left-color:#dc2626;background:#fef2f2;}
.tip{border-left-color:#16a34a;background:#f0fdf4;}
code{background:#f1f5f9;border:1px solid #e2e8f0;border-radius:4px;padding:1px 5px;font-family:Consolas,monospace;font-size:12.5px;}
table{border-collapse:collapse;width:100%;margin:12px 0;background:#fff;font-size:13px;}
th,td{border:1px solid #cbd5e1;padding:7px 10px;text-align:left;} th{background:#eff6ff;color:#1e3a8a;}
h3{margin:22px 0 6px;font-size:15.5px;color:#0f172a;} ol,ul{margin:6px 0;padding-left:24px;} li{margin:3px 0;}
" + css + @"</style></head><body>
<div id='nav'>
<h2>AstroPull v1.2.1</h2><div class='sub'>Complete Reference Guide<br>Press <b>Ctrl+F</b> anytime to search</div>
<div class='sec'>Setup &amp; Discovery</div>
<a href='#overview'>1. Overview &amp; Multi-Rig</a>
<a href='#discovery'>2. Auto-Discovery &amp; MAC IDs</a>
<a href='#connect'>3. Connecting by Hand</a>
<a href='#asiair' style='padding-left:24px'>ASIAIR</a>
<a href='#seestar' style='padding-left:24px'>Seestar</a>
<a href='#nina' style='padding-left:24px'>N.I.N.A. mini PC</a>
<a href='#trouble' style='padding-left:24px'>If it does not connect</a>
<a href='#paths'>4. Paths, Login &amp; Modes</a>
<div class='sec'>Downloading &amp; Sorting</div>
<a href='#capture'>5. Capture &amp; Integrity Checks</a>
<a href='#presets'>6. Siril &amp; PixInsight Layouts</a>
<a href='#calibration'>7. Live Dark &amp; Flat Calibration</a>
<div class='sec'>Live Viewer &amp; Post-Processing</div>
<a href='#stacker'>8. Star-Aligned Live Stacker</a>
<a href='#stretch'>9. STF Stretch, Zoom &amp; Export</a>
<a href='#protools'>10. Background, Color, Histogram &amp; Curves</a>
<a href='#rcastro'>11. Hubble, SCNR &amp; RC-Astro AI</a>
<div class='sec'>Utilities &amp; Night Mode</div>
<a href='#sky'>12. Clouds &amp; Obstructions</a>
<a href='#nightmode'>13. Astronomy Red Night Mode</a>
<a href='#repair'>14. File Repair, Logs &amp; Shortcuts</a>
</div><div id='main'><h1>AstroPull User Guide</h1>
<p>This application connects simultaneously to one or more <b>ZWO ASIAIR</b> and <b>ZWO Seestar (S50/S30)</b> controllers over Wi-Fi or LAN, downloads frames with FITS completeness verification, organizes folders for <b>PixInsight</b> or <b>Siril</b>, and calibrates, star-aligns, and stacks your session live.</p>

<h2 id='overview'>1. Overview &amp; Simultaneous Multi-Rig Support</h2>
<div class='card'><b>Run Multiple Telescopes at Once:</b> Every rig profile configured in the top dropdown with both a <i>Device Network Path</i> and a <i>Destination Folder</i> runs simultaneously in parallel when you click <b>Start Live Monitoring (All Rigs)</b>. While monitoring is active, Windows sleep is automatically inhibited so unattended overnight sessions never drop.</div>

<h2 id='discovery'>2. Network Auto-Discovery, MAC Fingerprinting &amp; Hot-Join</h2>
<ul>
<li><b>Auto-Discover Devices (Ctrl+D):</b> Scans your local subnet and field hotspot gateways for SMB port 445 hosts, identifies ASIAIR vs. Seestar shares, and displays the active target on each device.</li>
<li><b>Hardware MAC Address Tracking:</b> Each saved rig records its device's hardware MAC address via ARP so even if your home router assigns a new DHCP IP address next week, your custom rig name automatically reconnects to the right telescope.</li>
<li><b>Star-Party Safe &amp; Live Hot-Join Banner:</b> Multiple discovered devices start unchecked so you never accidentally pull a neighbor's subs. If you power on a second rig mid-session, a green banner appears at the top offering a 1-click <b>+ Join Live Session</b>. A device that is already set up is recognized by name, IP address or MAC address and is not offered again.</li>
</ul>

<h2 id='connect'>3. Connecting a Device by Hand</h2>
<p>Try <b>Rigs &gt; Auto-Discover Devices on Network</b> first. If it finds nothing, follow the steps for your device. You need two things: the device and this PC on the <b>same network</b>, and the device's <b>address</b>.</p>

<h3 id='asiair'>ASIAIR</h3>
<div class='card'><b>At home (Station Mode)</b><ol>
<li>In the ASIAIR app, open the Wi-Fi settings, turn on <b>Station Mode</b> and join your home Wi-Fi. This PC must be on the same network.</li>
<li>Tap the information icon next to the network name and write down the <b>IP address</b>, for example 192.168.1.50. If you use a network cable, the address is on the <b>Wired Ethernet</b> page instead.</li>
<li>In AstroPull, choose <b>Rigs &gt; Add New Rig</b>, name it, and select <b>ASIAIR Mode</b>.</li>
<li>In <b>Device Network Path</b>, type <code>\\ASIAIR\EMMC Images</code>. If that does not work, use the IP address: <code>\\192.168.1.50\EMMC Images</code>.</li>
<li>Click <b>Login / Connect</b>. Use the name <code>guest</code> and leave the password empty.</li>
<li>Choose a <b>Destination Folder</b>, then click <b>Start Live Monitoring</b>.</li></ol></div>
<div class='card'><b>In the field (the ASIAIR's own Wi-Fi)</b><ol>
<li>On this PC, join the ASIAIR's Wi-Fi network.</li>
<li>Use the path <code>\\10.0.0.1\EMMC Images</code> and follow steps 3 to 6 above. This PC has no internet while it is on that Wi-Fi.</li></ol></div>
<p>If you save to a USB drive or memory card, the folder has a different name. Type just <code>\\</code> and the address in File Explorer to see the folders, or use <b>Browse</b>.</p>

<h3 id='seestar'>Seestar</h3>
<div class='card'><b>At home (Station Mode)</b><ol>
<li>In the Seestar app, open the Wi-Fi settings, turn on <b>Station Mode</b> and join your home Wi-Fi.</li>
<li>Tap the <b>!</b> icon next to the connected network and write down the <b>IP address</b>.</li>
<li>In AstroPull, choose <b>Rigs &gt; Add New Rig</b>, name it, and select <b>Seestar Mode</b>.</li>
<li>In <b>Device Network Path</b>, type <code>\\Seestar\EMMC Images\MyWorks</code>, or use the IP address in place of the name.</li>
<li>Click <b>Login / Connect</b>. Use the name <code>guest</code> and leave the password empty.</li>
<li>Choose a <b>Destination Folder</b> and start monitoring.</li></ol></div>
<div class='card'><b>In the field (the Seestar's own Wi-Fi)</b><br>Join the Seestar's Wi-Fi on this PC, then use <code>\\10.0.0.1\EMMC Images\MyWorks</code>.</div>
<div class='card tip'><b>No individual images?</b> The Seestar saves each frame only when <b>Save Each Frame</b> is turned on in its Advanced Settings. Those frames go into folders whose names end in <code>_sub</code>.</div>

<h3 id='nina'>Mini PC running N.I.N.A.</h3>
<p>The network scan does not look for N.I.N.A. PCs, so they are always added this way.</p>
<div class='card'><b>On the mini PC (one time only)</b><ol>
<li>In N.I.N.A., open <b>Options &gt; Imaging</b> and note the <b>Image File Path</b> folder.</li>
<li>In File Explorer, right-click that folder and choose <b>Properties</b>.</li>
<li>On the <b>Sharing</b> tab, click <b>Share...</b>, then <b>Share</b>, then <b>Done</b>.</li>
<li>Find the PC's name in <b>Settings &gt; System &gt; About</b>, next to <b>Device name</b>.</li></ol></div>
<div class='card'><b>On this PC</b><ol>
<li>In AstroPull, choose <b>Rigs &gt; Add N.I.N.A. PC</b>.</li>
<li>Enter the mini PC's name, and the Windows user name and password you use on it. The PIN does not work over the network. For a Microsoft account, use the email address and its password.</li>
<li>Click <b>Find Shared Folders</b>, pick the N.I.N.A. folder and click <b>Connect</b>.</li>
<li>Choose where to save the images, then start monitoring.</li></ol></div>
<ul><li>FITS and XISF images are downloaded. TIFF and camera RAW files are not.</li>
<li>N.I.N.A. snapshots are skipped, so test shots do not end up in your stack.</li>
<li>Keep the date and time in N.I.N.A.'s file names. A file whose name is already in your destination folder is skipped.</li>
<li>AstroPull only copies images. It does not control N.I.N.A. or your equipment.</li></ul>

<h3 id='trouble'>If it still does not connect</h3>
<table><tr><th>What you see</th><th>What to do</th></tr>
<tr><td>The device cannot be found</td><td>Check that both are on the same network. Guest Wi-Fi networks often block devices from seeing each other. Then use the IP address instead of the name.</td></tr>
<tr><td>It worked yesterday, but not today</td><td>Your router may have given the device a new IP address. Look it up again, or use the device's name.</td></tr>
<tr><td>The login is refused</td><td>ASIAIR and Seestar: use <code>guest</code> with no password. N.I.N.A. PC: use the full Windows password, not the PIN.</td></tr>
<tr><td>Only the mini PC cannot be found</td><td>On the mini PC, open <b>Settings &gt; Network &amp; internet</b>, open your network and set it to <b>Private network</b>. Also check that the PC is not asleep.</td></tr>
<tr><td>Windows says guest access is blocked, or that a signature is invalid</td><td>See the note below.</td></tr></table>
<div class='card warn'><b>Windows 11 may block the ASIAIR and Seestar.</b> Newer versions of Windows 11 refuse connections that have no password. First try joining the device's own Wi-Fi, or copy the files with a USB cable or drive.<br><br>
If you still need the network connection, you can allow these connections. <b>This makes this PC less protected on every network it joins</b>, so do it only if you trust your networks. Right-click Start, choose <b>Terminal (Admin)</b> and run these two lines:<br>
<code>Set-SmbClientConfiguration -EnableInsecureGuestLogons $true -Force</code><br>
<code>Set-SmbClientConfiguration -RequireSecuritySignature $false -Force</code><br>
To undo it, run the same lines with <code>$false</code> in the first and <code>$true</code> in the second.</div>

<h2 id='paths'>4. Device Paths, Credentials &amp; ASIAIR vs. Seestar Modes</h2>
<ul>
<li><b>Login / Connect... (Ctrl+L):</b> Authenticates to SMB shares (e.g., <code>\\ASIAIR\EMMC Images</code> or <code>\\SeeStar\EMMC Images\MyWorks</code>) and encrypts passwords locally using Windows DPAPI.</li>
<li><b>ASIAIR Mode vs. Seestar Mode:</b> Switching to <i>Seestar Mode</i> streamlines the UI by hiding external Dark/Flat calibration and filter-sorting options that Seestar handles internally.</li>
<li><b>Custom Telescope Subfolder:</b> Check <i>Categorize under custom Telescope / Rig subfolder</i> when imaging the same target with two rigs simultaneously so files stay separated under <code>[Object]\[TelescopeName]\</code>.</li>
</ul>

<h2 id='capture'>5. File Types, Safe Transfer &amp; Shutdown Grace Window</h2>
<ul>
<li><b>Existing vs. New Subs Only:</b> Uncheck <i>Download existing files on device at Start</i> to index what is already on the ASIAIR/Seestar and download only brand-new frames captured after clicking Start.</li>
<li><b>FITS Completeness Verification:</b> Before copying any <code>.fit</code> file, the downloader checks file size stability and parses the FITS header (<code>NAXIS1</code>, <code>NAXIS2</code>, <code>NAXIS3</code>, <code>BITPIX</code>) to verify every expected byte is present on disk, preventing truncated Samba cache reads. New subs must also stay unchanged for 15 seconds, and every copy is read directly from the device and checked for scrambled data (which shows up as ghost images), because the ASIAIR rewrites each sub with plate-solve data after saving it.</li>
<li><b>Smart Stop Grace Window:</b> Clicking <b>Stop Monitoring</b> waits up to 35 seconds if a final sub is actively flushing on the device, then optionally fetches device <code>Autorun_Log</code> / <code>PHD2_GuideLog</code> files and auto-saves the session log.</li>
</ul>

<h2 id='presets'>6. One-Click Siril &amp; PixInsight (WBPP) Presets</h2>
<table><tr><th>Preset</th><th>Folder Structure Created</th></tr>
<tr><td><b>Siril Ready</b></td><td><code>[Object]\Frames\</code> with <code>lights</code>, <code>darks</code>, <code>flats</code>, <code>biases</code> and <code>process</code> inside it. In Siril, set the working folder to <code>Frames</code>.</td></tr>
<tr><td><b>PixInsight (WBPP)</b></td><td><code>[Object]\Frames\Lights\&lt;Filter&gt;\Night_1\&lt;Exposure&gt;</code> + <code>Stacked\</code> (using a Noon-to-Noon cutoff so midnight crossings stay in the same Night folder). Flats go into <code>Frames\Flats\&lt;Filter&gt;\Night_1, Night_2...</code> with the same night numbers as the Lights. Flats taken before noon count as the night before.</td></tr></table>
<p><b>AstroTidy uses the same folders</b>, so you can use both apps on one object. Darks and dark flats are sorted by exposure, and flats by filter.</p>
<p>Every layout keeps all frames under <code>Frames</code>. If an object still has a separate <code>Lights</code> folder from an older version, AstroPull offers to move those frames when you click <b>Start</b>.</p>
<div class='tip'><b>Automatic Migration:</b> Clicking either preset offers to migrate existing sub-frames in your object folder into the new layout and safely clean up leftover empty folders.</div>

<h2 id='calibration'>7. Live Dark &amp; Flat Calibration (Non-Destructive)</h2>
<p>Assign a <b>Master Dark</b> (<code>.fit</code>/<code>.xisf</code>) and either a single <b>Master Flat</b> file or a <b>Folder of Master Flats</b> (auto-matched by filter name like <code>Ha</code>, <code>OIII</code>, <code>L</code>, <code>R</code>, <code>G</code>, <code>B</code>). Calibration is applied strictly in memory for the live viewer, live stacker, and exported stacks your downloaded raw sub-frames remain 100% untouched.</p>
<h2 id='stacker'>8. Full-Resolution Star-Aligned Live Stacker</h2>
<ul>
<li><b>Triangle Asterism Alignment:</b> Detects up to 45 star centroids per frame, matches scale-invariant star triangles, solves a 2D rigid similarity transform (handling drift, dither, meridian flips, and full 360-degree alt-az field rotation on Seestar), and accumulates sub-pixel bilinearly warped planes.</li>
<li><b>Satellite and Cosmic Ray Removal:</b> Frames are matched in brightness, and pixels that do not fit the other frames are replaced. During live stacking this starts with the fourth frame. <b>Re-stack</b> checks every frame against all the others, so use it at the end of a session for the cleanest result.</li>
<li><b>USB Readout Tear Rejection:</b> Automatically detects horizontal row-jump readout glitches and skips corrupted frames before they enter the stack.</li>
<li><b>Auto-Crop &amp; Re-stack Menu:</b> <i>Auto-Crop</i> trims non-overlapping dither borders. Click <b>Re-stack...</b> to re-calibrate/re-stack the current session, combine all previous nights for that object/filter, or stack any local folder on demand.</li>
<li><b>Color From a Mono Camera:</b> Choose <b>RGB</b>, <b>SHO</b> or <b>HOO</b> in the <i>Color</i> box above the image. Each filter is stacked on its own, the stacks are aligned by their stars, and the result is shown as one color image that updates as new subs arrive.</li>
</ul>

<h2 id='stretch'>9. STF Auto-Stretch, Smooth Zoom &amp; 16-Bit Export</h2>
<ul>
<li><b>Black point and Brightness:</b> The two sliders above the image darken the sky and brighten or dim the preview. They also apply to saved TIFF, PNG and JPG files, but never to FITS files. Double-click a slider, or click <b>Reset View</b>, to go back to 0.</li>
<li><b>STF / STF+ / STF++ (F5):</b> Computes PixInsight-style median/MAD Screen Transfer Function parameters per channel. Cycle <code>STF</code> (standard), <code>STF+</code> (faint outer halos), and <code>STF++</code> (deep stretch).</li>
<li><b>Mouse Controls:</b> Scroll the <b>Mouse Wheel</b> over the preview canvas to zoom smoothly up to 800% centered at the cursor, <b>Left-Click &amp; Drag</b> to pan, or <b>Double-Click</b> to reset to Fit.</li>
<li><b>Save... (Ctrl+S):</b> Exports the active stack as a <b>16-bit linear FITS</b> (<code>.fit</code>) for PixInsight/Siril, a <b>16-bit processed TIFF</b> (<code>.tif</code>), or a stretched <code>.png</code>/<code>.jpg</code>.</li>
</ul>

<h2 id='protools'>10. Built-In Background, Color, Histogram &amp; Curves</h2>
<p>Open non-destructive, layer-based post-processing tools anytime from the <b>Stacker</b> menu:</p>
<ul>
<li><b>Suggested order:</b> background extraction, color calibration, sharpening and denoise, then histogram, curves and saturation.</li>
<li><b>Background Extraction (Ctrl+E):</b> The built-in engine fits one smooth surface to the empty sky and leaves out stars and nebula. It needs nothing installed. You can also use the separate <b>GraXpert</b> program.</li>
<li><b>Color Calibration (Ctrl+P):</b> Balances the colors using the average of the stars in your image, and makes the sky a neutral gray. It does not look stars up in a catalog, so for a scientific color calibration use SPCC in PixInsight.</li>
<li><b>Histogram (Ctrl+H):</b> Opens with the automatic stretch already set. Drag the left triangle for the black point, the middle one for brightness and the right one for the white point.</li>
<li><b>Curves (Ctrl+U):</b> Click to add points. Use the <b>Black point</b> slider, or drag the bottom-left point sideways, to darken the sky. Right-click a point to remove it.</li>
<li><b>Saturation:</b> Makes colors stronger or weaker. The dark sky is protected, so color noise is not boosted.</li>
<li>Click <b>Apply (Layer)</b> to keep a change and start a new pass. <b>Revert All</b> removes every pass.</li>
</ul>

<h2 id='rcastro'>11. False Hubble Palette, SCNR &amp; RC-Astro AI Tools</h2>
<ul>
<li><b>False Hubble Palette (Ctrl+Shift+H):</b> Maps dual-band/OSC data into Classic SHO, Foraxx Dynamic SHO, Bicolor HOO, or HSO palettes with adjustable gold shift and OIII boost.</li>
<li><b>SCNR (Ctrl+G):</b> Removes green (or red/blue) chromatic noise using Average Neutral, Maximum Neutral, or Additive Mask protection.</li>
<li><b>BlurXTerminator (Ctrl+B), NoiseXTerminator (Ctrl+Shift+N) &amp; Star Separation (Ctrl+R):</b> Integrates with <b>RC-Astro CLI</b> (<code>rc-astro.exe</code>) or <b>StarNet++</b> for deconvolution, denoising, and instant starless/stars screen-blend sliders.</li>
</ul>

<h2 id='sky'>12. Clouds &amp; Obstructions</h2>
<p>AstroPull checks each new light frame for clouds, and for things that block the view, such as a tree, a roof or the edge of a dome.</p>
<ul><li><b>How it works:</b> It measures the stars and compares them with your other frames of the same target, filter, exposure and camera. A bright moon or a bright sky alone does not count as clouds.</li>
<li><b>Where the frames go:</b> Into <code>[Object]\_Obstructed\[Filter]</code>. They are left out of the live stack, and nothing is deleted. The log shows the reason for each one.</li>
<li><b>Changing it:</b> Use <b>Options &gt; Clouds and Obstructions</b>. <b>Normal</b> suits most people. <b>Strict</b> also finds thin clouds, but can move good frames taken low in the sky.</li>
<li><b>If a good frame was moved:</b> Click <b>Review Bad Frames</b> and choose <b>Keep</b>.</li>
<li><b>The first frames:</b> It needs at least 5 frames to compare. Earlier frames are checked again after that. If one of those is moved, use <b>Re-stack Session</b> to take it out of the live stack.</li></ul>
<div class='card warn'><b>What it can't do:</b> If all frames are equally cloudy, there is no clear frame to compare with, so none are moved. Frames that are badly out of focus can be moved too, because their stars look dim.</div>

<h3 id='blink'>Blink &amp; Grade</h3>
<p>Click <b>Blink &amp; Grade</b> to look through a night quickly and find the frames that hurt your stack. Pick a folder, and each light frame is stretched, measured and given a score from 0 to 100, with the reasons.</p><ol>
<li>Click <b>Play</b> to blink through the frames. You can start while it is still measuring.</li>
<li>Check the frames you want to <b>discard</b>. To mark many at once, type a score and click <b>Check</b>.</li>
<li>Choose where they go: a <code>_Rejected</code> folder inside the object folder, or a folder of your own.</li>
<li>Click <b>Execute</b> and confirm. Nothing is deleted, and the other frames stay where they are.</li></ol>
<table><tr><th>Key</th><th>What it does</th></tr><tr><td><code>P</code></td><td>Play or pause</td></tr><tr><td><code>Left</code> / <code>Right</code></td><td>Previous or next frame</td></tr><tr><td><code>Space</code></td><td>Discard or keep this frame</td></tr><tr><td><code>D</code> / <code>K</code></td><td>Discard or keep, then go to the next frame</td></tr><tr><td><code>Z</code> / <code>T</code></td><td>Zoom / mark trails</td></tr></table>
<table><tr><th>What is measured</th><th>What it tells you</th></tr>
<tr><td>FWHM</td><td>The size of the stars, in arcseconds, or in pixels when the header has no focal length or pixel size. Smaller is sharper.</td></tr>
<tr><td>Round</td><td>1.00 is a perfectly round star. Below about 0.85, stars look stretched, from guiding, wind, tilt or focus.</td></tr>
<tr><td>Stars</td><td>How many stars are visible. Clouds, or something blocking the view, make this drop.</td></tr>
<tr><td>Trails</td><td>Long lines from satellites and airplanes. A single steady line is called a satellite. Two lines side by side, or evenly spaced flashes, are called an airplane.</td></tr></table>
<ul><li><b>Grades:</b> Excellent is 85 or more, Good is 70 to 84, Fair is 50 to 69, and Poor is below 50.</li>
<li><b>Fair comparison:</b> Star size, clouds and sky brightness are compared only with frames of the same target, filter, exposure and camera, and need at least 5 of them.</li>
<li><b>Satellite trails cost only a few points</b>, because stacking software usually removes them.</li>
<li><b>Damaged files</b> always score 0.</li>
<li><b>Changed your mind?</b> <b>Review Bad Frames</b> puts frames from <code>_Rejected</code> back into <code>Frames</code>.</li>
<li><b>Live stack:</b> Use <b>Re-stack Session</b> to take discarded frames out of it.</li></ul>
<div class='card warn'><b>The score is a guide, not a rule.</b> Very faint trails can be missed, and a satellite can be mistaken for an airplane. Look at a frame before you discard it.</div>

<h3 id='review'>Review Bad Frames</h3>
<p>Click <b>Review Bad Frames</b> to look at the frames that were set aside. Each one is stretched like the live preview. Mark what you want, then click <b>Apply My Choices</b>. Nothing changes before that.</p>
<table><tr><th>Key</th><th>What it does</th></tr>
<tr><td><code>Space</code></td><td>Switches between Keep and Discard</td></tr>
<tr><td><code>K</code> / <code>D</code></td><td>Keep or Discard, then go to the next frame</td></tr>
<tr><td><code>U</code></td><td>No choice. The frame stays where it is</td></tr>
<tr><td><code>Left</code> / <code>Right</code></td><td>Previous or next frame</td></tr>
<tr><td><code>S</code> / <code>Z</code></td><td>Change the stretch / zoom in or out</td></tr></table>
<ul><li><b>Keep</b> moves the frame back into <code>Frames</code>.</li><li><b>Discard</b> sends it to the Windows Recycle Bin, where you can still restore it. Drives without a Recycle Bin, such as network or USB drives, are never touched.</li><li>AstroPull remembers discarded frames, so it does not download them again.</li></ul>

<h2 id='nightmode'>13. Astronomy Red Night Mode</h2>
<p>Click <b>Night Mode</b> at the top right. The whole app turns dim red, including this guide, the pop-up tips and the preview image. Saved images keep their normal colors.</p>
<ul><li><b>Options &gt; Night: show preview in true color</b> shows the image in its real colors.</li>
<li><b>Options &gt; Night: turn the whole screen red</b> also covers the taskbar and other programs. It turns off when you close AstroPull.</li></ul><p></p>

<h2 id='repair'>14. File Verification, Logs &amp; Keyboard Shortcuts</h2>
<div class='card warn'><b>Verify &amp; Repair Damaged Files (Ctrl+T):</b> Scans any folder for incomplete FITS files, automatically re-downloads clean replacements if your ASIAIR/Seestar is online, and quarantines unrecoverable files into <code>_Corrupt_Truncated</code> so PixInsight WBPP never crashes.</div>
<table><tr><th>Shortcut</th><th>Action</th><th>Shortcut</th><th>Action</th></tr>
<tr><td><code>F1</code></td><td>Open Complete User Guide</td><td><code>Ctrl+S</code></td><td>Save 16-bit Linear FITS / TIFF / PNG</td></tr>
<tr><td><code>F5</code></td><td>Cycle STF / STF+ / STF++ Stretch</td><td><code>Ctrl+T</code></td><td>Verify &amp; Repair Damaged FITS</td></tr>
<tr><td><code>Ctrl+D</code></td><td>Auto-Discover Devices on Network</td><td><code>Ctrl+E / P</code></td><td>Background Extraction / Color Calibration</td></tr>
<tr><td>Help menu</td><td>What's New and License Agreement</td><td></td><td></td></tr>
<tr><td><code>Ctrl+L / O</code></td><td>Login to Rig / Open Local FITS</td><td><code>Ctrl+H / U / R</code></td><td>Histogram / Curves / Star Separation</td></tr></table></div></body></html>";
        }

        private void LaunchAstroTidyHandoff() {
            string targetDir = "";
            if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile) && CurrentRig != null) {
                var meta = ParseAstroMetadata(_currentlyDisplayedFile);
                if (!string.IsNullOrWhiteSpace(meta.ObjectName) && meta.ObjectName != "Unknown_Object") {
                    string cand = GetProjectBaseForRig(CurrentRig, meta.ObjectName);
                    if (Directory.Exists(cand)) targetDir = cand;
                }
            }
            if (string.IsNullOrEmpty(targetDir) && CurrentRig != null && !string.IsNullOrWhiteSpace(CurrentRig.DestPath))
                targetDir = CurrentRig.DestPath.Trim();

            string desktop = Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
            string[] candidates = new[] {
                _settings.AstroTidyExePath ?? "",
                Path.Combine(desktop, "AstroTidy", "AstroTidy", "AstroTidy.exe"),
                Path.Combine(desktop, "AstroTidy", "AstroTidy.exe"),
                Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "AstroTidy.exe"),
                Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "..", "AstroTidy", "AstroTidy.exe"))
            };
            string exe = Array.Find(candidates, File.Exists);
            if (string.IsNullOrEmpty(exe)) {
                using (var ofd = new OpenFileDialog { Title = "Locate AstroTidy.exe", Filter = "AstroTidy Executable (AstroTidy.exe)|AstroTidy.exe" }) {
                    if (Night.File(ofd, this) != DialogResult.OK) return;
                    exe = _settings.AstroTidyExePath = ofd.FileName; SaveSettings();
                }
            }
            string args = string.IsNullOrWhiteSpace(targetDir) ? "" : ("\"" + targetDir + "\"");
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo { FileName = exe, Arguments = args, WorkingDirectory = Path.GetDirectoryName(exe) });
            AddLog("Handed off session folder to AstroTidy: " + (string.IsNullOrEmpty(targetDir) ? "(Default)" : targetDir), null, "", -1);
        }

        private void ShowTipsAndTricksDialog()
        {
            string tips =
                "  HOME STATION MODE vs. FIELD HOTSPOT MODE:\r\n" +
                "  Using hostname paths (\\\\SeeStar\\EMMC Images\\MyWorks or \\\\ASIAIR\\EMMC Images) works automatically both on your home router and when connected directly to the telescope's Wi-Fi hotspot in the field.\r\n\r\n" +
                "  MULTIPLE SEESTARS & DHCP IP CHANGES:\r\n" +
                "  Each discovered rig is fingerprinted by its hardware MAC address. Even if your router swaps DHCP IP addresses between sessions, your custom rig names stay matched to the right telescope.\r\n\r\n" +
                "  STAR PARTY SAFETY:\r\n" +
                "  When multiple telescopes appear on a shared router, Auto-Discovery leaves all checkboxes unchecked by default and displays each unit's active target so you only select your own rig.\r\n\r\n" +
                "  BRINGING OUT FAINT NEBULOSITY (OIII / IFN):\r\n" +
                "  Click the 'STF' button in the viewer toolbar (or press F5) to cycle between STF (standard), STF+ (faint outer shells), and STF++ (deep stretch).\r\n\r\n" +
                "  PROTECTING PIXINSIGHT WBPP FROM TRUNCATED SUBS:\r\n" +
                "  Live monitoring automatically verifies FITS header byte counts before copying. For older folders, run 'Tools -> Verify & Repair Damaged Files...' (Ctrl+T) to replace damaged subs from the device or quarantine them into '_Corrupt_Truncated'.\r\n\r\n" +
                "  EXPORTING TO PIXINSIGHT OR SIRIL:\r\n" +
                "  Click 'Save...' (Ctrl+S) while Live Stack is active to export a 16-bit linear .fit stack ready for post-processing.";

            using (var dlg = new AstroForm { Text = "Tips & Tricks Guide", ClientSize = new Size(560, 440), StartPosition = FormStartPosition.CenterParent, FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false, MinimizeBox = false, Font = new Font("Segoe UI", 9.5f) })
            {
                var txt = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Location = new Point(14, 14), Size = new Size(532, 372), Text = tips, BackColor = _settings.DarkMode ? Color.FromArgb(26, 10, 10) : Color.White, ForeColor = _settings.DarkMode ? Color.FromArgb(224, 56, 56) : SystemColors.WindowText };
                var btnClose = new Button { Text = "Close", Location = new Point(458, 396), Size = new Size(88, 30), DialogResult = DialogResult.OK };
                dlg.AcceptButton = btnClose;
                dlg.Controls.AddRange(new Control[] { txt, btnClose });
                dlg.ShowDialog(this);
            }
        }

        private void ShowShortcutsDialog()
        {
            string keys =
                "Keyboard Shortcuts:\r\n" +
                "    F1          Open the User Guide\r\n" +
                "    F5          Cycle Viewer Stretch (STF -> STF+ -> STF++)\r\n" +
                "    Ctrl + D    Auto-Discover Devices on Network\r\n" +
                "    Ctrl + L    Login / Connect to Selected Rig\r\n" +
                "    Ctrl + O    Open Local FITS or Image File\r\n" +
                "    Ctrl + S    Save 16-bit Linear FITS Stack or Preview\r\n" +
                "    Ctrl + T    Verify & Repair Damaged FITS Files\r\n\r\n" +
                "Image Viewer Mouse Controls:\r\n" +
                "    Mouse Wheel     Smooth zoom in/out centered at cursor (up to 800%)\r\n" +
                "    Left-Drag       Pan across the image when zoomed in\r\n" +
                "    Double-Click    Reset zoom to Fit-to-Window";

            NightBox.Show(this, keys, "Keyboard Shortcuts & Viewer Controls", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        private async Task VerifyAndRepairTruncatedFilesAsync()
        {
            if (_isMonitoring) { NightBox.Show("Stop live monitoring before scanning/repairing files.", "Monitoring Active"); return; }
            var rig = CurrentRig;
            string startDir = (rig != null && !string.IsNullOrWhiteSpace(rig.DestPath)) ? rig.DestPath.Trim() : "";
            string folder = SelectExplorerFolder("Select Destination or Object Folder to Scan for Damaged FITS", startDir);
            if (string.IsNullOrEmpty(folder) || !Directory.Exists(folder)) return;

            mnuVerifyRepair.Enabled = false;
            lblStatus.Text = "Status: Scanning FITS headers in " + Path.GetFileName(folder) + "...";
            var scanProgress = new Progress<int>(n => lblStatus.Text = string.Format("Status: Checking FITS files in {0}... {1} done", Path.GetFileName(folder), n));
            try {
                var scan = await Task.Run(() => {
                    int total = 0; var bad = new List<string>();
                    foreach (string f in SafeEnumerateFiles(folder)) {
                        string ext = Path.GetExtension(f).ToLowerInvariant();
                        if (!IsSubFile(f)) continue;
                        total++; bool isBad = !IsFitsFileComplete(f); if (!isBad) { try { isBad = FitsIntegrity.IsScrambled(f); } catch { } } if (isBad) bad.Add(f); if (total % 10 == 0) ((IProgress<int>)scanProgress).Report(total);
                    }
                    return new { Total = total, Bad = bad };
                });

                if (scan.Bad.Count == 0) {
                    lblStatus.Text = string.Format("Status: Verified {0} FITS file(s) - 0 damaged.", scan.Total);
                    NightBox.Show(string.Format("All {0} FITS file(s) are complete and valid!", scan.Total), "No Damaged Files");
                    return;
                }

                var msg = string.Format("Found {0} damaged file(s) (truncated or scrambled) out of {1}:\n\n  {2}\n\nSearch connected device to replace them (and quarantine unrecoverable files to '_Corrupt_Truncated')?",
                    scan.Bad.Count, scan.Total, string.Join("\n  ", scan.Bad.ConvertAll(Path.GetFileName).GetRange(0, Math.Min(10, scan.Bad.Count))));
                if (NightBox.Show(this, msg, "Damaged FITS Found", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes) return;

                var devMap = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                bool online = false;
                if (rig != null && !string.IsNullOrWhiteSpace(rig.NetworkPath)) {
                    online = await Task.Run(() => Directory.Exists(rig.NetworkPath));
                    if (!online && rig.RememberCredentials && !string.IsNullOrWhiteSpace(rig.Username)) {
                        string p = CredentialHelper.Decrypt(rig.EncryptedPassword);
                        online = await Task.Run(() => { string e; return SmbConnector.Connect(rig.NetworkPath, rig.Username, p, out e) && Directory.Exists(rig.NetworkPath); });
                    }
                    if (online) {
                        var needed = new HashSet<string>(scan.Bad.ConvertAll(Path.GetFileName), StringComparer.OrdinalIgnoreCase);
                        await Task.Run(() => {
                            foreach (string df in SafeEnumerateFiles(rig.NetworkPath)) {
                                string n = Path.GetFileName(df);
                                if (needed.Contains(n) && !devMap.ContainsKey(n) && IsFitsFileComplete(df)) devMap[n] = df;
                            }
                        });
                    }
                }

                int repaired = 0, quarantined = 0;
                string qDir = Path.Combine(folder, "_Corrupt_Truncated");
                await Task.Run(() => {
                    foreach (string badPath in scan.Bad) {
                        string name = Path.GetFileName(badPath), goodSrc;
                        if (devMap.TryGetValue(name, out goodSrc)) {
                            string tmp = badPath + ".repair.tmp";
                            try {
                                long gl, gt; byte[] good = DirectFile.Read(goodSrc, 0, -1, out gl, out gt);
                                using (var d = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None, 262144)) { d.Write(good, 0, good.Length); d.Flush(true); }
                                if (IsFitsFileComplete(tmp) && !FitsIntegrity.IsScrambled(tmp)) { File.Delete(badPath); File.Move(tmp, badPath); repaired++; AddLog("Repaired from device: " + name, badPath, "", -1); continue; }
                            } catch { }
                            try { if (File.Exists(tmp)) File.Delete(tmp); } catch { }
                        }
                        try { Directory.CreateDirectory(qDir); string qd = Path.Combine(qDir, name); if (File.Exists(qd)) File.Delete(qd); File.Move(badPath, qd); quarantined++; AddLog("Quarantined damaged file: " + name, null, "", -1); } catch { }
                    }
                });
                string summary = string.Format("Done: {0} repaired from device, {1} moved to '_Corrupt_Truncated'{2}.", repaired, quarantined, online ? "" : " (device offline)");
                lblStatus.Text = "Status: " + summary; AddLog(summary, null, "", -1);
                NightBox.Show(this, summary, "Verify & Repair Complete");
            } finally { mnuVerifyRepair.Enabled = true; }
        }

        private static int OrganizeFolderByNightNoonToNoon(string rootFolder)
        {
            var filesByParent = new Dictionary<string, List<Tuple<string, DateTime, string>>>(StringComparer.OrdinalIgnoreCase);

            foreach (string file in SafeEnumerateFiles(rootFolder))
            {
                string ext = Path.GetExtension(file).ToLowerInvariant();
                if (!IsSubFile(file) || IsSetAside(file)) continue;

                string fileName = Path.GetFileName(file);
                if (fileName.StartsWith("Stacked_", StringComparison.OrdinalIgnoreCase)) continue;

                string dir = Path.GetDirectoryName(file) ?? "";
                // An exposure folder stays inside the night folder
                string expSub = dir.Length > rootFolder.TrimEnd('\\', '/').Length && Regex.IsMatch(Path.GetFileName(dir), @"^(?:\d+(?:\.\d+)?s|UnknownExp)$", RegexOptions.IgnoreCase) ? Path.GetFileName(dir) : ""; if (expSub != "") dir = Path.GetDirectoryName(dir) ?? dir;
                string parentBase = Regex.IsMatch(Path.GetFileName(dir), @"^NIGHT_(?:\d{4}-\d{2}-\d{2}|\d+)$", RegexOptions.IgnoreCase)
                    ? (Path.GetDirectoryName(dir) ?? dir)
                    : dir;

                var meta = ParseAstroMetadata(file);
                string typeLower = (meta.ImageType ?? "Light").ToLowerInvariant();
                if (typeLower.Contains("dark") || typeLower.Contains("flat") || typeLower.Contains("bias"))
                    continue;

                DateTime nightDate = GetNoonToNoonNightDate(file);
                if (!filesByParent.ContainsKey(parentBase))
                    filesByParent[parentBase] = new List<Tuple<string, DateTime, string>>();
                filesByParent[parentBase].Add(Tuple.Create(file, nightDate, expSub));
            }

            int moved = 0;
            foreach (var kvp in filesByParent)
            {
                string parentBase = kvp.Key;
                var items = kvp.Value;

                var uniqueDates = new SortedSet<DateTime>();
                foreach (var it in items) uniqueDates.Add(it.Item2);

                var dateToFolder = new Dictionary<DateTime, string>();
                int idx = 1;
                foreach (DateTime d in uniqueDates)
                {
                    dateToFolder[d] = "Night_" + idx;
                    idx++;
                }

                foreach (var it in items)
                {
                    string src = it.Item1;
                    string targetDir = Path.Combine(parentBase, dateToFolder[it.Item2], it.Item3);
                    Directory.CreateDirectory(targetDir);
                    string dest = Path.Combine(targetDir, Path.GetFileName(src));
                    if (!string.Equals(src, dest, StringComparison.OrdinalIgnoreCase))
                    {
                        if (File.Exists(dest)) continue;
                        File.Move(src, dest);
                        moved++;
                    }
                }
            }
            return moved;
        }
        private async Task ApplyPresetAndOrganizeAsync(string presetName)
        {
            var rig = CurrentRig;
            if (rig == null) return;

            string defaultDir = !string.IsNullOrWhiteSpace(rig.DestPath) ? rig.DestPath.Trim() : "";
            if (!string.IsNullOrEmpty(_currentlyDisplayedFile) && File.Exists(_currentlyDisplayedFile))
            {
                var meta = ParseAstroMetadata(_currentlyDisplayedFile);
                if (!string.IsNullOrWhiteSpace(meta.ObjectName) && meta.ObjectName != "Unknown_Object")
                {
                    string objCandidate = GetProjectBaseForRig(rig, meta.ObjectName);
                    if (Directory.Exists(objCandidate)) defaultDir = objCandidate;
                }
            }

            var choice = NightBox.Show(
                string.Format("Create the {0} folder structure and organize existing sub-frames now?\n\nSelect the Object folder (e.g., M 97) in the next window to migrate all subs into the new layout.", presetName),
                "Organize Existing Subs for " + presetName,
                MessageBoxButtons.YesNo,
                MessageBoxIcon.Question);

            if (choice != DialogResult.Yes) return;

            string targetObjFolder = SelectExplorerFolder("Select Object Folder to Organize for " + presetName + " (e.g., M 97)", defaultDir);
            if (string.IsNullOrEmpty(targetObjFolder) || !Directory.Exists(targetObjFolder)) return;

            btnPresetSiril.Enabled = false;
            btnPresetPixInsight.Enabled = false;


            try
            {
                int moved = await Task.Run(() => ReorganizeObjectFolderToRigLayout(targetObjFolder, rig));
                AddLog(string.Format("[{0}] Migrated {1} file(s) into {2} layout inside: {3}", rig.ProfileName, moved, presetName, targetObjFolder), null, rig.ProfileName, _settings.SelectedRigIndex);
                PromptAndCleanEmptyDirs(targetObjFolder);
            }
            catch (Exception ex)
            {
                AddLog(string.Format("[{0}] Folder migration error: {1}", rig.ProfileName, ex.Message), null, rig.ProfileName, _settings.SelectedRigIndex);
                NightBox.Show("Error during folder migration:\n" + ex.Message, "Migration Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            finally
            {
                btnPresetSiril.Enabled = true;
                btnPresetPixInsight.Enabled = true;

            }
        }

        private static int ReorganizeObjectFolderToRigLayout(string projRoot, RigProfile rig)
        {
            bool siril = rig.UseSirilLayout && !rig.IsSeestarMode;
            string baseFramesDir = Path.Combine(projRoot, "Frames");

            string lightsName = siril ? "lights" : "Lights";
            string flatsName  = siril ? "flats"  : "Flats";
            string darksName  = siril ? "darks"  : "Darks";
            string biasesName = siril ? "biases" : "Biases";

            if (siril)
            {
                Directory.CreateDirectory(Path.Combine(baseFramesDir, "process"));
                if (rig.MakeLights) Directory.CreateDirectory(Path.Combine(baseFramesDir, lightsName));
                if (rig.MakeFlats)  Directory.CreateDirectory(Path.Combine(baseFramesDir, flatsName));
                if (rig.MakeDarks)  Directory.CreateDirectory(Path.Combine(baseFramesDir, darksName));
                if (rig.MakeBiases) Directory.CreateDirectory(Path.Combine(baseFramesDir, biasesName));
            }
            else
            {
                Directory.CreateDirectory(Path.Combine(projRoot, "Stacked"));
                if (rig.MakeLights) Directory.CreateDirectory(Path.Combine(baseFramesDir, lightsName));
                if (rig.MakeFlats)  Directory.CreateDirectory(Path.Combine(baseFramesDir, flatsName));
                if (rig.MakeDarks)  Directory.CreateDirectory(Path.Combine(baseFramesDir, darksName));
                if (rig.MakeBiases) Directory.CreateDirectory(Path.Combine(baseFramesDir, biasesName));
            }

            var allFiles = new List<string>();
            foreach (string f in SafeEnumerateFiles(projRoot))
            {
                string dir = Path.GetDirectoryName(f) ?? "";
                // Masters and PixInsight projects that AstroTidy has put away stay where they are
                if ((dir + "\\").IndexOf("\\Master_Cal\\", StringComparison.OrdinalIgnoreCase) >= 0 || (dir + "\\").IndexOf("\\PI_Projects\\", StringComparison.OrdinalIgnoreCase) >= 0 || dir.IndexOf(".pxiproject", StringComparison.OrdinalIgnoreCase) >= 0) continue;
                if (IsSetAside(f) || dir.IndexOf("\\Logs", StringComparison.OrdinalIgnoreCase) >= 0 ||
                    dir.IndexOf("\\Masters", StringComparison.OrdinalIgnoreCase) >= 0)
                    continue;

                string ext = Path.GetExtension(f).ToLowerInvariant();
                if (IsSubFile(f) || ext == ".jpg" || ext == ".jpeg" || ext == ".png")
                    allFiles.Add(f);
            }

            var lightNightDatesByParent = new Dictionary<string, SortedSet<DateTime>>(StringComparer.OrdinalIgnoreCase);
            var fileTargetParents = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            var fileNightDates = new Dictionary<string, DateTime>(StringComparer.OrdinalIgnoreCase); var fileExposures = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            var fileNightGroups = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            bool sharedNights = NightsShared(rig);
            // Lights and flats of one filter are numbered together when they use the same layout
            Action<string, string, string> addNight = (file, parent, filter) =>
            {
                DateTime nd = GetNoonToNoonNightDate(file); string g = sharedNights ? "shared|" + (rig.LightsByFilter ? filter : "") : parent;
                fileNightDates[file] = nd; fileNightGroups[file] = g;
                if (!lightNightDatesByParent.ContainsKey(g)) lightNightDatesByParent[g] = new SortedSet<DateTime>();
                lightNightDatesByParent[g].Add(nd);
            };

            foreach (string f in allFiles)
            {
                string ext = Path.GetExtension(f).ToLowerInvariant();
                bool isFits = IsSubFile(f);
                string fn = Path.GetFileName(f);
                bool isStacked = fn.StartsWith("Stacked_", StringComparison.OrdinalIgnoreCase) ||
                                 f.IndexOf("\\Stacked\\", StringComparison.OrdinalIgnoreCase) >= 0;

                if (!isFits)
                {
                    fileTargetParents[f] = Path.Combine(projRoot, "Previews");
                    continue;
                }
                if (isStacked)
                {
                    fileTargetParents[f] = Path.Combine(projRoot, "Stacked");
                    continue;
                }

                var meta = ParseAstroMetadata(f);
                string t = (meta.ImageType ?? "Light").ToLowerInvariant();
                if (IsDarkFlat(t)) fileTargetParents[f] = DarkFlatsFolder(baseFramesDir, rig, siril, meta.Exposure);
                else if (t.Contains("dark"))
                {
                    string d = Path.Combine(baseFramesDir, darksName);
                    if (!siril && rig.DarksByExp) d = Path.Combine(d, meta.Exposure);
                    fileTargetParents[f] = d;
                }
                else if (t.Contains("flat"))
                {
                    string d = Path.Combine(baseFramesDir, flatsName);
                    if (!siril && rig.FlatsByFilter) d = Path.Combine(d, meta.Filter);
                    fileTargetParents[f] = d;
                    if (!siril && rig.GroupFlatsByNight) addNight(f, d, meta.Filter);
                }
                else if (t.Contains("bias") || t.Contains("offset"))
                {
                    fileTargetParents[f] = Path.Combine(baseFramesDir, biasesName);
                }
                else
                {
                    string d = Path.Combine(baseFramesDir, lightsName);
                    if (!siril && rig.LightsByFilter) d = Path.Combine(d, meta.Filter);
                    fileTargetParents[f] = d; if (!siril && rig.LightsByExp) fileExposures[f] = meta.Exposure;

                    if (!siril && rig.GroupLightsByNight) addNight(f, d, meta.Filter);
                }
            }

            var nightLookup = new Dictionary<string, Dictionary<DateTime, string>>(StringComparer.OrdinalIgnoreCase);
            foreach (var kvp in lightNightDatesByParent)
            {
                var map = new Dictionary<DateTime, string>();
                int idx = 1;
                foreach (DateTime d in kvp.Value)
                {
                    map[d] = "Night_" + idx;
                    idx++;
                }
                nightLookup[kvp.Key] = map;
            }

            int moved = 0;
            foreach (string src in allFiles)
            {
                string targetDir;
                if (!fileTargetParents.TryGetValue(src, out targetDir)) continue;

                DateTime nd;
                Dictionary<DateTime, string> map;
                if (fileNightDates.TryGetValue(src, out nd) && nightLookup.TryGetValue(fileNightGroups[src], out map))
                {
                    targetDir = Path.Combine(targetDir, map[nd]);
                }
                string expName; if (fileExposures.TryGetValue(src, out expName)) targetDir = Path.Combine(targetDir, expName);

                Directory.CreateDirectory(targetDir);
                string dest = Path.Combine(targetDir, Path.GetFileName(src));
                if (!string.Equals(src, dest, StringComparison.OrdinalIgnoreCase))
                {
                    if (File.Exists(dest)) continue;
                    File.Move(src, dest);
                    moved++;
                }
            }
            return moved;
        }
        private void PromptAndCleanEmptyDirs(string rootFolder)
        {
            if (string.IsNullOrWhiteSpace(rootFolder) || !Directory.Exists(rootFolder)) return;

            var allDirs = new List<string>(Directory.GetDirectories(rootFolder, "*", SearchOption.AllDirectories));
            allDirs.Sort((a, b) => b.Length.CompareTo(a.Length));

            var emptyDirs = new List<string>();
            var remainingFilesInOldDirs = new List<string>();
            var emptySet = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            var rig = CurrentRig;
            bool siril = (rig != null && rig.UseSirilLayout && !rig.IsSeestarMode);
            string activeBase = Path.Combine(rootFolder, "Frames");
            var protectedDirs = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
            {
                Path.Combine(activeBase, "process"),
                Path.Combine(rootFolder, "Stacked"),
                Path.Combine(rootFolder, "Logs"),
                Path.Combine(activeBase, siril ? "lights" : "Lights"),
                Path.Combine(activeBase, siril ? "flats" : "Flats"),
                Path.Combine(activeBase, siril ? "darks" : "Darks"),
                Path.Combine(activeBase, siril ? "biases" : "Biases")
            };

            foreach (string dir in allDirs)
            {
                string name = Path.GetFileName(dir);
                if (protectedDirs.Contains(dir) ||
                    string.Equals(name, "process", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(name, "Stacked", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(name, "Logs", StringComparison.OrdinalIgnoreCase))
                    continue;

                string[] files = new string[0];
                string[] subDirs = new string[0];
                try { files = Directory.GetFiles(dir); } catch { }
                try { subDirs = Directory.GetDirectories(dir); } catch { }

                bool hasNonEmptyChild = false;
                foreach (string sd in subDirs)
                {
                    if (!emptySet.Contains(sd)) { hasNonEmptyChild = true; break; }
                }

                if (files.Length == 0 && !hasNonEmptyChild)
                {
                    emptyDirs.Add(dir);
                    emptySet.Add(dir);
                }
                else if (files.Length > 0 && Regex.IsMatch(name, @"^NIGHT_\d{4}-\d{2}-\d{2}$", RegexOptions.IgnoreCase))
                {
                    foreach (string rf in files) remainingFilesInOldDirs.Add(rf);
                }
            }

            if (emptyDirs.Count == 0 && remainingFilesInOldDirs.Count == 0)
                return;

            var sb = new StringBuilder();
            sb.AppendLine("The following old/unused folders were found after organizing:");
            sb.AppendLine();
            int showDirs = Math.Min(emptyDirs.Count, 15);
            for (int i = 0; i < showDirs; i++)
                sb.AppendLine("  - " + emptyDirs[i].Replace(rootFolder, "").TrimStart('\\'));
            if (emptyDirs.Count > 15)
                sb.AppendLine(string.Format("  ...and {0} more empty folder(s).", emptyDirs.Count - 15));

            sb.AppendLine();
            sb.AppendLine(string.Format("Remaining files inside old folders: {0}", remainingFilesInOldDirs.Count));
            if (remainingFilesInOldDirs.Count > 0)
            {
                int showFiles = Math.Min(remainingFilesInOldDirs.Count, 10);
                for (int i = 0; i < showFiles; i++)
                    sb.AppendLine("  ! " + remainingFilesInOldDirs[i].Replace(rootFolder, "").TrimStart('\\'));
                sb.AppendLine("\n(Note: Folders containing files will NOT be deleted.)");
            }
            sb.AppendLine("\nDelete these empty folders now?");

            if (NightBox.Show(this, sb.ToString(), "Confirm Empty Folder Cleanup", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
            {
                int deleted = 0;
                foreach (string dir in emptyDirs)
                {
                    try
                    {
                        if (Directory.Exists(dir) && Directory.GetFileSystemEntries(dir).Length == 0)
                        {
                            Directory.Delete(dir, false);
                            deleted++;
                        }
                    }
                    catch { }
                }
                AddLog(string.Format("Cleaned up {0} empty folder(s) inside: {1}", deleted, rootFolder), null, "", -1);
            }
        }

        // Exposure and folder names are written the same way as in AstroTidy, so both apps use the same folders
        private static string ExposureName(double sec) { return Math.Round(sec, 4).ToString("0.####", System.Globalization.CultureInfo.InvariantCulture) + "s"; }
        private static string CleanName(string s) { s = Regex.Replace(s, @"[\\/:*?""<>|\x00-\x1f]", "_").Trim().TrimEnd('.', ' '); return s == "" ? "Unnamed" : s; }

        private static AstroMetadata ParseAstroMetadata(string filePath)
        {
            string baseName = Path.GetFileNameWithoutExtension(filePath);
            var cards = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            bool isXisf = XisfImageLoader.IsXisf(filePath);
            if (isXisf) { try { var xd = XisfImageLoader.ReadHeader(filePath); if (xd != null) cards = XisfImageLoader.ReadKeywords(xd); } catch { } }
            else try {
                using (var fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] block = new byte[2880]; int read;
                    while ((read = fs.Read(block, 0, 2880)) > 0) {
                        for (int off = 0; off + 80 <= read; off += 80) {
                            string card = Encoding.ASCII.GetString(block, off, 80);
                            string key = card.Substring(0, 8).Trim();
                            if (key == "END") { read = 0; break; }
                            if (card.Length > 10 && card[8] == '=' && card[9] == ' ') {
                                string vp = card.Substring(10);
                                if (vp.StartsWith("'")) { int q = vp.IndexOf('\'', 1); if (q > 1) cards[key] = vp.Substring(1, q - 1).Trim(); }
                                else { int sl = vp.IndexOf('/'); cards[key] = (sl >= 0 ? vp.Substring(0, sl) : vp).Trim(); }
                            }
                        }
                        if (cards.Count > 400) break;
                    }
                }
            } catch { }

            Func<string[], string> getK = keys => { foreach (var k in keys) if (cards.ContainsKey(k) && !string.IsNullOrWhiteSpace(cards[k])) return cards[k]; return null; };
            string obj = getK(new[] { "OBJECT", "OBJNAME", "TARGET", "TARGNAME" });
            string filter = getK(new[] { "FILTER", "FILTER1", "FILTNAME", "INSFLNAM" });
            string imgType = getK(new[] { "IMAGETYP", "FRAMETYP" }) ?? "Light";
            string rawExp = getK(new[] { "EXPTIME", "EXPOSURE" });
            double val; string exp = null;
            if (rawExp != null && double.TryParse(rawExp, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out val))
                exp = ExposureName(val);

            if (string.IsNullOrWhiteSpace(filter)) {
                var mFileFilt = Regex.Match(baseName, @"(?:^|[_\-\s])(?:FILTER[-_])?(Ha|H-alpha|OIII|O3|SII|S2|Lum|Luminance|Red|Green|Blue|UVIR|IRCut|DualBand|LP|H|O|S|L|R|G|B)(?:$|[_\-\s])", RegexOptions.IgnoreCase);
                filter = mFileFilt.Success ? mFileFilt.Groups[1].Value : "NoFilter";
            }
            if (string.IsNullOrWhiteSpace(exp)) {
                var mFileExp = Regex.Match(baseName, @"(?:^|[_\-\s])(\d+(?:\.\d+)?)s(?:$|[_\-\s])", RegexOptions.IgnoreCase);
                exp = (mFileExp.Success && double.TryParse(mFileExp.Groups[1].Value, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out val)) ? ExposureName(val) : "UnknownExp";
            }
            if (string.IsNullOrWhiteSpace(obj)) obj = "Unknown_Object";

            return new AstroMetadata { ObjectName = CleanName(obj), Filter = CleanName(filter), Exposure = exp, ImageType = imgType };
        }
        private void FetchAllDeviceLogs()
        {
            for (int i = 0; i < _settings.Rigs.Count; i++)
            {
                if (!string.IsNullOrWhiteSpace(_settings.Rigs[i].NetworkPath) && !string.IsNullOrWhiteSpace(_settings.Rigs[i].DestPath))
                {
                    FetchDeviceLogsForRig(i);
                }
            }
        }

        private void FetchDeviceLogsForRig(int rigIndex)
        {
            var rig = _settings.Rigs[rigIndex];
            if (rig.IsNinaMode)
            {
                AddLog(string.Format("[{0}] N.I.N.A. keeps its logs outside the image folder, so they are not downloaded.", rig.ProfileName), null, rig.ProfileName, rigIndex);
                return;
            }
            string serverRoot = SmbConnector.GetServerRoot(rig.NetworkPath);
            var candidateLogDirs = new List<string>
            {
                Path.Combine(rig.NetworkPath, "log"),
                Path.Combine(serverRoot, "EMMC Images", "log"),
                Path.Combine(serverRoot, "MyWorks", "log"),
                Path.Combine(serverRoot, "log")
            };

            string foundLogDir = null;
            foreach (string dir in candidateLogDirs)
            {
                if (Directory.Exists(dir))
                {
                    foundLogDir = dir;
                    break;
                }
            }

            if (foundLogDir == null)
            {
                AddLog(string.Format("[{0}] No device log folder found on {1}.", rig.ProfileName, serverRoot), null, rig.ProfileName, rigIndex);
                return;
            }

            var targetFolders = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            if (_touchedObjectsByRig.ContainsKey(rigIndex) && _touchedObjectsByRig[rigIndex].Count > 0)
            {
                foreach (string proj in _touchedObjectsByRig[rigIndex])
                    targetFolders.Add(Path.Combine(proj, "Logs"));
            }
            else
            {
                string detectedObj = DetectLatestObjectOnDevice(rig.NetworkPath);
                if (!string.IsNullOrWhiteSpace(detectedObj))
                {
                    string projRoot = GetProjectBaseForRig(rig, detectedObj);
                    targetFolders.Add(Path.Combine(projRoot, "Logs"));
                }
                else
                {
                    targetFolders.Add(Path.Combine(rig.DestPath.Trim(), "Logs"));
                }
            }

            DateTime cutoff = DateTime.Now.AddHours(-18);
            int copied = 0;

            try
            {
                var logFiles = Directory.GetFiles(foundLogDir, "*.txt", SearchOption.AllDirectories);
                foreach (string lf in logFiles)
                {
                    if (File.GetLastWriteTime(lf) < cutoff) continue;
                    foreach (string destLogDir in targetFolders)
                    {
                        Directory.CreateDirectory(destLogDir);
                        string dst = Path.Combine(destLogDir, Path.GetFileName(lf));
                        File.Copy(lf, dst, true);
                    }
                    copied++;
                }
                AddLog(string.Format("[{0}] Downloaded {1} session/guide log file(s) from {2}.", rig.ProfileName, copied, foundLogDir), null, rig.ProfileName, rigIndex);
            }
            catch (Exception ex)
            {
                AddLog(string.Format("[{0}] Failed to fetch device logs: {1}", rig.ProfileName, ex.Message), null, rig.ProfileName, rigIndex);
            }
        }

        private static string DetectLatestObjectOnDevice(string networkPath)
        {
            if (string.IsNullOrWhiteSpace(networkPath) || !Directory.Exists(networkPath))
                return null;

            string newestFits = null;
            DateTime newestTime = DateTime.MinValue;

            foreach (string f in SafeEnumerateFiles(networkPath))
            {
                string ext = Path.GetExtension(f).ToLowerInvariant();
                if (!IsSubFile(f)) continue;
                try
                {
                    DateTime wt = File.GetLastWriteTime(f);
                    if (wt > newestTime)
                    {
                        newestTime = wt;
                        newestFits = f;
                    }
                }
                catch { }
            }

            if (newestFits == null) return null;
            var meta = ParseAstroMetadata(newestFits);
            return (meta != null && !string.IsNullOrWhiteSpace(meta.ObjectName) && meta.ObjectName != "Unknown_Object")
                ? meta.ObjectName
                : null;
        }

        private List<string> GetActiveSessionLogFolders()
        {
            var folders = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            foreach (var kvp in _touchedObjectsByRig)
            {
                foreach (string projRoot in kvp.Value)
                {
                    if (!string.IsNullOrWhiteSpace(projRoot))
                        folders.Add(Path.Combine(projRoot, "Logs"));
                }
            }

            if (folders.Count == 0)
            {
                foreach (int rigIdx in _seenFilesByRig.Keys)
                {
                    if (rigIdx >= 0 && rigIdx < _settings.Rigs.Count)
                    {
                        string dst = (_settings.Rigs[rigIdx].DestPath ?? "").Trim();
                        if (!string.IsNullOrWhiteSpace(dst))
                            folders.Add(Path.Combine(dst, "Logs"));
                    }
                }
            }

            if (folders.Count == 0 && CurrentRig != null && !string.IsNullOrWhiteSpace(CurrentRig.DestPath))
            {
                folders.Add(Path.Combine(CurrentRig.DestPath.Trim(), "Logs"));
            }

            if (folders.Count == 0)
            {
                folders.Add(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Logs"));
            }

            return new List<string>(folders);
        }

        private void SaveAppLogInteractive()
        {
            var logDirs = GetActiveSessionLogFolders();
            string defaultDir = logDirs[0];
            try { Directory.CreateDirectory(defaultDir); } catch { }

            using (var sfd = new SaveFileDialog())
            {
                sfd.Title = "Save Downloader Session Log";
                sfd.Filter = "Text Files (*.txt)|*.txt";
                sfd.FileName = "LiveDownloader_Log_" + DateTime.Now.ToString("yyyyMMdd_HHmmss") + ".txt";
                if (Directory.Exists(defaultDir))
                    sfd.InitialDirectory = defaultDir;

                if (Night.File(sfd, this) == DialogResult.OK)
                {
                    WriteLogToFile(sfd.FileName);
                    AddLog("Saved app log to: " + sfd.FileName, null, "", -1);
                }
            }
        }

        private void SaveAppLogAutomatic()
        {
            string stamp = DateTime.Now.ToString("yyyyMMdd_HHmmss");
            string fileName = "LiveDownloader_Log_" + stamp + ".txt";
            var logDirs = GetActiveSessionLogFolders();

            foreach (string dir in logDirs)
            {
                try
                {
                    Directory.CreateDirectory(dir);
                    string file = Path.Combine(dir, fileName);
                    WriteLogToFile(file);
                    AddLog("Auto-saved app log to: " + file, null, "", -1);
                }
                catch (Exception ex)
                {
                    AddLog("Failed to auto-save app log to " + dir + ": " + ex.Message, null, "", -1);
                }
            }
        }

        private void WriteLogToFile(string path)
        {
            var sb = new StringBuilder();
            foreach (var item in lstLog.Items)
            {
                var entry = item as LogFileReference;
                sb.AppendLine(entry != null ? entry.DisplayText : item.ToString());
            }
            File.WriteAllText(path, sb.ToString(), Encoding.UTF8);
        }

        private static IEnumerable<string> SafeEnumerateFiles(string root)
        {
            var stack = new Stack<string>();
            stack.Push(root);
            while (stack.Count > 0)
            {
                string dir = stack.Pop();
                string[] files = null;
                try { files = Directory.GetFiles(dir); } catch { }
                if (files != null)
                {
                    foreach (string f in files) yield return f;
                }
                string[] subDirs = null;
                try { subDirs = Directory.GetDirectories(dir); } catch { }
                if (subDirs != null)
                {
                    foreach (string d in subDirs) stack.Push(d);
                }
            }
        }

        private static readonly Dictionary<string, Tuple<string, DateTime>> _settling = new Dictionary<string, Tuple<string, DateTime>>(StringComparer.OrdinalIgnoreCase);

        private static bool IsFileReady(string path, bool isFits)
        {
            try
            {
                var fi1 = new FileInfo(path);
                if (!fi1.Exists || fi1.Length < 2880) return false;

                // Recent FITS files must stay completely unchanged for 15 seconds first, because the ASIAIR
                // goes back and rewrites each sub with plate-solve data shortly after saving it.
                if (isFits && Math.Abs((DateTime.UtcNow - fi1.LastWriteTimeUtc).TotalMinutes) < 10.0)
                {
                    string sig = FitsIntegrity.Signature(path);
                    lock (_settling)
                    {
                        Tuple<string, DateTime> prev;
                        if (!_settling.TryGetValue(path, out prev) || prev.Item1 != sig)
                        {
                            _settling[path] = Tuple.Create(sig, DateTime.UtcNow);
                            return false;
                        }
                        if ((DateTime.UtcNow - prev.Item2).TotalSeconds < 15.0) return false;
                    }
                }

                // Wait at least 2.5 seconds after ASIAIR finishes writing so Samba's page cache flushes completely
                if ((DateTime.UtcNow - fi1.LastWriteTimeUtc).TotalSeconds < 2.5)
                    return false;

                long size1 = fi1.Length;
                DateTime mod1 = fi1.LastWriteTimeUtc;

                System.Threading.Thread.Sleep(1000);

                var fi2 = new FileInfo(path);
                if (!fi2.Exists || fi2.Length != size1 || fi2.LastWriteTimeUtc != mod1)
                    return false;

                if (isFits && !IsFitsFileComplete(path))
                    return false;

                using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read))
                {
                    return fs.Length == size1;
                }
            }
            catch { return false; }
        }

        // FITS files, plus XISF subs saved by N.I.N.A.
        private static bool IsSubFile(string path)
        {
            string e = Path.GetExtension(path).ToLowerInvariant();
            return e == ".fit" || e == ".fits" || e == ".fts" || (e == ".xisf" && XisfImageLoader.IsNinaSub(path));
        }

        private static bool IsFitsFileComplete(string path)
        {
            try
            {
                if (XisfImageLoader.IsXisf(path)) return XisfImageLoader.IsComplete(path);
                using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                {
                    long fileLen = fs.Length;
                    if (fileLen < 2880) return false;

                    int width = 0, height = 0, naxis = 0, naxis3 = 1, bitpix = 0;
                    byte[] card = new byte[80];
                    long bytesReadTotal = 0;
                    bool endFound = false;

                    while (!endFound)
                    {
                        int read = fs.Read(card, 0, 80);
                        if (read < 80) return false;
                        bytesReadTotal += 80;
                        string line = Encoding.ASCII.GetString(card);
                        string key = line.Substring(0, 8).Trim();
                        if (key == "END")
                        {
                            endFound = true;
                        }
                        else if (line.Length > 10 && line[8] == '=')
                        {
                            string valPart = line.Substring(10);
                            int slashIdx = valPart.IndexOf('/');
                            if (slashIdx >= 0 && !valPart.TrimStart().StartsWith("'"))
                                valPart = valPart.Substring(0, slashIdx);
                            valPart = valPart.Trim();

                            if (key == "NAXIS") int.TryParse(valPart, out naxis);
                            else if (key == "NAXIS1") int.TryParse(valPart, out width);
                            else if (key == "NAXIS2") int.TryParse(valPart, out height);
                            else if (key == "NAXIS3") int.TryParse(valPart, out naxis3);
                            else if (key == "BITPIX") int.TryParse(valPart, out bitpix);
                        }

                        if (bytesReadTotal > 288000) return false;
                    }

                    if (!endFound || width <= 0 || height <= 0 || bitpix == 0)
                        return false;

                    long headerPadded = ((bytesReadTotal + 2879) / 2880) * 2880;
                    int bytesPerSample = Math.Abs(bitpix) / 8;
                    int planes = (naxis >= 3 && naxis3 == 3) ? 3 : 1;
                    long expectedMinBytes = headerPadded + ((long)width * height * planes * bytesPerSample);

                    return fileLen >= expectedMinBytes;
                }
            }
            catch { return false; }
        }

        private static string SelectExplorerFolder(string title, string startDir)
        {
            using (var dialog = new OpenFileDialog())
            {
                dialog.Title = title;
                dialog.ValidateNames = false;
                dialog.CheckFileExists = false;
                dialog.CheckPathExists = false;
                dialog.DereferenceLinks = false;
                dialog.RestoreDirectory = true;
                dialog.FileName = "Select This Folder";
                if (!string.IsNullOrWhiteSpace(startDir) && Directory.Exists(startDir))
                    dialog.InitialDirectory = startDir;

                if (Night.File(dialog) == DialogResult.OK)
                {
                    string picked = Path.GetDirectoryName(dialog.FileName);
                    if (!string.IsNullOrWhiteSpace(picked) && Directory.Exists(picked))
                        return picked;
                }
            }
            return null;
        }

        private static string PromptForText(string title, string prompt, string defaultVal)
        {
            using (var form = new AstroForm())
            {
                form.Text = title;
                form.ClientSize = new Size(380, 130);
                form.StartPosition = FormStartPosition.CenterParent;
                form.FormBorderStyle = FormBorderStyle.FixedDialog;
                form.MaximizeBox = false;
                form.MinimizeBox = false;

                var lbl = new Label { Text = prompt, Location = new Point(14, 14), AutoSize = true };
                var txt = new TextBox { Text = defaultVal, Location = new Point(14, 38), Size = new Size(350, 24) };
                var btnOk = new Button { Text = "OK", Location = new Point(204, 80), Size = new Size(76, 28), DialogResult = DialogResult.OK };
                var btnCancel = new Button { Text = "Cancel", Location = new Point(288, 80), Size = new Size(76, 28), DialogResult = DialogResult.Cancel };

                form.AcceptButton = btnOk;
                form.CancelButton = btnCancel;
                form.Controls.AddRange(new Control[] { lbl, txt, btnOk, btnCancel });
                return form.ShowDialog() == DialogResult.OK ? txt.Text : null;
            }
        }

        private async Task CheckForUpdatesAsync(bool manualCheck) {
            try {
                ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)12288;
                string json = await Task.Run(() => { using (var wc = new WebClient()) { wc.Headers.Add("User-Agent", "AstroPull-Updater"); return wc.DownloadString(VersionCheckUrl + "?t=" + DateTime.UtcNow.Ticks); } });
                var info = new JavaScriptSerializer().Deserialize<RemoteVersionInfo>(json);
                if (info == null || string.IsNullOrWhiteSpace(info.version) || string.IsNullOrWhiteSpace(info.url)) return;
                if (new Version(info.version.Trim()) > new Version(CurrentAppVersion)) {
                    string msg = string.Format("A new version of AstroPull (v{0}) is available!\nYou are running v{1}.\n\nWhat's New:\n{2}\n\nInstall update now?", info.version, CurrentAppVersion, info.notes ?? "Improvements and bug fixes.");
                    if (NightBox.Show(msg, "AstroPull Update Available", MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes) await DownloadAndInstallUpdateAsync(info.url);
                } else if (manualCheck) NightBox.Show("You are running the latest version (v" + CurrentAppVersion + ").", "Up to Date", MessageBoxButtons.OK, MessageBoxIcon.Information);
            } catch (Exception ex) { if (manualCheck) NightBox.Show("Update check error: " + ex.Message, "Update Check Failed", MessageBoxButtons.OK, MessageBoxIcon.Warning); }
        }

        private async Task DownloadAndInstallUpdateAsync(string downloadUrl) {
            try {
                string tempExe = Path.Combine(Path.GetTempPath(), "AstroPull_update.exe"), targetExe = Application.ExecutablePath, bat = Path.Combine(Path.GetTempPath(), "astropull_swap.bat");
                if (File.Exists(tempExe)) File.Delete(tempExe);
                using (var pf = new AstroForm { Text = "Downloading Update...", Size = new Size(360, 110), StartPosition = FormStartPosition.CenterParent, FormBorderStyle = FormBorderStyle.FixedDialog, ControlBox = false }) {
                    pf.Controls.Add(new Label { Text = "Downloading AstroPull update, please wait...", Location = new Point(20, 22), AutoSize = true });
                    pf.Show(this); Application.DoEvents();
                    await Task.Run(() => { ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12 | (SecurityProtocolType)12288; using (var wc = new WebClient()) { wc.Headers.Add("User-Agent", "AstroPull-Updater"); wc.DownloadFile(downloadUrl, tempExe); } });
                }
                byte[] hdr = new byte[2];
                using (var fs = File.OpenRead(tempExe)) { fs.Read(hdr, 0, 2); }
                if (new FileInfo(tempExe).Length < 100000 || hdr[0] != 0x4D || hdr[1] != 0x5A) {
                    File.Delete(tempExe);
                    NightBox.Show("Downloaded file was not a valid Windows executable.", "Update Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return;
                }
                string swapScript = "@echo off\r\n:retry\r\ntimeout /t 1 /nobreak >nul\r\ncopy /y \"" + tempExe + "\" \"" + targetExe + "\" >nul 2>&1\r\nif errorlevel 1 goto retry\r\ndel /f /q \"" + tempExe + "\" >nul 2>&1\r\nstart \"\" \"" + targetExe + "\"\r\ndel \"%~f0\"\r\n";
                File.WriteAllText(bat, swapScript, Encoding.ASCII);
                System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo { FileName = bat, WindowStyle = System.Diagnostics.ProcessWindowStyle.Hidden, CreateNoWindow = true });
                Environment.Exit(0);
            } catch (Exception ex) { NightBox.Show("Update failed: " + ex.Message, "Update Error", MessageBoxButtons.OK, MessageBoxIcon.Error); }
        }

        [STAThread]
        public static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new MainForm());
        }
    }
}
'@

Set-Content -LiteralPath $CsPath -Value $CSharpCode -Encoding UTF8

$IcoPath = Join-Path $AppDir "astropull.ico"
[System.IO.File]::WriteAllBytes($IcoPath, [Convert]::FromBase64String("AAABAAMAEBAAAAEAIACXAgAANgAAACAgAAABACAAdQcAAM0CAAAwMAAAAQAgANsOAABCCgAAiVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAIsSURBVDhPpZPrS5NRAIf9U1okCWXGcheiRV7adMTmhXdOd2Gb6GzOd9OZm5k61gW7WVBEVNqIEc7mLEvpg2RZ5JfAjDK3D4Zlpv0TT7x+GG6LEPrwfDi/c3jO4ZzfKQAK/oe8YCera+t8+75Obv5PwcbmFvGJBK52H4KzFcHpxtXh386kudz1WYPlVAqxJ8RBjR6Z4iTHzVbUgom9ikoKVVrEYIgvK+ksSdbOvmAve+TlKMurqGk0cfVpBF/Ug7zSyD6VjpKKevx9g2xs/s5IMoLHT8Y5ptVz/0oLoYANtcmG+KwNS8yKXHByoNpKqcFBcWUD45PJfIHL60NorKfW7qDO20d9ZxjDHQvmB614Lt6mpmMAjVWkuELA0e7PFqyu/cDc7Eam1OIIDRGdnif5+gPhuzH6bz3k5cJHXi2mCN0YRabS0+ByZ14nI5BCmVKHoa2XC/fiPJqaZfr9IvOf0swtpZl8t0Sd9xwyhRazJFjbIZBwev0UaYyU2TtpPnuN6PM5YjNvic8uMPLiDTfHZtA1uZAdqcDh8eXfwdhEAtUpK+oGL7buSwyNJhiOTXE5muTM9RGaAufpFi0oyqq3O5En+Plri8BghEN6O9auCO6BYQzuXlS1LjQGAdEt0Gg24guGsgqVEUgsp9J09Ycp0Zkp1BgpOlpF6QkdhzVa9qt1iD1BPn9d+XuRMieRqpxMYD8tIjhaMDlbkJ54PLmLKucifSaJ3HzXgt3wBzRftwglxv+uAAAAAElFTkSuQmCCiVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAcKSURBVFhHxZfZU1RnGsbzj4RVEdMRWRoaI25NbzRbLzRLAwouiLhjokYFsQGH3hdoZJVFaUUY0RHFBQUSBY2imBjjTWbKqbmZEc38B7+pc5SZxIZIbpyLp07VU1997/O9+/kE+OT/iSDiYyOI+NgIIhaDV6/fMPVohquj34iYmn7K7JtfeP/cYhBELATBaPvZC3j8Ptw+G3aPFbvbitNrw91ox9vkxHvKT8fZC7x6vXgxQcR8ON03gKfRicNjRWMqJjReTmh8KiFxcj59h7CEVNQ5xbi8NjxNLk4HBhclIoj4NYSXnLA6aW3zkqjQiYaXJKlE4+EyDRGrM4lYnUGoTMNSmYqQeDmfxsrFs61tHix21wdDE0T8z/gbLDY71XU14ktT0nPEb5hUSViyhpUZ+dR113Oo7Us+U+uITFYTKZUTniAnQvrWO9V1JzhWb2X2zb8XFBFEzKHO7qJGMB67gbD4ty4OTVAQIVOzQmnAuHcnU7M9BP5ahWarGXmWjuTUNCSrFITFpxKWqCZcpqX6ZB21Ds8fE3D63CCtHb53sZYTkZjKaoWG4iI9xyrNHPxqK3tOHiXw0oLr+S7WlZUh0eQTviqN0CQ1S1OyiFPloi3cRtRaAy2dfrrOD80rIogQXH/S3iDGMVKaSvIGJW31Jdw9swvP8U2syzaxyryDjP2VNDwv5+CjIlK2bSfZvItoZR7LNphYJs8lTluEqnA7y9abSMnehNfvmTcfggQIZWR3N7A0Sc7+ciMvRmsYD+yjoMiIND2P5Roza8s3sn+oggOPCymdMFDQZSaptIj4nO3EZJUSp9/CiowSJJpiPkvNI2qNHo/fTUdfcGUECfA0N6I2FpK4TsnEQBXe2s3EqQxI0szEZJeKkBZUoGszkXfTQM6IAUWDnvWllej2HCet7BCy4n0kF+5mRXoJ0fI8lqzOIi1/M85G3+8LmH39C55GByFxG8RsXqPWEqsyYKg4zO5aLyf8vbQMjJCz9zjq8gOkdxrIbDdR3dxNY/816tv7OeRoR1t2kKKDJ0kwbCNqnZH1+kJCpUqxcb1fEb8RMPloBk+jnZBYIevlhMnUxKSZOX1ljLbLd+i59g3Xv3vGtfvf0375DkdbOjngOcUhZzue7gHOj0ww9vgnbk0/5+bjFyg27WPpWj2hUjUhcam4fXbuT3+/sIDhW+PiochEpVjHUSlalqsKsHVfFA1euP2AwbGHdFy6LRr90trCbouXzos3ePbyn/z4938x9dNLrj18zuV7M8RmbCRiVQYh8W9L0+Ozi7NjYQE3x8W+LnQ6seaTtXyuLeaws522S7dFN1tb++gcvMrwt4+4NvWEyR9/5sGLv/H453+Ixq9MPWP4wTOcZ4aQaIsJFfqBVEloXKro3aujEwsLECacGIJ3HU9oJDGZJWyvcuLovUTB3hoGRicZuf+UkakZhiefcOPhD4zNvODOkxf0jz1iYPwxA+PTVJzwEK3IFe+JkqlEAd5GB/enny4sQOgB7kaH+PqwRBWRKdnEZG0mv9LCEW8vpl3VdP/lDv23Jglcv8vg7Qdc+naaK5NP6Bm5S8/1e5y9dR934CrG3cdYLjcQ8m5oCV4Vpuj7veA3AgS4m3xoTBsJT9KQottIrK6MzB1H2Vnrx1hxjO4rY5wauEHH0Cg9wxMErt+jdWiUloujtF8ew9Z7mbqOQfRbKtCZ9CxJUhApVaI0FuLwfaAMBbSd6cfhtRO1OpPcsj3E6ctRlR2m6KsGiitrsfcOieHwnhumeeA63nNX8QSGcQeGOd5ynmP+AEd9vUhUuVTtK0CdrhXniNDcOvsGPixACIOnyc0XmYVEy/OJzd6KLG8nhQfq2XzoT9S2nhPr3dr1Z7E66tsvUN3cx+56PwWVFlKL97BSncv2rbmMny5Htl4ltnWv34Vw9/v2ggQI6Oy7QGd3iyhAKrRW3Vb05UfYUe3C0hLgqLeHw+4utnxtI7v8a5JzypCkFSFR56HSG+k8WcJY1w5yDOniJG3r8NG1wIISRMyhzumh1mEjar2JmIxS0jbtZZfFR/6eGlQllWKNC0aXK0ysUBhJSM2kYouRqr0mzHmZJKwVFhc5VbXHqXO45jX+uwJezb6hzmHHYmsgeoOJGOGFKjMStZloeQ5LUzKRrNGyTpNOli4DgzGTlWtUhAt7g5D1cXKO1FRxxFKH0OLfv/+DAuZE1DpctHf53+bEmiwiZBqxtiOTFEi+UIrbj7iAxMvFchNWs0SlTnR7rd3J7DxxX7SAOQjZ6/W7cflsqHOK/ruQCtuS8NK5ryanCKfHis/voisQnPHzIYhYCEIGd5ztx9PchMVaj81txe2bgw1vkwNvcxNCAs+X7QshiFgMhJhOPpxh+NYEwgATWvgf+Rf4NYKIj40g4mMjiPjY+A9hxbcR3xi0oQAAAABJRU5ErkJggolQTkcNChoKAAAADUlIRFIAAAAwAAAAMAgGAAAAVwL5hwAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAAAOcElEQVRoQ9WZd1eT6brG9xeRohQFRFoQRFESEkjoKbRQgiBFuiIoTVHBgoiCIDU0USkiVRCUIiiiWMcyTtl79sw5a86afdZZ63yC31nvG2dmL2PB8fzjH78VcpH15r6ecj/3c+dvwN++ZsyErw0z4WvDTPjaMBO+NsyEL+Xlmx8YmZqluWeAmuYuapq6xL9Hp+d5/f3feffzX4qZ8FcYm54n69AxdmflcvzkMS5faeHWdB8Ls4MsLQyJr/397VRVV5GcW0B2cSXjMwv/L2bMhM+htWcAfVoOHZ0NPFga5kJjDUmZ2fiodNh4yrFw9WOdq5QNnnJ8giJJysqm4eJZVpaGMXY2EJuWS8ulwS8yYiasheXVZ8Sk5jLQ387I9U40CSlYusqwcpdh4SoVsXL3F1/XucpEEwKm/8uwdJWiTUxhfKSbgX4jMWn5CM9893vWgpnwKWqbuykoKeHu/DXU8cmmYN3+DNzSTYa1RIGlZwBW3iqsvFRYeAZg4aHAaYcSC7e3hlxMCM+4Oz9IQUkx51t7PtuEmfAx9h8+TbuxgebWOmy3Kv4IWmDLrhAxOEuJnA07QrH1U2Mv1WAv02Dnp8baJxgLDzkWbsJMmGZknauf+BxhuRk7LtDSVk/hsbOfZcJM+BBC8IMDRkorylnn4oeFix9ydSzbgzQmE2LwCtb7BOEQEEPZxcNMPDfS//gMsZUJOCp02G9XYSORYb9VxgYPKdZupuf8vtRKjlXQ0naBouO1azZhJryP2qYuOrsaKTtabvpCESnW7v7ikrHykGMlBO8ViINcg3dUKpdn25j/rY7JX0+wuy0efepuIqI0BIQE4atQ4rFTgZ2nDEs3KZbu/lh5BGAlUXLwyBHa2i9Q19a7JhNmwrssrz6lqLyUNmO9mFWEDbjB4+2aF9e7HPttATjvVLErJIKUjESqao7QequWgZ/L6f1nMfrmaHbF78VRrsVmm4oNWxWmDe0uxdozkPVbldhtD8XGRyCczp5m9peVc//x80+aMBPeRZ++j7sLQ+JaFUbbNGJSbLf6szMgkAR9GOX7ommrSqTu2G5S89KILDxC7dRxGn/Ipf77bLSNWlSZxbiFG9jgGy5ubsutgdhuD8V2eziOUh2Hjh7BKyQOO18NTrJI5mcHiU0v+DIDrZcGaG+vJ0LINi5SNkj8sfGUsd0/gJOFkcx37mXlag4tlQY0MVpcg6JQpB1AnlFM+XA+la9SOPYyCVVtCMqsEmTJBdjLo9kk02KzU429n05kkyyK3NIy3FR67HfpRBMxaXkMDBhpvzz0URNmwr8Tm5bD1b52cenYSKR4SeWkxKl4OpTPf69UsdiVQX66jh3BETjItTiFJOIUrMdFm0TRcCYHn+opeByDrCYIV40BV+0enCNScAiMw0ERy5agOJyUcTgECK/xorZJFi0aEJbS5MRl4jL2/TUD4zPzGDsvoElIZr27FD+FnL5zu/mfb+r4dbmCusN6ZGERbJKGs02byMaAaDE47cl4znxbSPGzZLJXozEsqEma07H/fjLb8sLwjM9DEpmBq3oPWyJScA5PwTksGcegRNHERlk0zv46NviEEZOWQ1tHIxO37nzQhJnwO1mHjrOydF3ctEK2qCyI4n/fdPBopJCEBA2bZeE4yHU4qfQ4BcXjHLYbV106bpGpaDu0JC1qiJqJQH0jnNgZLb6VKranHMDbsB93XRreURl4RGfhGZuDtz4TN00qjoEmA7a+ajZ4h2DlqWR5aYSc4srPN5CcvY/6hjNizrd2l7LDP4D6CgOhmjBcArRsDk5gc6gBR1UcvjF70WWXslWbipdhH5L4VJSdoWgmI9BOaghvjiJ6Xwl7ik9RfLaN2p4Rzl4aRZlygJ0ZpXgbCvCIymRzcBIO/lH4qhPxCY7BUhLAufozxKVmf56BV9/9SFV1JUmZWViKqdMPG09/nHcq2SxXI41JJ6P8NCdbLtMxcpvuiQV6by4xMLtC4O58gjMOoUzfS8iVCIJ6wtEXl3L+6gSN16ap67tBWX0n6WXV6PPKicotJ7uilti8w2wOScLOT4ezTIOjbwgW7nKSMnOoqDrKtx8oxc0EAaGeFwq17SqteGgJM2DpIcPaS8kmRTT5x89zaWqJlpFZWkdm6Zy4w9SDF8ysvmLs3lPaRmZpn7iDrvgAmqL91PVPkV91gZKaZgpPXqClf5yxxVWmV54zs/qSmSdvaB+5haMyDrtdOqy9grD0CMDSzV+sbPv72j5YfpsJAs1dfdyZHcRGIsfBJ/DPQ8s7CAelnqjsci4OTtMybDJw/c4jxu89ZWL5mfj3xWszXOif4tyVCU53DROTV0Fl02WWnn/P6//4Fy9/+Y2Xv/yLu69+YvLhK6ZWX1N23ohLxB7sfCOwlARi4Sac8lJsPRViLC097y+7zQSBM40d3F8c/qNOERAqSWtvFQ6BenRZZVR3Xad5+DY9k0v0316h7/YKV2eWqe4aIuvoOVJLTpFWWo3hQCWVTb3MP37NNz/9Fy9+FoL/jZU3PzPx4CU3Hr5kcvUVhqIqPNTJ2GwPxcJNKPr8xVJF+G7h/nC2qetzDBhNBlz9xFLZ2sMfS3e5aQYCYvFPyBEDbRm+Tcf4Aq3DsxSdaqS4+iKnmy8xMLPE+NIjxu8+YuX131n59h+sfvdPnvz4nzz/6VcefvcL4/dfML7ykvEHLxm+9wy5IZ+NihistirFclyYcdPg+YkGapo6126gubuPO3OD2Iq3KhnrJXIs3P2x8QlmkyIG97AkznYP0zg4zbkr46QcOkVL/w3uv/pRXCYzD15w69ELbq5+w60nr5h/9oa7L3/gwbc/sfzqJ4YWn3J98Rmjd79hbPkbuieXcAyMxV6mE+8RwuXo90JRKGEWxSU0sHYDozfnGOhrY0dQ5NtRkGHtqWS9d5B4cm4ONnC06TJne0fJqbpISHIB3WNz3F59yeidR9y495ThO6uM33vM5MozpldfMPv0NXPP3tA395Arsw/om1tlcOEJvdP3OdrYi5MqHvud4Vh7KtjoHSiufcGAb1CkmFDGbs6t3YCQRk/UnDSlUXdTqSxsLFvfCPGwcdWkkVt5gaq2AfaUniNsTyE943NcnlpkaO4BV4SUeus+Q3MPGVl8xMTyU6YePOfS9D26pu7SM32P3lsrImd6RkkvPyOeKw7SCHHt/3m7k5KclU3l6eOfl0YFDJm51DfUiAYsPRRYe6mw3anBKciARJ9Lwv5jHL7QS2zBCSIzS2ganBINtA/fpnNsjks3Frly8y4Dt1YYml8VU62QdtvGFjBO3KFzconqnlGOtQ2QsP8wktAY7HxU4n77w4CrlLqGsyTuzXlv8B81ILRJlheuY+WhwEoSiKu/hqD4dJxDduOVcABtZin7TrWgza4gIrVIDL5OOKz6p2genKZNMDK+QO/kknguNAzcFNNr8/XbopETxiEON12lqmMIZXw6qWnxxMVGsNHLtO82eQeICWTmZt9fKyWEfdDafgHd7nSst6oIS0wl82AxzqHJbE0oIDyzhOTSGoL3FJNy6CS1vaOc6b4ulgh1V94auTZD48BNzl0e5/zVG9QLZ8PVG2LgJfW9lDVc5oRxEEdFNJJANfVlejTqYKzcpGLiEMr4NmMDEx84xD5qQEAop8dGeljvpcLOV42Df6w4AxJ9PtLEfJIOVSPT53CgupnK1j5OtA9wquMaZ7qHqe0do/byGNXd18X3Z3pGqGi5yoHaDkrqL1He2EtqaTW7otNxUugIighlpiWNpNgQ1os3Pj9Gh7uIS8/9YPCfNNDU3cfgYCeRKZnY+mpEAy6hybjrMpGoUzEUncJXl0ZZfRfHmq6IHG/508hJ46D4vqSum4Pnu8itaiQm9zB++iwcFDE4B8XjrtSRmqTmwdUcbjUnI9lpaogJo39tsAPhUvVuXGs2IBCdmsPy4ghO/sJNKgaPUAMSbTpbQpPEEkEel82hWiPHmk0GKi5eobSum6IaI4U17aSWVBOefpCt6mQcVQlsDjGwWRmLs1xLuE5Nc4WeHycLWTCmoQwKFOsuIYXeW7iGPj3vo8GvycDdB08oPlqBsbsZe78onOTROAcZcAlPJmzPAcJTC9l/upmis0b2nWwht1IY5SMEJubhEpyAc3CCeFPbFBCLnVTDxl3heAeEkr1HzXB9MgPnkinOCMfLTyEGL2QfoYFQVF6G0FB4N553MRPeh9BhvtTbyuETVdjuUIuXji2hyagMeaQUn2L3wVNoMorZFZ2BY6Ae5xADjsp4sXLdKNVgsz0ESaAWF79g4mLDOVUYRXlepDji26QKnHyEQ8sUfFF5CV1djZxr6f5k8AJmwofYV36Sketdogn7HWo2+cfgFBCLJDQJxwBT0E6Bcdj7adm4MwK7HSHYbVOyyUeJIiQUgz6M7BQN4RHBOG3zFxtcQpoUcr2Y912kYnuxqeUcB46cXlPwAmbCx8gvP0lPTxPGriYc/DTY7dKyURqJuyoGux1hbPINE+8MQt9ni28AOxRK/FWBeMsCxfy+QSITM4yNxF8MfLOvStywQr3T1l5HW/t5Cj4jeAEz4VMIVWHR4VKWF4fRpewVT2ihOSWc1pYecizdTV1qaw9TsOJlSFwefmJP9N9LdEFTJyRzb2GIwrJSzrW8v2T+GGbCWrj38AmxaXkMXetgfLQbbeKePzrUwsiaMLUgxSXi8jbwtwia0O0YG+7i2qARfVou99ewYd+HmfA5NHf3iwdNV3cjK0tD1DXUoDXsYZtSJzbB1m3ZxTqXXeLS8VFqSdqbRcPFGrHbIXSj49NzP5nnP4WZ8FcQyo7s4uMkZuZxqOIIvVfauD19lfuLQywvDnFndoCB/lZOnBF+YtonflboO737nL+CmfClCD/kDU/eRpidmoud1FzsQLggjU7NIpTp737+SzETvjbMhK8NM+Frw0z42jATvjb+D9HV5aiw1vqjAAAAAElFTkSuQmCC"))
$IconArg = @("/win32icon:""$IcoPath""")
$CscCandidates = @("$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe", "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe")
$CscPath = $CscCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
$BackupPath = Join-Path $AppDir "AstroPull_previous_version.exe"
if (Test-Path -LiteralPath $ExePath) {
    try { Copy-Item -LiteralPath $ExePath -Destination $BackupPath -Force -ErrorAction Stop; Remove-Item -LiteralPath $ExePath -Force -ErrorAction Stop }
    catch { Write-Host "AstroPull is still open. Close it, then run this file again." -ForegroundColor Yellow; Remove-Item -LiteralPath $CsPath -Force -ErrorAction SilentlyContinue; Pause; exit 1 }
}
& $CscPath /nologo /optimize+ /target:winexe /win32icon:"$IcoPath" /out:"$ExePath" /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.Security.dll /reference:System.Web.Extensions.dll /reference:System.Xml.dll "$CsPath"
if (-not (Test-Path -LiteralPath $ExePath)) { if (Test-Path -LiteralPath $BackupPath) { Copy-Item -LiteralPath $BackupPath -Destination $ExePath -Force }; Write-Host "The build failed. Your previous version was put back." -ForegroundColor Red; Pause; exit 1 }
Remove-Item -LiteralPath $CsPath -Force -ErrorAction SilentlyContinue
$WshShell = New-Object -ComObject WScript.Shell
$Desktops = @([Environment]::GetFolderPath("Desktop"), "$env:USERPROFILE\OneDrive\Desktop") | Select-Object -Unique
foreach ($D in $Desktops) { if (Test-Path -LiteralPath $D) { $Shortcut = $WshShell.CreateShortcut((Join-Path $D "AstroPull.lnk")); $Shortcut.TargetPath = $ExePath; $Shortcut.WorkingDirectory = $AppDir; $Shortcut.IconLocation = "$IcoPath,0"; $Shortcut.Save() } }
Start-Process -FilePath $ExePath -WorkingDirectory $AppDir



