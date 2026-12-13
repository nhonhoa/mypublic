# ChultraView - dua may VAN HANH (PC Windows cua nguoi quan ly) vao VPN trung tam de SSH/VNC toi cac may CH.
# Khong chua bi mat: may TU SINH khoa VPN (rieng) va khoa SSH client (ssh-ed25519, khong passphrase).
# Ban public: https://github.com/nhonhoa/mypublic/tree/main/chultraview  (huong dan trong README.md o do)
#
# Mo PowerShell bang "Run as Administrator" (dung tai khoan Windows se dung ChultraView), dan:
#   [Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/op-install.ps1 | iex
#
# Script hoi TEN MAY. IP nam trong 10.10.255.0/24, tinh tu khoa cua may (khong can go so).
# Tuy chon (dat truoc lenh):  $env:CHV_NEWKEY='1'  -> bo khoa VPN cu, sinh khoa moi (IP doi, phai dang ky lai)
#                              $env:CHV_NAME='ten'   -> khong hoi ten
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
function Install-ChvOperator {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $me = [Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not ([Security.Principal.WindowsPrincipal]$me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host "Hay mo PowerShell bang 'Run as Administrator' roi chay lai." -ForegroundColor Red; return
    }
    $Data  = 'C:\ProgramData\ChultraView'
    $Iface = 'chv-op'
    $Conf  = Join-Path $Data "$Iface.conf"
    $DevFile = Join-Path $Data 'operator.json'
    $WgDir = 'C:\Program Files\WireGuard'
    $Wg    = Join-Path $WgDir 'wg.exe'
    $WgExe = Join-Path $WgDir 'wireguard.exe'
    $hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)

    # --- ten may ---
    $saved = $null
    if (Test-Path $DevFile) { $saved = Get-Content $DevFile -Raw | ConvertFrom-Json }
    $defName = if ($saved) { $saved.name } else { $env:COMPUTERNAME }
    $name = $env:CHV_NAME
    if (-not $name) { $name = Read-Host "Ten may van hanh (vd: PC quan ly Hai) [Enter = $defName]" }
    if (-not $name) { $name = $defName }
    $name = ($name -replace '[\r\n:]', '').Trim()
    if ($name.Length -gt 80) { $name = $name.Substring(0, 80) }
    Write-Host "May van hanh: $name"

    Write-Host "[1/5] WireGuard..."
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

    Write-Host "[2/5] Khoa + cau hinh VPN..."
    New-Item -ItemType Directory -Force $Data | Out-Null
    icacls $Data /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" | Out-Null
    $priv = $null
    if ((Test-Path $Conf) -and $env:CHV_NEWKEY -ne '1') {
        $m = Select-String -Path $Conf -Pattern '^PrivateKey\s*=\s*(\S+)'
        if ($m) { $priv = $m.Matches[0].Groups[1].Value }
    }
    if (-not $priv) { $priv = (& $Wg genkey).Trim() }
    $pub = ($priv | & $Wg pubkey).Trim()
    # IP = 10.10.255.x, x tu ham bam cua khoa cong khai (server tinh GIONG HET)
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::ASCII.GetBytes($pub))
    $ip = "10.10.255.$($h[0] % 254 + 1)"
    $newConf = @"
[Interface]
PrivateKey = $priv
Address = $ip/32

[Peer]
PublicKey = $CHV_HUB_PUBLIC_KEY
Endpoint = ${CHV_ENDPOINT}:$CHV_PORT
AllowedIPs = 10.10.0.0/16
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
    Register-ScheduledTask -TaskName 'ChultraView Operator VPN re-resolve' -Action $act -Trigger $trg -Settings $set -User 'SYSTEM' -RunLevel Highest -Force | Out-Null

    Write-Host "[3/5] Firewall: may CH khong duoc mo ket noi vao may van hanh..."
    # Ket noi do may van hanh mo ra (SSH/VNC) van chay vi firewall Windows co trang thai
    Get-NetFirewallRule -DisplayName 'ChultraView Op*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName 'ChultraView Op: chan ket noi vao tu VPN' -Direction Inbound -InterfaceAlias $Iface -Action Block -Profile Any | Out-Null

    Write-Host "[4/5] Khoa SSH client..."
    $sshDir = Join-Path $env:USERPROFILE '.ssh'
    $keyPath = Join-Path $sshDir 'id_ed25519'
    New-Item -ItemType Directory -Force $sshDir | Out-Null
    if (-not (Test-Path "$keyPath.pub")) {
        if (Test-Path $keyPath) { Remove-Item $keyPath -Force }   # co khoa rieng ma mat .pub: sinh lai
        if (-not (Get-Command ssh-keygen -ErrorAction SilentlyContinue)) { throw "Thieu ssh-keygen (OpenSSH Client). Bat: Settings > Optional features > OpenSSH Client" }
        # Windows OpenSSH: '""' moi la passphrase rong that su; ([string]::Empty) bi PowerShell bo mat va ra khoa CO passphrase
        # PS 5.1 can '""' de truyen chuoi rong cho exe; PS 7.3+ truyen '' dung nguyen ban
        $empty = if ($PSVersionTable.PSVersion -ge [version]'7.3') { '' } else { '""' }
        & ssh-keygen -t ed25519 -N $empty -f $keyPath -C 'chv-operator' -q
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path "$keyPath.pub")) { throw "ssh-keygen loi" }
    }
    $pubLine = (Get-Content "$keyPath.pub" -TotalCount 1).Trim()
    $parts = $pubLine -split '\s+'
    if ($parts.Count -lt 2 -or $parts[0] -ne 'ssh-ed25519') {
        throw "$keyPath.pub khong phai ssh-ed25519. Doi ten/xoa khoa cu roi chay lai."
    }
    $sshB64 = $parts[1]
    Write-Host "      Khoa SSH: $keyPath"

    # VNC viewer co thu nho man hinh vua cua so (-scale=auto); may CH (TightVNC server) khong doi do phan giai tu xa duoc
    $tvv = 'C:\Program Files\TightVNC\tvnviewer.exe'
    if (-not (Test-Path $tvv)) {
        try { winget install --id GlavSoft.TightVNC -e --silent --accept-package-agreements --accept-source-agreements --override '/qn ADDLOCAL=Viewer' | Out-Null } catch {}
    }
    if (Test-Path $tvv) { Write-Host "      VNC viewer: $tvv" }
    else { Write-Host "      [CANH BAO] Chua cai duoc TightVNC Viewer - tu cai (chi phan Viewer) de nut VNC thu nho vua cua so." -ForegroundColor Yellow }

    Write-Host "[5/5] Luu thong tin..."
    @{ name = $name; ip = $ip; ssh_key = $keyPath } | ConvertTo-Json | Set-Content -Path $DevFile -Encoding utf8
    $code = "chv1op:${pub}:${sshB64}:$name"
    Set-Content -Path (Join-Path $Data 'code.txt') -Value $code -Encoding utf8

    Write-Host ""
    Write-Host "XONG: $name = $ip" -ForegroundColor Green
    Write-Host "================================================================"
    Write-Host " MA DANG KY - gui cho quan tri trung tam (dan vao ChultraView > Thiet bi VPN):"
    Write-Host ""
    Write-Host $code -ForegroundColor Cyan
    Write-Host ""
    Write-Host "================================================================"
    Write-Host "Ma cung luu o $Data\code.txt."
    try { Set-Clipboard -Value $code; Write-Host "(Da copy ma vao clipboard)" } catch {}
    Write-Host "VPN chi hoat dong sau khi quan tri trung tam dan ma tren vao ChultraView > Thiet bi VPN."
    Write-Host "De dung nut SSH/VNC trong ChultraView: cai ChultraView helper (uv_helper) tren may nay; VNC can co VNC viewer."
}

Install-ChvOperator
