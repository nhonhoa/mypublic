# ChultraView - dua may Windows cua CH vao VPN trung tam (SSH + VNC). Khong chua bi mat: may TU SINH khoa rieng.
# Ban public: https://github.com/nhonhoa/mypublic/tree/main/chultraview  (huong dan trong README.md o do)
#
# Mo PowerShell bang "Run as Administrator", dan:
#   [Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/win-install.ps1 | iex
#
# Script hoi TEN MAY. IP tu tinh tu khoa cua may (giong Pi), khong can go so.
# Tuy chon (dat truoc lenh):  $env:CHV_NEWKEY='1'  -> bo khoa cu, sinh khoa moi (IP doi, phai dang ky lai)
# May nhan SSH/VNC tu trung tam (10.10.0.1) VA tu cac MAY VAN HANH (10.10.255.0/24, SSH bang chung chi CA cua trung tam).
# Chay lai an toan: giu nguyen khoa (va IP). Cuoi cung in MA DANG KY de dan vao ChultraView.

# >>> hub: tu sinh bang `python -m vpn.hub export` - khong sua tay
$CHV_HUB_PUBLIC_KEY = 'jjif+h893nkg8YRwz2Txn+O2Yy2CM7nZ+6Iyk/GdmwE='
$CHV_ENDPOINT = 'chviet.ddns.net'
$CHV_PORT = '51820'
$CHV_HUB_IP = '10.10.0.1'
$CHV_HUB_SSH_PUBKEY = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ5RCD/9YbVhOtJNf0gzJnvq+2ngh/QyFS1lpDYBAbSS chultraview-hub'
$CHV_SSH_CA_PUBKEY = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDCV8/DzefxcU5nPPez7smj37CtluCYkj27s/SgxlwYF chultraview-ca'
# <<< hub

# Toan bo nam trong ham: chay qua `irm | iex` thi khong duoc dung `exit` (se dong cua so PowerShell).
function Install-ChvWindows {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $me = [Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not ([Security.Principal.WindowsPrincipal]$me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host "Hay mo PowerShell bang 'Run as Administrator' roi chay lai." -ForegroundColor Red; return
    }
    $Data  = 'C:\ProgramData\ChultraView'
    $Iface = 'chv'
    $Conf  = Join-Path $Data "$Iface.conf"
    $DevFile = Join-Path $Data 'device.json'
    $WgDir = 'C:\Program Files\WireGuard'
    $Wg    = Join-Path $WgDir 'wg.exe'
    $WgExe = Join-Path $WgDir 'wireguard.exe'
    $hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)

    # --- ten may + user SSH ---
    $saved = $null
    if (Test-Path $DevFile) { $saved = Get-Content $DevFile -Raw | ConvertFrom-Json }
    $defName = if ($saved) { $saved.name } else { $env:COMPUTERNAME }
    $name = $env:CHV_NAME
    if (-not $name) { $name = Read-Host "Ten may (vd: CH Quan 1 - may thu ngan) [Enter = $defName]" }
    if (-not $name) { $name = $defName }
    $name = ($name -replace '[\r\n]', '').Trim()
    if ($name.Length -gt 80) { $name = $name.Substring(0, 80) }
    $user = $env:USERNAME
    Write-Host "May: $name  |  user SSH: $user"

    Write-Host "[1/6] WireGuard..."
    if (-not (Test-Path $WgExe)) {
        if ($hasWinget) {
            winget install --id WireGuard.WireGuard -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
        }
        if (-not (Test-Path $WgExe)) {
            $arch = if ([Environment]::Is64BitOperatingSystem) { 'amd64' } else { 'x86' }
            $list = (Invoke-WebRequest -UseBasicParsing 'https://download.wireguard.com/windows-client/').Content
            $msi = ([regex]::Matches($list, "wireguard-$arch-[0-9.]+\.msi") | ForEach-Object Value | Sort-Object { [version]($_ -replace '^wireguard-[a-z0-9]+-|\.msi$', '') } | Select-Object -Last 1)
            if (-not $msi) { throw "Khong tim thay ban cai WireGuard" }
            $tmp = Join-Path $env:TEMP $msi
            Invoke-WebRequest -UseBasicParsing "https://download.wireguard.com/windows-client/$msi" -OutFile $tmp
            Start-Process msiexec.exe -Wait -ArgumentList "/i `"$tmp`" /qn DO_NOT_LAUNCH=1"
        }
        if (-not (Test-Path $WgExe)) { throw "Cai WireGuard that bai" }
    }

    Write-Host "[2/6] Khoa + cau hinh VPN..."
    New-Item -ItemType Directory -Force $Data | Out-Null
    icacls $Data /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" | Out-Null
    $priv = $null
    if ((Test-Path $Conf) -and $env:CHV_NEWKEY -ne '1') {
        $m = Select-String -Path $Conf -Pattern '^PrivateKey\s*=\s*(\S+)'
        if ($m) { $priv = $m.Matches[0].Groups[1].Value }
    }
    if (-not $priv) { $priv = (& $Wg genkey).Trim() }
    $pub = ($priv | & $Wg pubkey).Trim()
    # IP = ham bam cua khoa cong khai (server tinh GIONG HET: vpn/hub.py ip_from_pubkey)
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($pub))
    $ip = "10.10.$($h[0] % 254 + 1).$($h[1] % 254 + 1)"
    $newConf = @"
[Interface]
PrivateKey = $priv
Address = $ip/32

[Peer]
PublicKey = $CHV_HUB_PUBLIC_KEY
Endpoint = ${CHV_ENDPOINT}:$CHV_PORT
AllowedIPs = $CHV_HUB_IP/32, 10.10.255.0/24
PersistentKeepalive = 25
"@
    $old = if (Test-Path $Conf) { Get-Content $Conf -Raw } else { '' }
    $svc = "WireGuardTunnel`$$Iface"
    if ($old.Trim() -ne $newConf.Trim() -or -not (Get-Service $svc -ErrorAction SilentlyContinue)) {
        if (Get-Service $svc -ErrorAction SilentlyContinue) {
            & $WgExe /uninstalltunnelservice $Iface
            for ($i = 0; $i -lt 30 -and (Get-Service $svc -ErrorAction SilentlyContinue); $i++) { Start-Sleep 1 }
        }
        Set-Content -Path $Conf -Value $newConf -Encoding ascii
        & $WgExe /installtunnelservice $Conf
    }
    for ($i = 0; $i -lt 30 -and -not (Get-NetAdapter -Name $Iface -ErrorAction SilentlyContinue); $i++) { Start-Sleep 1 }
    if (-not (Get-NetAdapter -Name $Iface -ErrorAction SilentlyContinue)) { throw "VPN '$Iface' khong len sau 30s" }
    Write-Host "      VPN: $ip"

    # IP nha mang cua trung tam co the doi (DDNS): phan giai lai moi 5 phut
    $act = New-ScheduledTaskAction -Execute $Wg -Argument "set $Iface peer $CHV_HUB_PUBLIC_KEY endpoint ${CHV_ENDPOINT}:$CHV_PORT"
    $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) -RepetitionInterval (New-TimeSpan -Minutes 5)
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName 'ChultraView VPN re-resolve' -Action $act -Trigger $trg -Settings $set -User 'SYSTEM' -RunLevel Highest -Force | Out-Null

    Write-Host "[3/6] SSH server (OpenSSH, co the mat vai phut)..."
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
        try { Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' | Out-Null } catch { Write-Host "      Add-WindowsCapability loi: $($_.Exception.Message)" }
        if (-not (Get-Service sshd -ErrorAction SilentlyContinue) -and $hasWinget) {
            winget install --id Microsoft.OpenSSH.Preview -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
        }
    }
    if (Get-Service sshd -ErrorAction SilentlyContinue) {
        Set-Service sshd -StartupType Automatic
        New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
        New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -Value "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -PropertyType String -Force | Out-Null
        # Key cua trung tam: user admin dung administrators_authorized_keys, user thuong dung ~\.ssh\authorized_keys
        $sshDir = 'C:\ProgramData\ssh'
        New-Item -ItemType Directory -Force $sshDir | Out-Null
        $adminKeys = Join-Path $sshDir 'administrators_authorized_keys'
        $userKeys = Join-Path $env:USERPROFILE '.ssh\authorized_keys'
        New-Item -ItemType Directory -Force (Split-Path $userKeys) | Out-Null
        foreach ($f in $adminKeys, $userKeys) {
            $cur = if (Test-Path $f) { Get-Content $f -Raw } else { '' }
            if ($cur -notlike "*$CHV_HUB_SSH_PUBKEY*") { Add-Content -Path $f -Value $CHV_HUB_SSH_PUBKEY -Encoding ascii }
        }
        icacls $adminKeys /inheritance:r /grant:r "*S-1-5-32-544:F" "*S-1-5-18:F" | Out-Null
        # Tin CA SSH cua trung tam: may van hanh dang nhap bang chung chi ngan han do CA ky
        if ($CHV_SSH_CA_PUBKEY) {
            $caFile = Join-Path $sshDir 'chv_user_ca.pub'
            Set-Content -Path $caFile -Value $CHV_SSH_CA_PUBKEY -Encoding ascii
            icacls $caFile /inheritance:r /grant:r "*S-1-5-32-544:F" "*S-1-5-18:F" | Out-Null
            $cfg = Join-Path $sshDir 'sshd_config'
            if (-not (Test-Path $cfg)) {
                # sshd tu tao sshd_config o lan khoi dong dau tien
                Start-Service sshd; Start-Sleep 2; Stop-Service sshd -ErrorAction SilentlyContinue
            }
            if (Test-Path $cfg) {
                $lines = @(Get-Content $cfg)
                if (-not ($lines | Where-Object { $_ -match '^\s*TrustedUserCAKeys\s' })) {
                    # Phai dat TRUOC moi dong Match (sau Match thi chi ap dung cho khoi Match do)
                    $lines = @('TrustedUserCAKeys __PROGRAMDATA__/ssh/chv_user_ca.pub') + $lines
                    Set-Content -Path $cfg -Value $lines -Encoding ascii
                }
            } else {
                Write-Host "      [CANH BAO] Khong thay sshd_config - bo qua CA." -ForegroundColor Yellow
            }
        } else {
            Write-Host "      [CANH BAO] CHV_SSH_CA_PUBKEY rong - bo qua cau hinh CA (may van hanh chua SSH duoc)." -ForegroundColor Yellow
        }
        Restart-Service sshd
    } else {
        Write-Host "      [CANH BAO] Khong cai duoc OpenSSH Server - van dung duoc VNC." -ForegroundColor Yellow
    }

    Write-Host "[4/6] VNC server (TightVNC)..."
    $tvn = 'C:\Program Files\TightVNC\tvnserver.exe'
    if (-not (Test-Path $tvn)) {
        if ($hasWinget) {
            winget install --id GlavSoft.TightVNC -e --silent --accept-package-agreements --accept-source-agreements --override '/qn ADDLOCAL=Server' | Out-Null
        }
        if (-not (Test-Path $tvn)) {
            $page = (Invoke-WebRequest -UseBasicParsing 'https://www.tightvnc.com/download.php').Content
            $rel = [regex]::Match($page, '/download/[0-9.]+/tightvnc-[0-9.]+-gpl-setup-64bit\.msi').Value
            if (-not $rel) { throw "Khong tim thay ban cai TightVNC" }
            $tmp = Join-Path $env:TEMP 'tightvnc.msi'
            Invoke-WebRequest -UseBasicParsing "https://www.tightvnc.com$rel" -OutFile $tmp
            Start-Process msiexec.exe -Wait -ArgumentList "/i `"$tmp`" /qn ADDLOCAL=Server"
        }
        if (-not (Test-Path $tvn)) { throw "Cai TightVNC that bai" }
    }
    # Chi nhan ket noi tu trung tam (10.10.0.1) + may van hanh (10.10.255.x), khong web viewer. Khong dat mat khau VNC: chi trung tam toi duoc
    # cong nay qua VPN (IP access control cua TightVNC + firewall Windows ben duoi).
    $reg = 'HKLM:\SOFTWARE\TightVNC\Server'
    New-Item -Path $reg -Force | Out-Null
    foreach ($kv in @{ UseVncAuthentication = 0; AcceptRfbConnections = 1; RfbPort = 5900; AcceptHttpConnections = 0;
                       AllowLoopback = 0; LoopbackOnly = 0; RemoveWallpaper = 0 }.GetEnumerator()) {
        New-ItemProperty -Path $reg -Name $kv.Key -Value $kv.Value -PropertyType DWord -Force | Out-Null
    }
    New-ItemProperty -Path $reg -Name IpAccessControl -Value "$CHV_HUB_IP-${CHV_HUB_IP}:0,10.10.255.1-10.10.255.254:0,0.0.0.0-255.255.255.255:1" -PropertyType String -Force | Out-Null
    if (-not (Get-Service tvnserver -ErrorAction SilentlyContinue)) { & $tvn -install -silent; Start-Sleep 2 }
    Set-Service tvnserver -StartupType Automatic
    Restart-Service tvnserver

    Write-Host "[5/6] Firewall: SSH/VNC chi tu trung tam qua VPN..."
    # Go cac rule mo rong ma bo cai TightVNC / OpenSSH tu tao (cho phep moi noi)
    Get-NetFirewallApplicationFilter -ErrorAction SilentlyContinue | Where-Object { $_.Program -like '*tvnserver.exe' } |
        Get-NetFirewallRule -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue | Disable-NetFirewallRule
    Get-NetFirewallRule -DisplayName 'ChultraView*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName 'ChultraView: SSH+VNC tu trung tam + may van hanh' -Direction Inbound -Protocol TCP -LocalPort 22, 5900 `
        -RemoteAddress @($CHV_HUB_IP, '10.10.255.0/24') -InterfaceAlias $Iface -Action Allow -Profile Any | Out-Null

    Write-Host "[6/6] Luu thong tin..."
    @{ name = $name; user = $user; ip = $ip } | ConvertTo-Json | Set-Content -Path $DevFile -Encoding utf8
    $code = "chv1win:${pub}:${user}:$name"
    Set-Content -Path (Join-Path $Data 'code.txt') -Value $code -Encoding utf8

    Write-Host ""
    Write-Host "XONG: $name = $ip, user SSH: $user" -ForegroundColor Green
    Write-Host "================================================================"
    Write-Host " MA DANG KY - gui cho trung tam (dan vao ChultraView > Thiet bi VPN):"
    Write-Host ""
    Write-Host $code -ForegroundColor Cyan
    Write-Host ""
    Write-Host "================================================================"
    Write-Host "Ma cung luu o $Data\code.txt. VPN se len khi trung tam bam 'Mo'."
    try { Set-Clipboard -Value $code; Write-Host "(Da copy ma vao clipboard)" } catch {}
}

Install-ChvWindows
