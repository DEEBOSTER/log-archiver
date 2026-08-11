# LogArchiver

A small Windows Forms GUI tool, written in PowerShell, for scheduled log archiving with **triple verification before deletion**. Built to remove a manual monthly chore from a Windows Server / Windows 7 environment where scripts had to run on PowerShell 2.0.

## Why

Log folders on legacy servers tend to grow unbounded and eventually cause disk-space issues, but manually zipping and deleting old logs every month is tedious and risky — one bad selection and you lose logs you actually needed. This tool automates the process while making accidental data loss very unlikely: **it will not touch the original files unless the resulting archive passes three separate checks.**

## Features

- Simple GUI — pick a source folder, an archive destination, and an age threshold in days
- Compresses matching files into a timestamped `.7z` archive using 7-Zip
- **Triple verification before any deletion:**
  1. Archive file exists and is non-zero size
  2. File count inside the archive matches the number of source files selected
  3. 7-Zip integrity test (`7z t`) passes on the resulting archive
- Detailed run log (on-screen and written to a temp log file) for auditing what was archived and when
- Compatible with **PowerShell 2.0**, so it runs on older Windows Server / Windows 7 boxes without any upgrades

## Requirements

- Windows PowerShell 2.0 or later
- [7-Zip](https://www.7-zip.org/) installed (default expected path: `C:\Program Files\7-Zip\7z.exe`; edit the `$7zPath` variable at the top of the script if yours is different)

## Usage

1. Download `LogArchiver.ps1`
2. Run it (you may need to allow script execution: `Set-ExecutionPolicy -Scope Process Bypass`)
3. In the GUI:
   - Select the source folder containing the logs
   - Select (or create) the destination folder for archives
   - Set the age threshold in days
   - Click **Archive Now**
4. Watch the log panel — if any verification step fails, the run stops and the original files are left untouched

For unattended/scheduled runs, wrap the core logic in a scheduled task calling `powershell.exe -File LogArchiver.ps1`, or call the `Invoke-Archive` function directly with parameters instead of using the GUI.

## Background

Originally built to automate monthly log archiving on a production Windows Server 2008 R2 / Windows 7 environment, where logs previously had to be zipped and cleared out by hand. The triple-verification step was added specifically to make sure a failed or partial archive could never result in data loss — the script only deletes what it has proven it successfully archived.

## License

MIT — use, adapt, and reuse freely.
