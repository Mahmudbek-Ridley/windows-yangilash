using System;
using System.Runtime.InteropServices;

namespace YangilashV6
{
    public static class Native
    {
        [DllImport("kernel32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool IsProcessorFeaturePresent(uint feature);

        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern uint GetFirmwareEnvironmentVariableW(string name, string guid, IntPtr buffer, uint size);

        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern IntPtr CreateFileW(string name, uint access, uint share, IntPtr sec, uint disposition, uint flags, IntPtr template);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool DeviceIoControl(IntPtr h, uint code, byte[] inBuf, int inSize, byte[] outBuf, int outSize, out int returned, IntPtr overlapped);

        [DllImport("kernel32.dll")]
        private static extern bool CloseHandle(IntPtr h);

        // -1: chaqiruv muvaffaqiyatli; aks holda Win32 xato kodi (1 = eski BIOS).
        public static int FirmwareKodi()
        {
            // Huquq yoqilmasa UEFI kompyuterda 1314 qaytib, rejim UNKNOWN bo'lib qolardi (Windows 7)
            MuhitHuquqi();
            uint r = GetFirmwareEnvironmentVariableW("", "{00000000-0000-0000-0000-000000000000}", IntPtr.Zero, 0);
            if (r != 0) { return -1; }
            return Marshal.GetLastWin32Error();
        }

        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        private struct TokenPriv { public int Soni; public long Luid; public int Atribut; }

        [DllImport("kernel32.dll")]
        private static extern IntPtr GetCurrentProcess();
        [DllImport("advapi32.dll", SetLastError = true)]
        private static extern bool OpenProcessToken(IntPtr p, uint access, out IntPtr token);
        [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        private static extern bool LookupPrivilegeValueW(string host, string name, out long luid);
        [DllImport("advapi32.dll", SetLastError = true)]
        private static extern bool AdjustTokenPrivileges(IntPtr token, bool all, ref TokenPriv p, int len, IntPtr prev, IntPtr ret);

        private static void MuhitHuquqi()
        {
            IntPtr token;
            if (!OpenProcessToken(GetCurrentProcess(), 0x28, out token)) { return; }
            TokenPriv p = new TokenPriv();
            p.Soni = 1; p.Atribut = 2;
            if (LookupPrivilegeValueW(null, "SeSystemEnvironmentPrivilege", out p.Luid))
            {
                AdjustTokenPrivileges(token, false, ref p, 0, IntPtr.Zero, IntPtr.Zero);
            }
            CloseHandle(token);
        }

        // Global UEFI o'zgaruvchisining birinchi bayti (>=0) yoki -(Win32 xato kodi). Faqat o'qiydi.
        public static int FirmwareBayt(string nom)
        {
            MuhitHuquqi();
            IntPtr b = Marshal.AllocHGlobal(16);
            try
            {
                uint n = GetFirmwareEnvironmentVariableW(nom, "{8be4df61-93ca-11d2-aa0d-00e098032b8c}", b, 16);
                if (n == 0) { int e = Marshal.GetLastWin32Error(); return e == 0 ? -1 : -e; }
                return Marshal.ReadByte(b);
            }
            finally { Marshal.FreeHGlobal(b); }
        }

        // Disk "seek penalty" so'rovi (Windows 7+). 1 = HDD, 0 = SSD, -1 = aniqlanmadi.
        public static int SeekPenalty(int disk)
        {
            IntPtr h = CreateFileW("\\\\.\\PhysicalDrive" + disk, 0, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
            if (h == new IntPtr(-1)) { return -1; }
            try
            {
                byte[] q = new byte[12];
                q[0] = 7; // StorageDeviceSeekPenaltyProperty
                byte[] o = new byte[12];
                int n;
                if (!DeviceIoControl(h, 0x002D1400, q, q.Length, o, o.Length, out n, IntPtr.Zero) || n < 9) { return -1; }
                return o[8] != 0 ? 1 : 0;
            }
            finally { CloseHandle(h); }
        }
    }
}
