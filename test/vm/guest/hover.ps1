Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing @"
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public class HoverForm : Form {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    public const int Square = 240;
    bool lit;
    Rectangle box;
    public HoverForm(Rectangle screen) {
        FormBorderStyle = FormBorderStyle.None; TopMost = true; ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual; Bounds = screen; Text = "rdr-test-hover";
        BackColor = Color.FromArgb(40, 40, 40); DoubleBuffered = true;
        box = new Rectangle(screen.Width / 2 - Square / 2, screen.Height / 2 - Square / 2, Square, Square);
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        bool now = e.X < Width / 2;
        if (now != lit) { lit = now; Invalidate(box); }
    }
    protected override void OnPaint(PaintEventArgs e) {
        e.Graphics.FillRectangle(lit ? Brushes.White : Brushes.Black, box);
    }
}
"@
[HoverForm]::SetProcessDPIAware() | Out-Null
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
Set-Content C:\rider-test\hover.size "$($b.Width) $($b.Height)"
[System.Windows.Forms.Application]::Run((New-Object HoverForm $b))
