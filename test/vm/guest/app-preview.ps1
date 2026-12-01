param([string]$State = "enterprise", [string]$Window = "main", [string]$Size = "normal")
$Out = "shot-$State-$Size.png"
$Log = "C:\rider-test\app-preview.out"
$ErrorActionPreference = "Stop"
"start $State" | Set-Content $Log
try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    Get-Process RemoteDesktopRider -ErrorAction SilentlyContinue | Stop-Process -Force
    $env:RIDER_PREVIEW = $State
    $start = @{ FilePath = "C:\rider\RemoteDesktopRider.exe"; PassThru = $true }
    if ($Window -eq "manage") { $start.ArgumentList = "--manage" }
    $app = Start-Process @start
    Start-Sleep -Seconds 6
    if ($Size -match "^[0-9]+$") {
        Add-Type -Namespace Rider -Name Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);'
        $app.Refresh()
        [Rider.Win]::SetWindowPos($app.MainWindowHandle, [IntPtr]::Zero, 40, 40, [int]$Size, 600, 0x0014) | Out-Null
        Start-Sleep -Seconds 2
    }
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $img = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    [System.Drawing.Graphics]::FromImage($img).CopyFromScreen(0, 0, 0, 0, $img.Size)
    $img.Save("C:\rider-test\$Out")
    Stop-Process -Id $app.Id -Force
    "done" | Add-Content $Log
} catch {
    "error: $_" | Add-Content $Log
}
