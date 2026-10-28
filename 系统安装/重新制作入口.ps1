$ErrorActionPreference='Stop'
$tool=Join-Path $PSScriptRoot 'MediaCreationTool.exe'
$record=Get-Content -LiteralPath (Join-Path $PSScriptRoot '微软制盘工具校验.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if((Get-FileHash -LiteralPath $tool).Hash -ne $record.SHA256){throw '微软工具文件校验失败，停止运行。'}
if((Get-AuthenticodeSignature -LiteralPath $tool).Status -ne 'Valid'){throw '微软工具签名无效，停止运行。'}
Write-Host '请在微软界面选择空白 U 盘，仔细核对盘符；工具会删除所选 U 盘内容。'
Start-Process -FilePath $tool -Verb RunAs -Wait
