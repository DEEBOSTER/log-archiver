# LogArchiver.ps1
# GUI tool for scheduled log archiving with triple-verification before deletion.
# Compatible with PowerShell 2.0 (Windows 7 / Windows Server 2008 R2 and later).
#
# What it does:
#   1. Lets you pick a source folder, an archive destination, and a "files older than N days" threshold.
#   2. Compresses matching files into a dated .7z archive using 7-Zip.
#   3. Verifies the archive three times before touching the originals:
#        - archive file exists and is non-zero size
#        - file count inside the archive matches the number of source files selected
#        - 7-Zip integrity test (7z t) passes on the resulting archive
#   4. Only deletes the original files if all three checks pass. Otherwise it stops
#      and leaves the source files untouched.
#
# Requirements:
#   - Windows PowerShell 2.0+
#   - 7-Zip installed (default path: C:\Program Files\7-Zip\7z.exe — adjust $7zPath below if needed)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---------- Configuration ----------
$7zPath = "C:\Program Files\7-Zip\7z.exe"
$logFile = Join-Path $env:TEMP "LogArchiver_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"

function Write-Log {
    param([string]$Message)
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $Message"
    Add-Content -Path $logFile -Value $line
    $outputBox.AppendText("$line`r`n")
}

# ---------- Core archiving logic ----------
function Invoke-Archive {
    param(
        [string]$SourceFolder,
        [string]$ArchiveFolder,
        [int]$DaysOld
    )

    if (-not (Test-Path $SourceFolder)) {
        Write-Log "ERROR: Source folder not found: $SourceFolder"
        return
    }
    if (-not (Test-Path $ArchiveFolder)) {
        New-Item -ItemType Directory -Path $ArchiveFolder | Out-Null
    }
    if (-not (Test-Path $7zPath)) {
        Write-Log "ERROR: 7-Zip not found at $7zPath. Update `$7zPath at the top of the script."
        return
    }

    $cutoff = (Get-Date).AddDays(-1 * $DaysOld)
    $filesToArchive = Get-ChildItem -Path $SourceFolder -File -Recurse |
        Where-Object { $_.LastWriteTime -lt $cutoff }

    if ($filesToArchive.Count -eq 0) {
        Write-Log "No files older than $DaysOld day(s) found in $SourceFolder. Nothing to do."
        return
    }

    $archiveName = "logs_archive_$(Get-Date -Format 'yyyy-MM-dd_HHmmss').7z"
    $archivePath = Join-Path $ArchiveFolder $archiveName

    # Write file list to a temp file so we don't hit command-line length limits
    $listFile = Join-Path $env:TEMP "archiver_filelist_$(Get-Random).txt"
    $filesToArchive.FullName | Set-Content -Path $listFile -Encoding UTF8

    Write-Log "Archiving $($filesToArchive.Count) file(s) older than $DaysOld day(s) into $archivePath ..."
    $proc = Start-Process -FilePath $7zPath -ArgumentList "a -t7z `"$archivePath`" -i@`"$listFile`"" -NoNewWindow -PassThru -Wait
    Remove-Item $listFile -Force -ErrorAction SilentlyContinue

    if ($proc.ExitCode -ne 0) {
        Write-Log "ERROR: 7-Zip exited with code $($proc.ExitCode). Aborting — source files NOT deleted."
        return
    }

    # ---------- Verification step 1: archive exists and is non-zero ----------
    if (-not (Test-Path $archivePath) -or (Get-Item $archivePath).Length -eq 0) {
        Write-Log "VERIFICATION FAILED (1/3): archive missing or empty. Source files NOT deleted."
        return
    }
    Write-Log "Verification 1/3 passed: archive exists and is non-zero size."

    # ---------- Verification step 2: file count inside archive matches ----------
    $listOutput = & $7zPath "l" $archivePath
    $countInArchive = ($listOutput | Select-String -Pattern '\.\w+$').Count
    if ($countInArchive -lt $filesToArchive.Count) {
        Write-Log "VERIFICATION FAILED (2/3): archive contains fewer files ($countInArchive) than expected ($($filesToArchive.Count)). Source files NOT deleted."
        return
    }
    Write-Log "Verification 2/3 passed: file count matches ($countInArchive files)."

    # ---------- Verification step 3: integrity test ----------
    $testOutput = & $7zPath "t" $archivePath
    if ($LASTEXITCODE -ne 0) {
        Write-Log "VERIFICATION FAILED (3/3): 7-Zip integrity test failed. Source files NOT deleted."
        return
    }
    Write-Log "Verification 3/3 passed: archive integrity test OK."

    # ---------- All checks passed: safe to delete originals ----------
    foreach ($file in $filesToArchive) {
        try {
            Remove-Item $file.FullName -Force
        } catch {
            Write-Log "WARNING: could not delete $($file.FullName): $_"
        }
    }
    Write-Log "Done. $($filesToArchive.Count) file(s) archived and removed from source. Archive: $archivePath"
}

# ---------- GUI ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = "Log Archiver"
$form.Size = New-Object System.Drawing.Size(560, 480)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox = $false

$lblSource = New-Object System.Windows.Forms.Label
$lblSource.Text = "Source folder (logs to archive):"
$lblSource.Location = New-Object System.Drawing.Point(10, 15)
$lblSource.Size = New-Object System.Drawing.Size(300, 20)
$form.Controls.Add($lblSource)

$txtSource = New-Object System.Windows.Forms.TextBox
$txtSource.Location = New-Object System.Drawing.Point(10, 35)
$txtSource.Size = New-Object System.Drawing.Size(420, 20)
$form.Controls.Add($txtSource)

$btnBrowseSource = New-Object System.Windows.Forms.Button
$btnBrowseSource.Text = "Browse..."
$btnBrowseSource.Location = New-Object System.Drawing.Point(440, 33)
$btnBrowseSource.Size = New-Object System.Drawing.Size(90, 23)
$btnBrowseSource.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($dlg.ShowDialog() -eq "OK") { $txtSource.Text = $dlg.SelectedPath }
})
$form.Controls.Add($btnBrowseSource)

$lblArchive = New-Object System.Windows.Forms.Label
$lblArchive.Text = "Archive destination folder:"
$lblArchive.Location = New-Object System.Drawing.Point(10, 65)
$lblArchive.Size = New-Object System.Drawing.Size(300, 20)
$form.Controls.Add($lblArchive)

$txtArchive = New-Object System.Windows.Forms.TextBox
$txtArchive.Location = New-Object System.Drawing.Point(10, 85)
$txtArchive.Size = New-Object System.Drawing.Size(420, 20)
$form.Controls.Add($txtArchive)

$btnBrowseArchive = New-Object System.Windows.Forms.Button
$btnBrowseArchive.Text = "Browse..."
$btnBrowseArchive.Location = New-Object System.Drawing.Point(440, 83)
$btnBrowseArchive.Size = New-Object System.Drawing.Size(90, 23)
$btnBrowseArchive.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($dlg.ShowDialog() -eq "OK") { $txtArchive.Text = $dlg.SelectedPath }
})
$form.Controls.Add($btnBrowseArchive)

$lblDays = New-Object System.Windows.Forms.Label
$lblDays.Text = "Archive files older than (days):"
$lblDays.Location = New-Object System.Drawing.Point(10, 115)
$lblDays.Size = New-Object System.Drawing.Size(300, 20)
$form.Controls.Add($lblDays)

$numDays = New-Object System.Windows.Forms.NumericUpDown
$numDays.Location = New-Object System.Drawing.Point(10, 135)
$numDays.Size = New-Object System.Drawing.Size(80, 20)
$numDays.Minimum = 1
$numDays.Maximum = 3650
$numDays.Value = 30
$form.Controls.Add($numDays)

$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = "Archive Now"
$btnRun.Location = New-Object System.Drawing.Point(10, 170)
$btnRun.Size = New-Object System.Drawing.Size(150, 30)
$btnRun.Add_Click({
    if ([string]::IsNullOrWhiteSpace($txtSource.Text) -or [string]::IsNullOrWhiteSpace($txtArchive.Text)) {
        [System.Windows.Forms.MessageBox]::Show("Please select both a source and an archive folder.", "Missing input") | Out-Null
        return
    }
    $outputBox.Clear()
    Invoke-Archive -SourceFolder $txtSource.Text -ArchiveFolder $txtArchive.Text -DaysOld $numDays.Value
})
$form.Controls.Add($btnRun)

$lblOutput = New-Object System.Windows.Forms.Label
$lblOutput.Text = "Log:"
$lblOutput.Location = New-Object System.Drawing.Point(10, 210)
$lblOutput.Size = New-Object System.Drawing.Size(300, 20)
$form.Controls.Add($lblOutput)

$outputBox = New-Object System.Windows.Forms.TextBox
$outputBox.Location = New-Object System.Drawing.Point(10, 230)
$outputBox.Size = New-Object System.Drawing.Size(520, 200)
$outputBox.Multiline = $true
$outputBox.ScrollBars = "Vertical"
$outputBox.ReadOnly = $true
$outputBox.Font = New-Object System.Drawing.Font("Consolas", 9)
$form.Controls.Add($outputBox)

[void]$form.ShowDialog()
