# 導入: 起動役を決まった場所へ置き、公式サイトから Geek Uninstaller を用意して、
# デスクトップに自動更新つきのアイコンを作る。もう一度実行しても壊れない。
param(
    [string]$InstallDir = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'geek-updater'),
    [string]$Desktop = [Environment]::GetFolderPath('Desktop'),
    [string]$Url = 'https://geekuninstaller.com/geek.zip',
    [switch]$InPlace   # コピーせず、このフォルダのまま使う
)

$ErrorActionPreference = 'Stop'
if ($InPlace) { $InstallDir = $PSScriptRoot }
$launcher = Join-Path $InstallDir 'geek-launcher.ps1'
$appDir = Join-Path $InstallDir 'app'
$exe = Join-Path $appDir 'geek.exe'
[void](New-Item -ItemType Directory -Force -Path $appDir)

if (-not $InPlace) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'geek-launcher.ps1') -Destination $launcher -Force
    # ZIP から出したファイルに付く「ネットから来た」印を、起動役の1ファイルだけ外す
    Unblock-File -LiteralPath $launcher
}

# デスクトップに geek.exe があれば、それを引き継ぐ
$desktopExe = Join-Path $Desktop 'geek.exe'
if ((Test-Path -LiteralPath $desktopExe) -and -not (Test-Path -LiteralPath $exe)) {
    Move-Item -LiteralPath $desktopExe -Destination $exe
    "移動しました: $desktopExe → $exe"
}

'公式サイトの最新版を確認しています…'
& $launcher -UpdateOnly -Url $Url

$linkPath = Join-Path $Desktop 'Geek Uninstaller.lnk'
$link = (New-Object -ComObject WScript.Shell).CreateShortcut($linkPath)
# conhost を挟むと、Windows Terminal が既定でも黒い画面が残らない
$link.TargetPath = Join-Path $env:SystemRoot 'System32\conhost.exe'
$link.Arguments = "powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File `"$launcher`""
$link.WorkingDirectory = $InstallDir
$link.IconLocation = "$exe,0"
$link.WindowStyle = 7
$link.Description = '更新を確認してから Geek Uninstaller を開く'
$link.Save()

"アイコンを作りました: $linkPath"
if (-not (Test-Path -LiteralPath $exe)) { 'geek.exe はまだ用意できていません。ネットにつないでから、作ったアイコンを開いてください。' }
