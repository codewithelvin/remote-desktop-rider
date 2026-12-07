param(
    [Parameter(Mandatory)][string]$Server,
    [Parameter(Mandatory)][string]$Fingerprint,
    [string]$Client = "",
    [int]$Trials = 30,
    [int]$BudgetMs = 100,
    [int]$SettleMs = 400,
    [switch]$SkipUpdate
)
. "$PSScriptRoot\..\local-session\lib.ps1"
if (-not $Client) { $Client = Join-Path $repo "target\release\rider-client.exe" }
$guest = Join-Path $PSScriptRoot "guest"
. "$PSScriptRoot\vmlib.ps1"
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Threading;
public static class Hover {
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr hwnd, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
    const uint ClientOnlyFullContent = 3;
    const uint MouseMove = 0x0200;
    const int Lit = 200, Dark = 60;
    public static double GrabMs;
    public static List<double> Run(IntPtr viewer, int hw, int hh, int trials, int timeoutMs, int settleMs) {
        RECT r; GetClientRect(viewer, out r);
        double s = Math.Min((double)r.R / hw, (double)r.B / hh);
        double ox = (r.R - hw * s) / 2, oy = (r.B - hh * s) / 2;
        Func<int, int, Point> map = (x, y) => new Point((int)(ox + x * s), (int)(oy + y * s));
        Point probe = map(hw / 2, hh / 2), left = map(hw / 4, hh / 2), right = map(hw * 3 / 4, hh / 2);
        var bmp = new Bitmap(r.R, r.B, PixelFormat.Format32bppRgb);
        var g = Graphics.FromImage(bmp);
        var grab = new Stopwatch();
        int grabs = 0;
        Func<int> red = () => {
            grab.Start();
            IntPtr dc = g.GetHdc(); PrintWindow(viewer, dc, ClientOnlyFullContent); g.ReleaseHdc(dc);
            grab.Stop(); grabs++;
            return bmp.GetPixel(probe.X, probe.Y).R;
        };
        var results = new List<double>();
        var clock = new Stopwatch();
        for (int i = 0; i <= trials; i++) {
            bool toLeft = i % 2 == 1;
            Point p = toLeft ? left : right;
            clock.Restart();
            PostMessage(viewer, MouseMove, IntPtr.Zero, new IntPtr((p.Y << 16) | (p.X & 0xFFFF)));
            bool seen = false;
            while (clock.ElapsedMilliseconds < timeoutMs) {
                int v = red();
                if (toLeft ? v > Lit : v < Dark) { seen = true; break; }
            }
            double ms = clock.Elapsed.TotalMilliseconds;
            if (i > 0) results.Add(seen ? ms : double.PositiveInfinity);
            Thread.Sleep(settleMs);
        }
        GrabMs = grab.Elapsed.TotalMilliseconds / Math.Max(1, grabs);
        g.Dispose(); bmp.Dispose();
        return results;
    }
}
"@

function Wait-File([string]$file, [string]$pattern, [int]$seconds = 60) {
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        $hit = Get-Content (Join-Path $guest $file) -ErrorAction SilentlyContinue | Where-Object { $_ -match $pattern } | Select-Object -Last 1
        if ($hit) { return $hit }
        Start-Sleep -Milliseconds 500
    }
    throw "timed out waiting for '$pattern' in $file"
}

if (-not $SkipUpdate) { Guest "update-host.ps1" 300 | Out-Null }
Remove-Item (Join-Path $guest "support.out") -ErrorAction SilentlyContinue
Set-Content (Join-Path $guest "support.args") "$Server $Fingerprint"
Guest "start-latency.ps1" | Out-Null
$code = ((Wait-File "support.out" '"code":"[A-Z0-9]{3}-[A-Z0-9]{3}"') | ConvertFrom-Json).code
$size = (Wait-File "hover.size" '^\d+ \d+$').Split(" ") | ForEach-Object { [int]$_ }
$env1 = New-Object 'System.Collections.Generic.Dictionary[string,string]'
$env1["RIDER_LANG"] = "en"
$viewer = New-Object Rdr+Proc $Client, "quick $code", $env1
try {
    Wait-File "support.out" '"support_request"' | Out-Null
    [IO.File]::AppendAllText((Join-Path $guest "support.cmd"), "y`r`n")
    Wait-File "support.out" '"support_started"' | Out-Null
    $end = (Get-Date).AddSeconds(20)
    do { Start-Sleep -Milliseconds 300; $win = [Rdr]::WindowOf($viewer.P.Id) } while ($win -eq [IntPtr]::Zero -and (Get-Date) -lt $end)
    if ($win -eq [IntPtr]::Zero) { throw "no viewer window: $($viewer.All())" }
    $c = [Rdr]::PlaceClient($win, 40, 40, $size[0] / 2, $size[1] / 2)
    Start-Sleep 6
    $ms = [Hover]::Run($win, $size[0], $size[1], $Trials, 2000, $SettleMs)
} finally {
    $viewer.Stop()
    Guest "stop-tests.ps1" | Out-Null
}
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture
Write-Host ("  each move, ms: " + (($ms | ForEach-Object { if ([double]::IsInfinity($_)) { "never" } else { [math]::Round($_) } }) -join " "))
$sorted = @($ms | Sort-Object)
$median = $sorted[[int][math]::Floor(($sorted.Count - 1) / 2)]
$p95 = $sorted[[int][math]::Ceiling($sorted.Count * 0.95) - 1]
$lost = @($sorted | Where-Object { [double]::IsInfinity($_) }).Count
$route = ($viewer.All() -split "`n" | Where-Object { $_ -match "direct|relay" } | Select-Object -First 1)
Write-Host ("  input to picture over {0} moves: median {1:N0} ms, p95 {2:N0} ms, never seen {3}" -f $ms.Count, $median, $p95, $lost)
Write-Host ("  window grab takes {0:N1} ms per look (measurement step); viewer {1}x{2}; {3}" -f [Hover]::GrabMs, $c[2], $c[3], $route)
$ok = $lost -eq 0 -and $median -lt $BudgetMs
if ($ok) { Write-Host "PASS: median under $BudgetMs ms"; exit 0 }
Write-Host "FAIL: median $([math]::Round($median)) ms, budget $BudgetMs ms, $lost moves never shown"
exit 1
