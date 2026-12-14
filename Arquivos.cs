using System;
using System.IO;
using System.Collections.Generic;
using Microsoft.Win32.SafeHandles;
using System.Runtime.InteropServices;
using System.Text;

public static class LocalFiles {
    public static System.Threading.Tasks.Task<long[]> StartProfile(string root) {
        return System.Threading.Tasks.Task.Run(() => Measure(root,true));
    }
    public static long[] Measure(string root, bool recursive) {
        long bytes=0, count=0, skipped=0;
        var dirs=new Stack<DirectoryInfo>();
        dirs.Push(new DirectoryInfo(root));
        while(dirs.Count>0) {
            var dir=dirs.Pop();
            try {
                if ((dir.Attributes & FileAttributes.ReparsePoint)!=0) {skipped++;continue;}
                foreach(var file in dir.EnumerateFileSystemInfos()) {
                    try {
                        if ((file.Attributes & FileAttributes.ReparsePoint)!=0) {skipped++;continue;}
                        if(file is DirectoryInfo) {if(recursive)dirs.Push((DirectoryInfo)file);}
                        else {bytes+=((FileInfo)file).Length;count++;}
                    } catch {skipped++;}
                }
            } catch {skipped++;}
        }
        return new long[]{count,bytes,skipped};
    }

    [StructLayout(LayoutKind.Sequential)]
    struct Info {
        public uint attrs;
        public System.Runtime.InteropServices.ComTypes.FILETIME created,access,write;
        public uint volume,high,low,links,indexHigh,indexLow;
    }
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]
    static extern SafeFileHandle CreateFile(string path,uint access,uint share,IntPtr security,uint mode,uint flags,IntPtr template);
    [DllImport("kernel32.dll")]
    static extern bool GetFileInformationByHandle(SafeFileHandle h,out Info info);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)]
    static extern uint GetFinalPathNameByHandle(SafeFileHandle h,StringBuilder name,uint size,uint flags);
    [DllImport("kernel32.dll")]
    static extern bool SetFileInformationByHandle(SafeFileHandle h,int type,ref int value,uint size);
    static long Time(System.Runtime.InteropServices.ComTypes.FILETIME f) {
        return ((long)f.dwHighDateTime<<32) | (uint)f.dwLowDateTime;
    }
    // Lock the exact file, check it again and mark only that handle for deletion.
    public static bool RemoveTemp(string root,string name,long size,long modified,long created) {
        if (!String.Equals(Path.GetFileName(name),name) || name.Contains(":") ||
            !String.Equals(Path.GetExtension(name),".tmp",StringComparison.OrdinalIgnoreCase)) return false;
        string path=Path.Combine(root,name);
        using(var h=CreateFile(path,0x10080,0,IntPtr.Zero,3,0x00200000,IntPtr.Zero)) {
            Info info;
            if (h.IsInvalid || !GetFileInformationByHandle(h,out info) || info.links!=1 ||
                (info.attrs & (uint)(FileAttributes.ReadOnly|FileAttributes.Hidden|FileAttributes.System|FileAttributes.Directory|FileAttributes.ReparsePoint|FileAttributes.Offline))!=0) return false;
            var resolved=new StringBuilder(32768);
            uint n=GetFinalPathNameByHandle(h,resolved,32768,0);
            if(n==0 || n>=32768 || !String.Equals(resolved.ToString(),@"\\?\"+path,StringComparison.OrdinalIgnoreCase))return false;
            long cutoff=DateTime.UtcNow.AddDays(-7).ToFileTimeUtc();
            if (Time(info.write)!=modified || Time(info.created)!=created || modified>=cutoff || created>=cutoff ||
                (((long)info.high<<32)|info.low)!=size) return false;
            int delete=1;
            return SetFileInformationByHandle(h,4,ref delete,4);
        }
    }
}

