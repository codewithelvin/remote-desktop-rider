param([string]$Exe = "C:\rider\RemoteDesktopRider.exe")
$Log = "C:\rider-test\link-click.out"
"start $Exe" | Set-Content $Log
try {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
    Get-Process RemoteDesktopRider -ErrorAction SilentlyContinue | Stop-Process -Force
    Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force
    $env:RIDER_PREVIEW = "update-available"
    $env:RIDER_LANG = "en"
    $app = Start-Process -FilePath $Exe -PassThru
    Start-Sleep -Seconds 6
    $app.Refresh()
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($app.MainWindowHandle)
    $byName = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), "What's new"
    $link = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $byName)
    if (-not $link) { "no link found" | Add-Content $Log; throw "no link" }
    $link.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $end = (Get-Date).AddSeconds(15)
    $opened = $null
    while (-not $opened -and (Get-Date) -lt $end) {
        Start-Sleep -Milliseconds 500
        $opened = Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match "example\.com" } | Select-Object -First 1
    }
    if ($opened) { "opened $($opened.Name)" | Add-Content $Log } else { "nothing opened" | Add-Content $Log }
    Stop-Process -Id $app.Id -Force
    Get-Process msedge -ErrorAction SilentlyContinue | Stop-Process -Force
} catch {
    "error: $_" | Add-Content $Log
}
"done" | Add-Content $Log
