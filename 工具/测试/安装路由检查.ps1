param([string]$Source=(Join-Path (Split-Path -Parent $PSScriptRoot) 'Install.ps1'))
$ErrorActionPreference='Stop'
$source=$Source
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count){throw ($errors | Out-String)}
$functions=$ast.FindAll({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst]},$false)
foreach($f in $functions){Invoke-Expression $f.Extent.Text}
$script:called=New-Object 'System.Collections.Generic.List[object]'
$script:installed=@{}
$script:current=''
$script:LogDir='D:\mock-logs'
$script:Labels=@{}
function Get-Payload([string]$Key){return ('X:\official\'+$Key+'.exe')}
function Test-Installed([string]$Key){return $script:installed.ContainsKey($Key)}
function Invoke-Installer([string]$File,[string]$Arguments,[int[]]$Allowed=@(0,3010)){
    $script:called.Add([pscustomobject]@{key=$script:current;file=$File;args=$Arguments})
    $script:installed[$script:current]=$true
}
function Add-AppxProvisionedPackage { param([switch]$Online,$PackagePath,$LicensePath,$Regions,$ErrorAction) }
function Add-AppxPackage{param($Path,$ErrorAction);$script:called.Add([pscustomobject]@{key=$script:current;file=$Path;args='MSIX'});$script:installed[$script:current]=$true}
foreach($key in @('vcredist','git','bandizip','wechat','qq','chrome','office','codex','claude','github')){
    $script:current=$key
    $null=Install-One $key
    if(-not($script:called | Where-Object key -eq $key)){throw "No installer call for $key"}
}
function Assert([bool]$Ok,[string]$Message){if(-not $Ok){throw $Message}}
$calls=@{};foreach($c in $called){$calls[$c.key]=$c}
Assert ($calls.git.args -like '*/DIR="D:\Apps\Git"*') 'Git destination missing'
Assert ($calls.bandizip.args -eq '/S /D:"D:\Apps\Bandizip"') 'Bandizip documented switch mismatch'
Assert ($calls.wechat.args -eq '/S /D=D:\Apps\WeChat') 'WeChat NSIS destination mismatch'
Assert ($calls.office.args -like '*INSTALLLOCATION="D:\Apps\LibreOffice"*') 'LibreOffice destination missing'
Assert ($calls.chrome.file -eq 'msiexec.exe' -and $calls.chrome.args -like '*/qn /norestart*') 'Chrome MSI mode mismatch'
Assert ($calls.qq.args -eq '/s') 'QQ switch mismatch'
Assert ($calls.github.args -eq '--silent') 'GitHub user installation switch mismatch'
$before=$called.Count;$script:current='git';$null=Install-One 'git'
Assert ($called.Count -eq $before) 'Existing package should be skipped'
Write-Host 'PASS: PowerShell 5.1 syntax; 10 mocked installer routes; D-drive destinations; repeat-install skip.'
