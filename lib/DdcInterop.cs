using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace DdcSwitch
{
    public sealed class MonitorEntry
    {
        public int Index { get; set; }
        public string DeviceName { get; set; }
        public string Description { get; set; }
        public int Left { get; set; }
        public int Top { get; set; }
        public int Right { get; set; }
        public int Bottom { get; set; }
        public int Width { get; set; }
        public int Height { get; set; }
        public int RefreshRate { get; set; }
        public IntPtr Handle { get; set; }
    }

    public sealed class VcpResult
    {
        public bool Ok { get; set; }
        public uint Type { get; set; }
        public uint Current { get; set; }
        public uint Maximum { get; set; }
        public int Error { get; set; }
    }

    public sealed class WriteResult
    {
        public bool Ok { get; set; }
        public int Error { get; set; }
    }

    public sealed class HotkeyBinding
    {
        public string Keys { get; set; }
        public string Action { get; set; }
        public int Monitor { get; set; }
        public uint[] Inputs { get; set; }
        public string Description { get; set; }
        public uint Modifiers { get; set; }
        public uint VirtualKey { get; set; }
    }

    public static class Ddc
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct RECT
        {
            public int left;
            public int top;
            public int right;
            public int bottom;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct MONITORINFOEX
        {
            public int cbSize;
            public RECT rcMonitor;
            public RECT rcWork;
            public uint dwFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string szDevice;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct PHYSICAL_MONITOR
        {
            public IntPtr hPhysicalMonitor;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string szPhysicalMonitorDescription;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct DEVMODE
        {
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string dmDeviceName;
            public short dmSpecVersion;
            public short dmDriverVersion;
            public short dmSize;
            public short dmDriverExtra;
            public int dmFields;
            public int dmPositionX;
            public int dmPositionY;
            public int dmDisplayOrientation;
            public int dmDisplayFixedOutput;
            public short dmColor;
            public short dmDuplex;
            public short dmYResolution;
            public short dmTTOption;
            public short dmCollate;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string dmFormName;
            public short dmLogPixels;
            public int dmBitsPerPel;
            public int dmPelsWidth;
            public int dmPelsHeight;
            public int dmDisplayFlags;
            public int dmDisplayFrequency;
            public int dmICMMethod;
            public int dmICMIntent;
            public int dmMediaType;
            public int dmDitherType;
            public int dmReserved1;
            public int dmReserved2;
            public int dmPanningWidth;
            public int dmPanningHeight;
        }

        private delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdc, IntPtr lprcMonitor, IntPtr dwData);

        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonitorEnumProc cb, IntPtr data);

        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFOEX info);

        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool EnumDisplaySettings(string deviceName, int modeNumber, ref DEVMODE devMode);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, out uint count);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, uint count, [Out] PHYSICAL_MONITOR[] monitors);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr hMonitor, byte code, out uint type, out uint current, out uint maximum);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool SetVCPFeature(IntPtr hMonitor, byte code, uint value);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetCapabilitiesStringLength(IntPtr hMonitor, out uint length);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool CapabilitiesRequestAndCapabilitiesReply(IntPtr hMonitor, byte[] buffer, uint length);

        private static MonitorEntry[] cache = new MonitorEntry[0];

        public static MonitorEntry[] Current()
        {
            return cache;
        }

        public static MonitorEntry[] Refresh()
        {
            var found = new List<MonitorEntry>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (hMonitor, hdc, lprc, data) =>
            {
                var info = new MONITORINFOEX();
                info.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
                if (!GetMonitorInfo(hMonitor, ref info)) return true;

                uint count = 0;
                if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out count) || count == 0) return true;
                var physical = new PHYSICAL_MONITOR[count];
                if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, physical)) return true;

                int width = 0;
                int height = 0;
                int refresh = 0;
                var mode = new DEVMODE();
                mode.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
                if (EnumDisplaySettings(info.szDevice, -1, ref mode))
                {
                    width = mode.dmPelsWidth;
                    height = mode.dmPelsHeight;
                    refresh = mode.dmDisplayFrequency;
                }

                for (int i = 0; i < physical.Length; i++)
                {
                    var entry = new MonitorEntry();
                    entry.Index = found.Count;
                    entry.DeviceName = info.szDevice;
                    entry.Description = physical[i].szPhysicalMonitorDescription;
                    entry.Left = info.rcMonitor.left;
                    entry.Top = info.rcMonitor.top;
                    entry.Right = info.rcMonitor.right;
                    entry.Bottom = info.rcMonitor.bottom;
                    entry.Width = width;
                    entry.Height = height;
                    entry.RefreshRate = refresh;
                    entry.Handle = physical[i].hPhysicalMonitor;
                    found.Add(entry);
                }
                return true;
            }, IntPtr.Zero);
            cache = found.ToArray();
            return cache;
        }

        public static VcpResult ReadVcp(int monitorIndex, byte code)
        {
            var result = new VcpResult();
            if (monitorIndex < 0 || monitorIndex >= cache.Length)
            {
                result.Error = 1168;
                return result;
            }
            uint type;
            uint current;
            uint maximum;
            result.Ok = GetVCPFeatureAndVCPFeatureReply(cache[monitorIndex].Handle, code, out type, out current, out maximum);
            result.Error = result.Ok ? 0 : Marshal.GetLastWin32Error();
            result.Type = type;
            result.Current = current;
            result.Maximum = maximum;
            return result;
        }

        public static WriteResult WriteVcp(int monitorIndex, byte code, uint value)
        {
            var result = new WriteResult();
            if (monitorIndex < 0 || monitorIndex >= cache.Length)
            {
                result.Error = 1168;
                return result;
            }
            result.Ok = SetVCPFeature(cache[monitorIndex].Handle, code, value);
            result.Error = result.Ok ? 0 : Marshal.GetLastWin32Error();
            return result;
        }

        public static string GetCapabilitiesString(int monitorIndex)
        {
            if (monitorIndex < 0 || monitorIndex >= cache.Length) return null;
            uint length = 0;
            if (!GetCapabilitiesStringLength(cache[monitorIndex].Handle, out length) || length == 0) return null;
            var buffer = new byte[length];
            if (!CapabilitiesRequestAndCapabilitiesReply(cache[monitorIndex].Handle, buffer, length)) return null;
            return Encoding.ASCII.GetString(buffer).TrimEnd('\0');
        }
    }

    public static class Hotkeys
    {
        private const uint MOD_ALT = 0x0001;
        private const uint MOD_CONTROL = 0x0002;
        private const uint MOD_SHIFT = 0x0004;
        private const uint MOD_WIN = 0x0008;
        public const uint MOD_NOREPEAT = 0x4000;

        public static bool TryParse(string text, out uint modifiers, out uint virtualKey, out string error)
        {
            modifiers = 0;
            virtualKey = 0;
            error = null;
            if (string.IsNullOrWhiteSpace(text))
            {
                error = "Hotkey is empty.";
                return false;
            }

            string[] parts = text.Split('+');
            if (parts.Length < 2)
            {
                error = "A hotkey needs at least one modifier (for example Ctrl+Alt+F9).";
                return false;
            }

            uint mods = 0;
            for (int i = 0; i < parts.Length - 1; i++)
            {
                string modifier = parts[i].Trim().ToLowerInvariant();
                if (modifier.Length == 0)
                {
                    error = "Empty modifier in hotkey.";
                    return false;
                }
                if (modifier == "ctrl" || modifier == "control") mods |= MOD_CONTROL;
                else if (modifier == "alt") mods |= MOD_ALT;
                else if (modifier == "shift") mods |= MOD_SHIFT;
                else if (modifier == "win" || modifier == "windows" || modifier == "super") mods |= MOD_WIN;
                else
                {
                    error = "Unknown modifier: " + parts[i].Trim();
                    return false;
                }
            }

            string keyName = parts[parts.Length - 1].Trim();
            string upper = keyName.ToUpperInvariant();
            uint vk = 0;
            if (keyName.Length == 1)
            {
                char ch = upper[0];
                if ((ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9')) vk = (uint)ch;
            }
            else if (upper.Length >= 2 && upper[0] == 'F')
            {
                int number;
                if (int.TryParse(upper.Substring(1), out number) && number >= 1 && number <= 24) vk = (uint)(0x70 + number - 1);
            }

            if (vk == 0)
            {
                switch (upper)
                {
                    case "SPACE": vk = 0x20; break;
                    case "TAB": vk = 0x09; break;
                    case "ENTER": vk = 0x0D; break;
                    case "BACKSPACE": vk = 0x08; break;
                    case "ESC":
                    case "ESCAPE": vk = 0x1B; break;
                    case "INSERT": vk = 0x2D; break;
                    case "DELETE": vk = 0x2E; break;
                    case "HOME": vk = 0x24; break;
                    case "END": vk = 0x23; break;
                    case "PAGEUP":
                    case "PRIOR": vk = 0x21; break;
                    case "PAGEDOWN":
                    case "NEXT": vk = 0x22; break;
                    case "UP": vk = 0x26; break;
                    case "DOWN": vk = 0x28; break;
                    case "LEFT": vk = 0x25; break;
                    case "RIGHT": vk = 0x27; break;
                    case "PRINTSCREEN": vk = 0x2C; break;
                    case "PAUSE": vk = 0x13; break;
                    case "VOLUMEMUTE": vk = 0xAD; break;
                    case "VOLUMEDOWN": vk = 0xAE; break;
                    case "VOLUMEUP": vk = 0xAF; break;
                    case "MEDIAPLAYPAUSE": vk = 0xB3; break;
                    case "MEDIASTOP": vk = 0xB2; break;
                    case "MEDIAPREVIOUSTRACK": vk = 0xB1; break;
                    case "MEDIANEXTTRACK": vk = 0xB0; break;
                }
            }

            if (vk == 0)
            {
                error = "Unknown key name: " + keyName;
                return false;
            }

            modifiers = mods | MOD_NOREPEAT;
            virtualKey = vk;
            return true;
        }
    }

    public static class HotkeyDaemon
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct POINT
        {
            public int x;
            public int y;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct MSG
        {
            public IntPtr hwnd;
            public uint message;
            public IntPtr wParam;
            public IntPtr lParam;
            public uint time;
            public POINT pt;
            public uint lPrivate;
        }

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern int GetMessage(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);

        [DllImport("kernel32.dll")]
        private static extern uint GetCurrentThreadId();

        private const int WM_HOTKEY = 0x0312;
        private static bool logging = false;
        private static string logFile = null;

        private static void Log(string message)
        {
            string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + " " + message;
            Console.WriteLine(line);
            if (!logging) return;
            try
            {
                File.AppendAllText(logFile, line + Environment.NewLine);
            }
            catch { }
        }

        private static string InputName(uint code)
        {
            if (code == 0x0F) return "DisplayPort 1";
            if (code == 0x10) return "DisplayPort 2";
            if (code == 0x11) return "HDMI 1";
            if (code == 0x12) return "HDMI 2";
            return "input";
        }

        public static int Run(HotkeyBinding[] bindings, string logPath)
        {
            if (bindings == null || bindings.Length == 0)
            {
                Console.Error.WriteLine("No hotkey bindings.");
                return 2;
            }
            logFile = logPath;
            logging = !string.IsNullOrWhiteSpace(logPath);
            Ddc.Refresh();
            for (int attempt = 0; attempt < 40 && Ddc.Current().Length == 0; attempt++)
            {
                System.Threading.Thread.Sleep(250);
                Ddc.Refresh();
            }
            Log("DAEMON START; bindings=" + bindings.Length + "; thread=" + GetCurrentThreadId() + "; monitors=" + Ddc.Current().Length);

            bool[] registered = new bool[bindings.Length];
            int registeredCount = 0;
            for (int i = 0; i < bindings.Length; i++)
            {
                HotkeyBinding binding = bindings[i];
                int id = i + 1;
                bool ok = RegisterHotKey(IntPtr.Zero, id, binding.Modifiers, binding.VirtualKey);
                registered[i] = ok;
                if (ok) registeredCount++;
                string summary = binding.Description;
                if (binding.Action == "switch")
                {
                    summary = "monitor " + binding.Monitor + " -> " + InputName(binding.Inputs[0]) + " (0x" + binding.Inputs[0].ToString("X2") + ")";
                }
                else if (binding.Action == "toggle")
                {
                    summary = "monitor " + binding.Monitor + " toggle " + InputName(binding.Inputs[0]) + " <-> " + InputName(binding.Inputs[1]);
                }
                Log("REGISTER " + binding.Keys + " ok=" + ok + (ok ? "" : " winerr=" + Marshal.GetLastWin32Error()) + " action=" + binding.Action + " " + summary);
            }

            if (registeredCount == 0)
            {
                Log("No hotkeys could be registered; exiting.");
                return 3;
            }

            var tracked = new Dictionary<int, uint>();
            foreach (HotkeyBinding binding in bindings)
            {
                if (binding.Monitor < 0 || tracked.ContainsKey(binding.Monitor)) continue;
                VcpResult reading = Ddc.ReadVcp(binding.Monitor, 0x60);
                if (reading.Ok) tracked[binding.Monitor] = reading.Current;
            }

            bool running = true;
            while (running)
            {
                MSG msg;
                int got = GetMessage(out msg, IntPtr.Zero, 0, 0);
                if (got <= 0) break;
                if (msg.message != WM_HOTKEY) continue;

                int hotkeyIndex = msg.wParam.ToInt32() - 1;
                if (hotkeyIndex < 0 || hotkeyIndex >= bindings.Length || !registered[hotkeyIndex]) continue;
                HotkeyBinding binding = bindings[hotkeyIndex];

                if (binding.Action == "quit")
                {
                    Log("HOTKEY " + binding.Keys + " -> QUIT");
                    running = false;
                    continue;
                }

                uint target = 0;
                if (binding.Action == "switch")
                {
                    target = binding.Inputs[0];
                }
                else if (binding.Action == "toggle")
                {
                    uint current;
                    if (!tracked.TryGetValue(binding.Monitor, out current)) current = 0;
                    if (current == binding.Inputs[0]) target = binding.Inputs[1];
                    else if (current == binding.Inputs[1]) target = binding.Inputs[0];
                    else target = binding.Inputs[0];
                }

                if (target == 0)
                {
                    Log("HOTKEY " + binding.Keys + " ignored: no target");
                    continue;
                }

                uint known;
                if (tracked.TryGetValue(binding.Monitor, out known) && known == target)
                {
                    Log("HOTKEY " + binding.Keys + " -> already " + InputName(target) + " (0x" + target.ToString("X2") + "), no change");
                    continue;
                }

                var stopwatch = System.Diagnostics.Stopwatch.StartNew();
                WriteResult result = Ddc.WriteVcp(binding.Monitor, 0x60, target);
                if (!result.Ok)
                {
                    int firstError = result.Error;
                    Ddc.Refresh();
                    if (Ddc.Current().Length > binding.Monitor)
                    {
                        result = Ddc.WriteVcp(binding.Monitor, 0x60, target);
                    }
                    if (result.Ok)
                    {
                        Log("Retried DDC write after re-enumerating monitors (first error " + firstError + ").");
                    }
                }
                stopwatch.Stop();
                if (result.Ok)
                {
                    tracked[binding.Monitor] = target;
                    Log("HOTKEY " + binding.Keys + " -> SWITCHED monitor " + binding.Monitor + " to " + InputName(target) + " (0x" + target.ToString("X2") + ") in " + stopwatch.ElapsedMilliseconds + " ms");
                }
                else
                {
                    Log("HOTKEY " + binding.Keys + " -> SWITCH FAILED winerr=" + result.Error + " after " + stopwatch.ElapsedMilliseconds + " ms");
                }
            }

            for (int i = 0; i < bindings.Length; i++)
            {
                if (registered[i]) UnregisterHotKey(IntPtr.Zero, i + 1);
            }
            Log("DAEMON STOP");
            return 0;
        }
    }
}
