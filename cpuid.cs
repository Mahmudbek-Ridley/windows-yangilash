using System;
using System.Runtime.InteropServices;

namespace YangilashV6
{
    // CPUID buyrug'ini bajaradi. Alohida fayl: antivirus bloklasa faqat CPU belgilari UNKNOWN bo'ladi.
    public static class Cpuid
    {
        [DllImport("kernel32.dll")]
        private static extern IntPtr VirtualAlloc(IntPtr a, UIntPtr size, uint type, uint protect);
        [DllImport("kernel32.dll")]
        private static extern bool VirtualProtect(IntPtr a, UIntPtr size, uint protect, out uint old);
        [DllImport("kernel32.dll")]
        private static extern bool VirtualFree(IntPtr a, UIntPtr size, uint type);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        private delegate void Chaqiruv(uint leaf, IntPtr natija);

        private static readonly byte[] X64 = { 0x53,0x49,0x89,0xD0,0x89,0xC8,0x31,0xC9,0x0F,0xA2,0x41,0x89,0x00,0x41,0x89,0x58,0x04,0x41,0x89,0x48,0x08,0x41,0x89,0x50,0x0C,0x5B,0xC3 };
        private static readonly byte[] X86 = { 0x53,0x57,0x8B,0x44,0x24,0x0C,0x8B,0x7C,0x24,0x10,0x31,0xC9,0x0F,0xA2,0x89,0x07,0x89,0x5F,0x04,0x89,0x4F,0x08,0x89,0x57,0x0C,0x5F,0x5B,0xC2,0x08,0x00 };

        // {EAX, EBX, ECX, EDX}; bajarib bo'lmasa null. Faqat x86/x64 uchun chaqiring.
        public static int[] Ol(uint leaf)
        {
            byte[] kod = IntPtr.Size == 8 ? X64 : X86;
            IntPtr m = VirtualAlloc(IntPtr.Zero, new UIntPtr(4096), 0x3000, 0x04);
            if (m == IntPtr.Zero) { return null; }
            IntPtr buf = Marshal.AllocHGlobal(16);
            try
            {
                Marshal.Copy(kod, 0, m, kod.Length);
                uint eski;
                if (!VirtualProtect(m, new UIntPtr(4096), 0x20, out eski)) { return null; }
                Chaqiruv f = (Chaqiruv)Marshal.GetDelegateForFunctionPointer(m, typeof(Chaqiruv));
                f(leaf, buf);
                int[] r = new int[4];
                Marshal.Copy(buf, r, 0, 4);
                return r;
            }
            finally
            {
                Marshal.FreeHGlobal(buf);
                VirtualFree(m, UIntPtr.Zero, 0x8000);
            }
        }
    }
}
