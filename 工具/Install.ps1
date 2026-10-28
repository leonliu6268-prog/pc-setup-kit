[CmdletBinding()]
param(
    [ValidateSet('All','Environment','Codex','Bandizip','Messaging','Browser','Claude','Office','GitHub','Verify','Plan','Extensions')][string]$Action='All',
    [switch]$MachineStage,
    [string]$RunId=([guid]::NewGuid().ToString('N')),
    [string]$ExpectedUserSid=([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$Root=Split-Path -Parent $PSScriptRoot
$Packages=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'packages.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$Groups=@{
 All=@('vcredist','git','bandizip','wechat','qq','chrome','office','codex','claude','github','claudecode')
 Environment=@('vcredist','git'); Codex=@('codex'); Bandizip=@('bandizip')
 Messaging=@('wechat','qq'); Browser=@('chrome'); Claude=@('vcredist','git','claude','claudecode')
 Office=@('office'); GitHub=@('git','github')
}
$Labels=@{vcredist='微软 VC++ 运行库';git='Git 开发环境';bandizip='Bandizip';wechat='微信';qq='QQ';chrome='谷歌浏览器';office='LibreOffice 免费办公套件';codex='Codex / ChatGPT 桌面版';claude='Claude 桌面版';github='GitHub Desktop';claudecode='Claude Code 命令行'}
$Destinations=@{vcredist='Windows 系统目录（运行库）';git='D:\Apps\Git';bandizip='D:\Apps\Bandizip';wechat='D:\Apps\WeChat';qq='厂家默认目录（静默安装未提供可靠的目录参数）';chrome='C:\Program Files\Google\Chrome；用户资料放 D:\UserData';office='D:\Apps\LibreOffice';codex='Windows 管理的应用目录（通常 C 盘）';claude='Windows 管理的应用目录（通常 C 盘）';github='当前用户的 LocalAppData（C 盘）';claudecode='当前用户的 .local\bin（官方原生安装）'}
function Get-Entry([string]$Key){ $entry=@($Packages | Where-Object key -eq $Key); if($entry.Count -ne 1){throw "安装清单缺失或重复：$Key"}; return $entry[0] }
function Get-Payload([string]$Key,[switch]$NoDownload){
    $e=Get-Entry $Key
    $p=Join-Path $Root $e.file
    $hash=if($e.sha256){$e.sha256}else{$e.expectedSha256}
    if(-not $hash -or $hash -notmatch '^[0-9a-fA-F]{64}$'){throw "缺少可信校验值：$Key"}
    if(-not(Test-Path -LiteralPath $p)){
        if($NoDownload){throw "安装包缺失：$p"}
        Write-Host "正在从官方来源补下载：$($Labels[$Key])"
        $temp=$p+'.partial'
        New-Item -ItemType Directory -Path (Split-Path -Parent $p) -Force | Out-Null
        & curl.exe --fail --location --retry 4 --retry-all-errors --connect-timeout 30 --output $temp $e.url
        if($LASTEXITCODE -ne 0){throw "下载失败：$Key，请检查网络后重新双击"}
        if((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash -ne $hash){throw "下载文件校验不符，已停止执行：$Key"}
        Move-Item -LiteralPath $temp -Destination $p -Force
    }
    if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $hash){throw "文件损坏或与准备时版本不符：$p；请勿运行"}
    return $p
}
function Get-Registered([string]$Key){
    if($Key -eq 'codex'){return (Get-AppxPackage -Name 'OpenAI.Codex' | Select-Object -First 1)}
    if($Key -eq 'claude'){return (Get-AppxPackage -Name 'Claude' | Select-Object -First 1)}
    $pattern=switch($Key){bandizip{'^Bandizip'};git{'^Git version'};wechat{'^微信$|^WeChat$|^Weixin$'};qq{'^QQ($| )|^腾讯QQ'};chrome{'^Google Chrome$'};office{'^LibreOffice'};github{'^GitHub Desktop$'};vcredist{'Microsoft Visual C\+\+.*(2022|2015-2022|v14).*\(x64\)'};default{$null}}
    if(-not $pattern){return $null}
    $paths=@('HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*')
    return (Get-ItemProperty -Path $paths -ErrorAction SilentlyContinue | Where-Object {$_.DisplayName -match $pattern} | Select-Object -First 1)
}
function Test-Installed([string]$Key){
    $r=Get-Registered $Key
    if($r){return $true}
    if($Key -eq 'claudecode'){return (Test-Path -LiteralPath (Join-Path $env:USERPROFILE '.local\bin\claude.exe'))}
    return $false
}
function Invoke-Installer([string]$File,[string]$Arguments,[int[]]$Allowed=@(0,3010)){
    $p=Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru
    if($p.ExitCode -notin $Allowed){throw "安装程序返回错误 $($p.ExitCode)；查看日志后可重试"}
    if($p.ExitCode -eq 3010){Write-Host '此项需要安装全部完成后重启。'}
}
function Install-One([string]$Key){
    $payload=Get-Payload $Key
    if(Test-Installed $Key){Write-Host "$($Labels[$Key]) 已安装，保留当前版本。";return '已有安装，已跳过'}
    switch($Key){
        vcredist {Invoke-Installer $payload '/install /quiet /norestart' @(0,3010,1638)}
        git {Invoke-Installer $payload '/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR="D:\Apps\Git" /o:PathOption=Cmd /o:DefaultBranchOption=main'}
        bandizip {Invoke-Installer $payload '/S /D:"D:\Apps\Bandizip"'}
        wechat {Invoke-Installer $payload '/S /D=D:\Apps\WeChat'}
        qq {Invoke-Installer $payload '/s'}
        chrome {Invoke-Installer 'msiexec.exe' ('/i "'+$payload+'" /qn /norestart /L*v "'+(Join-Path $LogDir 'Chrome-msi.log')+'"')}
        office {Invoke-Installer 'msiexec.exe' ('/i "'+$payload+'" /qn /norestart INSTALLLOCATION="D:\Apps\LibreOffice" UI_LANGS=zh_CN /L*v "'+(Join-Path $LogDir 'LibreOffice-msi.log')+'"')}
        codex {
            $license=Get-Payload 'codexlicense'
            Add-AppxProvisionedPackage -Online -PackagePath $payload -LicensePath $license -Regions all -ErrorAction Stop | Out-Null
            Add-AppxPackage -Path $payload -ErrorAction Stop
        }
        claude {Add-AppxPackage -Path $payload -ErrorAction Stop}
        github {Invoke-Installer $payload '--silent'}
        claudecode {
            $bash='D:\Apps\Git\bin\bash.exe'
            if(-not(Test-Path -LiteralPath $bash)){
                $bash=Join-Path $env:ProgramFiles 'Git\bin\bash.exe'
                if(-not(Test-Path -LiteralPath $bash)){throw '缺少 Git Bash，请先运行环境安装'}
            }
            [Environment]::SetEnvironmentVariable('CLAUDE_CODE_GIT_BASH_PATH',$bash,'User')
            $env:CLAUDE_CODE_GIT_BASH_PATH=$bash
            $env:PATH='D:\Apps\Git\cmd;'+$env:PATH
            $e=Get-Entry 'claudecode'
            & $payload install $e.version
            if($LASTEXITCODE -ne 0){throw "Claude Code 官方安装失败：$LASTEXITCODE"}
            $bin=Join-Path $env:USERPROFILE '.local\bin'
            $up=[Environment]::GetEnvironmentVariable('Path','User')
            if(($up -split ';') -notcontains $bin){[Environment]::SetEnvironmentVariable('Path',($up.TrimEnd(';')+';'+$bin),'User')}
            & (Join-Path $bin 'claude.exe') --version
            if($LASTEXITCODE -ne 0){throw 'Claude Code 版本检查失败'}
        }
    }
    for($i=0;$i -lt 10 -and -not(Test-Installed $Key);$i++){Start-Sleep -Seconds 3}
    if(-not(Test-Installed $Key)){throw '安装程序已结束，但尚未检测到安装登记；请查看日志，不能视为安装成功'}
    return '安装完成，已检测登记'
}
function Add-Link([string]$Name,[string]$Target,[string]$Arguments=''){
    $desktop=[Environment]::GetFolderPath('Desktop')
    $w=New-Object -ComObject WScript.Shell
    $l=$w.CreateShortcut((Join-Path $desktop ($Name+'.lnk')))
    $l.TargetPath=$Target;$l.Arguments=$Arguments;$l.WorkingDirectory='D:\Projects';$l.Save()
}
function Set-Browser{
    $chrome=Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'
    if(-not(Test-Path -LiteralPath $chrome)){throw '尚未检测到 Chrome，请先安装浏览器'}
    $profile='D:\UserData\Chrome-'+$env:USERNAME
    New-Item -ItemType Directory -Path $profile -Force | Out-Null
    $policy='HKCU:\Software\Policies\Google\Chrome'
    $backup=Join-Path $LogDir 'Chrome-policy-before.xml'
    if(-not(Test-Path $backup)){Get-ItemProperty -Path $policy -ErrorAction SilentlyContinue | Export-Clixml -LiteralPath $backup}
    New-Item -Path $policy -Force | Out-Null
    # Do not silently switch an existing Chrome profile away from the user's data.
    $existing=Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data\Local State'
    if(-not(Test-Path -LiteralPath $existing)){
        New-ItemProperty -Path $policy -Name UserDataDir -PropertyType String -Value $profile -Force | Out-Null
    } else {Write-Host '检测到已有 Chrome 资料，保留原位置；可在设置中手动迁移。'}
    $recommended=Join-Path $policy 'Recommended'
    New-Item -Path $recommended -Force | Out-Null
    New-ItemProperty -Path $recommended -Name DownloadDirectory -PropertyType String -Value 'D:\Downloads' -Force | Out-Null
    New-ItemProperty -Path $recommended -Name TranslateEnabled -PropertyType DWord -Value 1 -Force | Out-Null
    Add-Link 'Google Chrome' $chrome
    Add-Link 'Gmail 邮箱' $chrome '--app=https://mail.google.com/'
    Add-Link 'Chrome 翻译设置' $chrome 'chrome://settings/languages'
    Add-Link '安装沉浸式翻译' $chrome 'https://chromewebstore.google.com/detail/bpoadfkcbjbfhfodiogcnhhhpibjhbnh'
    return 'Chrome 资料和下载目录已配置；Gmail、翻译入口已放桌面。扩展需点添加确认权限。'
}
if($Action -eq 'Plan'){
    $plan=foreach($key in $Groups.All){$e=Get-Entry $key;[pscustomobject]@{软件=$Labels[$key];版本=$e.version;安装位置=$Destinations[$key];文件=$e.file}}
    $plan | Format-Table -Wrap | Out-Host
    exit 0
}
if($Action -eq 'Verify'){
    $bad=0
    foreach($e in $Packages){try{$null=Get-Payload $e.key -NoDownload;Write-Host "校验通过：$($e.file)"}catch{$bad++;Write-Host $_.Exception.Message -ForegroundColor Red}}
    if($bad){exit 1};exit 0
}
if($Action -eq 'Extensions'){
    $chrome=Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'
    if(-not(Test-Path -LiteralPath $chrome)){throw '请先运行浏览器分类里的 Chrome 安装入口。'}
    Start-Process -FilePath $chrome -ArgumentList 'https://chromewebstore.google.com/detail/bpoadfkcbjbfhfodiogcnhhhpibjhbnh'
    Write-Host '在扩展商店点“添加至 Chrome”，确认权限后完成。Chrome 自带整页翻译也可使用。'
    exit 0
}
if(-not(Test-Path -LiteralPath 'D:\')){throw '没有找到 D 盘。请按手册先建立 D 盘，再运行安装。脚本不会自行分区。'}
if(-not [Environment]::Is64BitOperatingSystem){throw '此套件适用于 AMD/Intel x64 新电脑，需要 64 位 Windows。'}
if((Get-Volume -DriveLetter D).FileSystem -ne 'NTFS'){throw 'D 盘需要是 NTFS 分区，请先检查磁盘安排。'}
if((Get-Volume -DriveLetter D).SizeRemaining -lt 5GB){throw 'D 盘剩余空间不足 5 GB，请清理后继续。'}
foreach($dir in @('D:\Apps','D:\Downloads','D:\Projects','D:\UserData','D:\Caches\InstallKit')){New-Item -ItemType Directory -Path $dir -Force | Out-Null}
$env:TEMP='D:\Caches\InstallKit';$env:TMP=$env:TEMP
$LogDir=Join-Path $Root ('日志\'+$RunId)
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$rows=New-Object 'System.Collections.Generic.List[object]'
$stage=if($MachineStage){'machine'}else{'main'}
Start-Transcript -LiteralPath (Join-Path $LogDir ($stage+'.log')) -Force | Out-Null
$MachineKeys=@('vcredist','git','bandizip','wechat','qq','chrome','office','codex','claude')
function Record([string]$Key,[scriptblock]$Work){
    Write-Host "`n正在处理：$($Labels[$Key])" -ForegroundColor Cyan
    try{$detail=(& $Work | Out-String).Trim();$rows.Add([pscustomobject]@{key=$Key;软件=$Labels[$Key];状态='完成';说明=$detail;计划目录=$Destinations[$Key]})}
    catch{$rows.Add([pscustomobject]@{key=$Key;软件=$Labels[$Key];状态='失败';说明=$_.Exception.Message;计划目录=$Destinations[$Key]});Write-Host $_.Exception.Message -ForegroundColor Red}
}
try{
    $keys=$Groups[$Action]
    if($MachineStage){
        if([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $ExpectedUserSid){throw '管理员确认使用了另一个 Windows 账号，已停止；请用新机当前管理员账号运行'}
        $admin=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if(-not $admin){throw '系统安装阶段需要管理员权限'}
        foreach($key in $keys){if($key -in $MachineKeys){Record $key {Install-One $key}}}
    } else {
        if(@($keys | Where-Object {$_ -in $MachineKeys}).Count){
            $script=Join-Path $PSScriptRoot 'Install.ps1'
            $childArguments='-NoProfile -ExecutionPolicy Bypass -File "'+$script+'" -Action '+$Action+' -MachineStage -RunId '+$RunId+' -ExpectedUserSid '+$ExpectedUserSid
            try{
                $p=Start-Process powershell.exe -ArgumentList $childArguments -Verb RunAs -Wait -PassThru
                $state=Join-Path $LogDir 'machine-results.json'
                if(-not(Test-Path -LiteralPath $state)){throw '系统阶段未完成，可能权限窗口被取消；请重新双击入口'}
                $machineRows=Get-Content -LiteralPath $state -Raw -Encoding UTF8 | ConvertFrom-Json
                foreach($row in $machineRows){$rows.Add($row)}
                foreach($key in $keys){if($key -in $MachineKeys -and -not($machineRows | Where-Object key -eq $key)){$rows.Add([pscustomobject]@{key=$key;软件=$Labels[$key];状态='失败';说明='系统阶段未返回此项结果，请查看 machine.log';计划目录=$Destinations[$key]})}}
            } catch {foreach($key in $keys){if($key -in $MachineKeys){$rows.Add([pscustomobject]@{key=$key;软件=$Labels[$key];状态='失败';说明=$_.Exception.Message;计划目录=$Destinations[$key]})}}}
        }
        foreach($key in $keys){if($key -notin $MachineKeys){Record $key {Install-One $key}}}
        if('chrome' -in $keys -and (Test-Installed 'chrome')){Record 'chrome' {Set-Browser}}
        if('codex' -in $keys -and (Get-AppxPackage -Name 'OpenAI.Codex')){Add-Link 'Codex - ChatGPT' (Join-Path $env:WINDIR 'explorer.exe') 'shell:AppsFolder\OpenAI.Codex_2p2nqsd0c76g0!App'}
        if('claude' -in $keys -and (Get-AppxPackage -Name 'Claude')){Add-Link 'Claude' (Join-Path $env:WINDIR 'explorer.exe') 'shell:AppsFolder\Claude_pzs8sxrjxfjjc!Claude'}
        if('claudecode' -in $keys -and (Test-Installed 'claudecode')){Add-Link 'Claude Code' (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') ('-NoExit -Command "Set-Location D:\Projects; & ''{0}''"' -f (Join-Path $env:USERPROFILE '.local\bin\claude.exe'))}
        foreach($item in @(@('Bandizip','D:\Apps\Bandizip\Bandizip.exe'),@('微信','D:\Apps\WeChat\Weixin.exe'),@('微信','D:\Apps\WeChat\WeChat.exe'),@('LibreOffice 办公','D:\Apps\LibreOffice\program\soffice.exe'))){if(Test-Path -LiteralPath $item[1]){Add-Link $item[0] $item[1]}}
    }
} finally{
    ConvertTo-Json -InputObject @($rows.ToArray()) -Depth 5 | Set-Content -LiteralPath (Join-Path $LogDir ($stage+'-results.json')) -Encoding UTF8
    if(-not $MachineStage){$rows | Export-Csv -LiteralPath (Join-Path $LogDir '安装结果.csv') -NoTypeInformation -Encoding UTF8;$rows | Format-Table 软件,状态,说明 -Wrap;Write-Host "`n结果保存在：$LogDir";Write-Host '完成后重启一次，再登录微信、QQ、Codex、Claude、GitHub。';Write-Host '微信/QQ 的聊天文件目录请在软件设置中改到 D:\UserData；账号登录需本人操作。'}
    Stop-Transcript | Out-Null
}
if(@($rows | Where-Object 状态 -eq '失败').Count){exit 1};exit 0
