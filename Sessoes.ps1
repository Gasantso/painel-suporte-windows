function Test-PanelAdmin {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        return ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } finally {$identity.Dispose()}
}

function Get-DesktopSessions {
    if (!('LocalPanelSessions' -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class LocalPanelSessions {
    [StructLayout(LayoutKind.Sequential)]
    public struct Session {
        public int Env,State,Id;
        public IntPtr Station,Host,User,Domain,Farm;
    }
    [DllImport("wtsapi32.dll",SetLastError=true)]
    static extern bool WTSEnumerateSessionsExW(IntPtr server,ref int level,int filter,out IntPtr data,out int count);
    [DllImport("wtsapi32.dll")]
    static extern bool WTSFreeMemoryExW(int type,IntPtr data,int count);
    public static List<string[]> Read() {
        int level=1,count;
        IntPtr data;
        if(!WTSEnumerateSessionsExW(IntPtr.Zero,ref level,0,out data,out count)) throw new InvalidOperationException();
        var rows=new List<string[]>();
        try {
            for(int i=0;i<count;i++){
                Session s=Marshal.PtrToStructure<Session>(IntPtr.Add(data,i*Marshal.SizeOf<Session>()));
                string user=Marshal.PtrToStringUni(s.User);
                if(s.Id>0 && (s.State==0||s.State==1||s.State==4) && !String.IsNullOrWhiteSpace(user))
                    rows.Add(new string[]{s.Id.ToString(),user,Marshal.PtrToStringUni(s.Domain),s.State.ToString()});
            }
        }finally{WTSFreeMemoryExW(2,data,count);}
        return rows;
    }
}
"@
    }
    foreach($s in [LocalPanelSessions]::Read()){
        [pscustomobject]@{Id=$s[0];User=$s[1];Domain=$s[2];State=$s[3]}
    }
}

function Find-SessionProfile ($Session) {
    if(!$Session.Domain -or $Session.Id -notmatch '^\d+$'){return}
    $users=[Microsoft.Win32.Registry]::Users
    foreach($sid in $users.GetSubKeyNames()){
        if($sid -notmatch '^S-1-(5-21|12-1)-\d+-\d+-\d+-\d+$'){continue}
        foreach($suffix in @("\$($Session.Id)",'')){
            $key=$null
            try {
                $key=$users.OpenSubKey("$sid\Volatile Environment$suffix",$false)
                if(!$key){continue}
                $user=$key.GetValue('USERNAME',$null,'DoNotExpandEnvironmentNames')
                if(!$user){continue}
                if($user -eq $Session.User -and $key.GetValue('USERDOMAIN',$null,'DoNotExpandEnvironmentNames') -eq $Session.Domain){$sid}
                break
            }catch{break}finally{if($key){$key.Dispose()}}
        }
    }
}

function Read-SessionApps ($Sid) {
    $users=[Microsoft.Win32.Registry]::Users
    $profile=$users.OpenSubKey($Sid,$false)
    if(!$profile){throw 'Perfil indisponível'}
    try {
        foreach($path in 'Software\Microsoft\Windows\CurrentVersion\Uninstall','Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall'){
            $root=$profile.OpenSubKey($path,$false)
            if(!$root){continue}
            try {
                foreach($name in $root.GetSubKeyNames()){
                    $app=$root.OpenSubKey($name,$false)
                    if(!$app){continue}
                    try {
                        $title=$app.GetValue('DisplayName',$null,'DoNotExpandEnvironmentNames')
                        if($title -isnot [string] -or !$title.Trim() -or $app.GetValue('SystemComponent') -eq 1){continue}
                        [pscustomobject]@{Nome=$title;Versao=[string]$app.GetValue('DisplayVersion',$null,'DoNotExpandEnvironmentNames');Editor=[string]$app.GetValue('Publisher',$null,'DoNotExpandEnvironmentNames')}
                    }finally{$app.Dispose()}
                }
            }finally{$root.Dispose()}
        }
    }finally{$profile.Dispose()}
}

function Get-OtherProfiles {
    if(!(Test-PanelAdmin)){throw 'Acesso restrito'}
    $self=[Security.Principal.WindowsIdentity]::GetCurrent()
    try {$own=$self.Name;$ownSid=$self.User.Value}finally{$self.Dispose()}
    $sessions=@(Get-DesktopSessions)
    $rows=@(foreach($session in $sessions){
        $account="$($session.Domain)\$($session.User)"
        if($account -eq $own){continue}
        $apps=@()
        $ok=$false
        try {
            $ids=@(Find-SessionProfile $session)
            if($ids.Count -eq 1){
                if($ids[0] -eq $ownSid){continue}
                $apps=@(Read-SessionApps $ids[0] | Sort-Object Nome,Versao,Editor -Unique)
                $ok=$true
            }
        }catch{$apps=@()}
        [pscustomobject]@{usuario=$session.User;sessao=$session.Id;estado=$(if($session.State -eq '4'){'Desconectada'}else{'Conectada'});disponivel=$ok;apps=$apps}
    })
    @{perfis=$rows}
}
