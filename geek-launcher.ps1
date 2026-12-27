# Geek Uninstaller の起動役。
# 起動のたびに公式サイトの geek.zip が新しくなっていないか確認し、
# 新しければ入れ替えてから geek.exe を開く。geek.exe 本体は改造しない。
# 確認や更新に失敗したときは、いまの版をそのまま開く。
param(
    [string]$Url = 'https://geekuninstaller.com/geek.zip',
    [string]$BaseDir,
    [switch]$UpdateOnly   # 画面を出さず、更新だけして終わる（導入とテストで使う）
)

$ErrorActionPreference = 'Stop'
if (-not $BaseDir) { $BaseDir = $PSScriptRoot }

$PublisherOrg = 'O=CrystalBit Solutions'   # geek.exe の正規の署名者
$CheckTimeoutSec = 5
$DownloadTimeoutSec = 90

$AppDir = Join-Path $BaseDir 'app'
$OldDir = Join-Path $BaseDir 'old'
$Exe = Join-Path $AppDir 'geek.exe'
$StateFile = Join-Path $AppDir 'state.json'
$LogFile = Join-Path $AppDir 'update.log'
[void](New-Item -ItemType Directory -Force -Path $AppDir, $OldDir)

Add-Type -AssemblyName System.Net.Http, System.IO.Compression, System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$script:Form = $null
$script:Label = $null

function Write-Log([string]$Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $Message
    try { Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8 } catch {}
    if ($UpdateOnly) { Write-Output $Message }
}

function Show-Status([string]$Text) {
    if ($UpdateOnly) { return }
    if (-not $script:Form) {
        [Windows.Forms.Application]::EnableVisualStyles()
        $form = New-Object Windows.Forms.Form
        $form.Text = 'Geek Uninstaller'
        $form.ClientSize = New-Object Drawing.Size(340, 84)
        $form.FormBorderStyle = 'FixedDialog'
        $form.ControlBox = $false
        $form.StartPosition = 'CenterScreen'
        $form.TopMost = $true
        $label = New-Object Windows.Forms.Label
        $label.SetBounds(16, 14, 308, 24)
        $label.Font = New-Object Drawing.Font('Yu Gothic UI', 10)
        $bar = New-Object Windows.Forms.ProgressBar
        $bar.SetBounds(16, 46, 308, 16)
        $bar.Style = 'Marquee'
        $form.Controls.AddRange(@($label, $bar))
        $script:Form = $form
        $script:Label = $label
        $form.Show()
        $form.Activate()
    }
    $script:Label.Text = $Text
    [Windows.Forms.Application]::DoEvents()
}

function Wait-Task($Task, [int]$TimeoutSec) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while (-not $Task.IsCompleted) {
        if ($watch.Elapsed.TotalSeconds -gt $TimeoutSec) { throw "${TimeoutSec}秒待っても応答がありません" }
        if ($script:Form) { [Windows.Forms.Application]::DoEvents() }
        Start-Sleep -Milliseconds 30
    }
    if ($Task.IsFaulted) { throw $Task.Exception.GetBaseException() }
    if ($Task.IsCanceled) { throw '通信が中断されました' }
}

function Get-ExeVersion([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return [version]'0.0.0.0' }
    $v = (Get-Item -LiteralPath $Path).VersionInfo
    return New-Object version $v.FileMajorPart, $v.FileMinorPart, $v.FileBuildPart, $v.FilePrivatePart
}

function Update-Geek {
    $client = New-Object Net.Http.HttpClient
    $workDir = $null
    try {
        # 1. 中身は落とさず、配布ファイルの日時・サイズだけを見る
        $request = New-Object Net.Http.HttpRequestMessage ([Net.Http.HttpMethod]::Head), $Url
        $task = $client.SendAsync($request)
        Wait-Task $task $CheckTimeoutSec
        $response = $task.Result
        [void]$response.EnsureSuccessStatusCode()
        $stamp = '{0:o}|{1}|{2}' -f $response.Content.Headers.LastModified, $response.Content.Headers.ContentLength, $response.Headers.ETag

        $current = Get-ExeVersion $Exe
        if ((Test-Path -LiteralPath $Exe) -and (Test-Path -LiteralPath $StateFile)) {
            $state = $null
            try { $state = Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
            if ($state -and $state.stamp -eq $stamp) { Write-Log "最新です ($current)"; return }
        }

        # 2. 変わっていたら、使い捨てのフォルダへダウンロードする
        Show-Status '新しい版をダウンロードしています…'
        $task = $client.GetByteArrayAsync($Url)
        Wait-Task $task $DownloadTimeoutSec
        $workDir = Join-Path ([IO.Path]::GetTempPath()) ('geek-updater-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $workDir)
        $zipPath = Join-Path $workDir 'geek.zip'
        $newExe = Join-Path $workDir 'geek.exe'
        [IO.File]::WriteAllBytes($zipPath, $task.Result)
        $zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            $entry = $zip.Entries | Where-Object { $_.FullName -eq 'geek.exe' } | Select-Object -First 1
            if (-not $entry) { throw 'zip の中に geek.exe がありません' }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $newExe)
        } finally { $zip.Dispose() }

        # 3. 正規の署名があるものだけを使う（改ざん・すり替え対策）
        $sign = Get-AuthenticodeSignature -LiteralPath $newExe
        $signer = if ($sign.SignerCertificate) { $sign.SignerCertificate.Subject } else { 'なし' }
        if ($sign.Status -ne 'Valid' -or ($signer -split ',\s*') -notcontains $PublisherOrg) {
            throw "署名を確認できないので使いません (状態: $($sign.Status) / 署名者: $signer)"
        }

        # 4. 新しいときだけ入れ替える。前の版は old に1つ残す
        $latest = Get-ExeVersion $newExe
        if ($latest -gt $current) {
            Show-Status "$latest に更新しています…"
            $staged = Join-Path $AppDir 'geek.new.exe'
            Copy-Item -LiteralPath $newExe -Destination $staged -Force
            if (Test-Path -LiteralPath $Exe) {
                [IO.File]::Replace($staged, $Exe, (Join-Path $OldDir 'geek-previous.exe'))
            } else {
                [IO.File]::Move($staged, $Exe)
            }
            if ($current -eq [version]"0.0.0.0") { Write-Log "入れました ($latest)" } else { Write-Log "更新しました ($current → $latest)" }
        } else {
            Write-Log "最新です ($current)"
        }
        @{ stamp = $stamp; version = "$(Get-ExeVersion $Exe)" } | ConvertTo-Json | Set-Content -LiteralPath $StateFile -Encoding UTF8
    } finally {
        $client.Dispose()
        if ($workDir -and (Test-Path -LiteralPath $workDir)) { Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Show-Status 'アップデートを確認しています…'
try { Update-Geek } catch { Write-Log "更新できませんでした: $($_.Exception.Message)" }

if (-not $UpdateOnly) {
    if (Test-Path -LiteralPath $Exe) {
        Show-Status 'Geek Uninstaller を開いています…'
        # 管理者の確認画面で「いいえ」を押したときもここに来るので、静かに終わる
        try { Start-Process -FilePath $Exe } catch { Write-Log "起動しませんでした: $($_.Exception.Message)" }
    } else {
        $script:Form.Hide()
        [void][Windows.Forms.MessageBox]::Show("geek.exe を用意できませんでした。ネット接続を確認して、もう一度開いてください。`n`n記録: $LogFile", 'Geek Uninstaller')
    }
    $script:Form.Close()
}
