param([Parameter(Mandatory=$true)][string]$Runtime, [Parameter(Mandatory=$true)][string]$Signed,[Parameter(Mandatory=$true)][string]$Output)
$ErrorActionPreference='Stop'
$dest=Join-Path $Output 'RuneGuide'
[void](New-Item -ItemType Directory -Force -Path $dest)
$node=Join-Path $Runtime 'node.exe'
if((Get-FileHash -LiteralPath $node).Hash -ne '86FC4785327DB5F5C7558DC6156C543B433C313E813A222E088086222AB4AFA6'){throw 'Expected official Node v24.22.3 for Windows x64'}
Copy-Item -LiteralPath $node -Destination $dest
Copy-Item -LiteralPath (Join-Path $Runtime 'LICENSE') -Destination (Join-Path $dest 'NODE-LICENSE.txt')
foreach($name in 'LICENSE','README.md','public.pem','install.cjs','engine.cjs','pack.cjs'){
 Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $dest
}
Copy-Item -LiteralPath $Signed -Destination (Join-Path $dest 'guide.signed.json')
$commands=@{'01-安装符文图鉴'='install';'02-卸载并还原'='restore'}
foreach($pair in $commands.GetEnumerator()){
 $arg=$pair.Value
 @"
@echo off
chcp 65001 >nul
"%~dp0node.exe" "%~dp0install.cjs" $arg %1
if errorlevel 1 echo Operation failed. See message above.
pause
"@|Set-Content (Join-Path $dest ($pair.Key+'.cmd')) -Encoding ASCII
}
$ver=(& $node -e "const x=require(process.argv[1]); console.log(x.verify(require('fs').readFileSync(process.argv[2])).version)" (Join-Path $PSScriptRoot 'install.cjs') $Signed)
if($LASTEXITCODE -ne 0){throw 'Invalid signature'}
$zip=Join-Path $Output "GEARSMITH-RuneGuide-v$ver-win-x64.zip"
Compress-Archive -LiteralPath $dest -DestinationPath $zip -CompressionLevel Optimal -Force
Get-FileHash -LiteralPath $zip
