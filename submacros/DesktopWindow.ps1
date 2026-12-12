$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$settings = Join-Path $root 'settings'
$url = [IO.File]::ReadAllText((Join-Path $settings 'desktop-url.txt')).Trim()
if ($url -notmatch '^http://127\.0\.0\.1:[0-9]+/#key=[0-9a-f]{64}$') { return }
$windowName = 'Local\SwarmWindow-' + ([uri]$url).Port
$guard = New-Object Threading.Mutex($false, $windowName)
if (!$guard.WaitOne(0)) {
    $shell = New-Object -ComObject WScript.Shell
    [void]$shell.AppActivate('Swarm Macro')
    return
}
try {
    $sdk = Join-Path $PSScriptRoot 'WebView2'
    $core = Join-Path $sdk 'Microsoft.Web.WebView2.Core.dll'
    $forms = Join-Path $sdk 'Microsoft.Web.WebView2.WinForms.dll'
    Add-Type -AssemblyName System.Windows.Forms,System.Drawing
    Add-Type -Path $core
    Add-Type -Path $forms
    Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing,$core,$forms -TypeDefinition @'
using System;
using System.Drawing;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using Microsoft.Web.WebView2.WinForms;
using Microsoft.Web.WebView2.Core;

public sealed class SwarmWindow : Form {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string appId);
    [DllImport("user32.dll")] static extern bool ReleaseCapture();
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    readonly WebView2 view = new WebView2();
    public bool Failed { get; private set; }

    public SwarmWindow(string url, string profile) {
        Text = "Swarm Macro";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(480, 420);
        Size = new Size(920, 680);
        Padding = new Padding(4);
        BackColor = Color.FromArgb(23,23,26);
        view.DefaultBackgroundColor = BackColor;
        view.Dock = DockStyle.Fill;
        Controls.Add(view);
        view.CreationProperties = new CoreWebView2CreationProperties { UserDataFolder = profile };
        var address = new Uri(url);
        view.CoreWebView2InitializationCompleted += (sender, args) => {
            if (!args.IsSuccess) { Failed = true; Close(); return; }
            var browser = view.CoreWebView2;
            browser.Settings.IsStatusBarEnabled = false;
            browser.Settings.AreDefaultContextMenusEnabled = false;
            browser.Settings.IsZoomControlEnabled = false;
            browser.NavigationStarting += (s, e) => {
                Uri destination;
                if (!Uri.TryCreate(e.Uri, UriKind.Absolute, out destination) ||
                    destination.GetLeftPart(UriPartial.Authority) != address.GetLeftPart(UriPartial.Authority))
                    e.Cancel = true;
            };
            browser.NewWindowRequested += (s, e) => e.Handled = true;
            FormWindowState lastState = WindowState;
            Action publishState = () => {
                if (!IsDisposed && !view.IsDisposed && WindowState != FormWindowState.Minimized)
                    browser.PostWebMessageAsString(WindowState == FormWindowState.Maximized ? "maximized" : "normal");
            };
            SizeChanged += (sender2, args2) => {
                if (WindowState == lastState) return;
                lastState = WindowState;
                publishState();
            };
            browser.WebMessageReceived += (s, e) => {
                if (new Uri(e.Source).GetLeftPart(UriPartial.Authority) != address.GetLeftPart(UriPartial.Authority)) return;
                string action = e.TryGetWebMessageAsString();
                BeginInvoke((Action)(() => {
                    switch (action) {
                        case "window-state": publishState(); break;
                        case "theme-light": BackColor = Color.FromArgb(241,243,246); break;
                        case "theme-dark": BackColor = Color.FromArgb(23,23,26); break;
                        case "drag":
                            ReleaseCapture();
                            SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero);
                            break;
                        case "minimize": WindowState = FormWindowState.Minimized; break;
                        case "maximize":
                            MaximizedBounds = Screen.FromControl(this).WorkingArea;
                            WindowState = WindowState == FormWindowState.Maximized ? FormWindowState.Normal : FormWindowState.Maximized;
                            break;
                        case "close": Close(); break;
                    }
                }));
            };
        };
        view.Source = address;
    }

    // A borderless Form drops the styles Explorer uses for taskbar minimization.
    // Keep the native system commands without adding a Windows caption.
    protected override CreateParams CreateParams {
        get {
            const int WS_MINIMIZEBOX = 0x00020000, WS_SYSMENU = 0x00080000;
            CreateParams cp = base.CreateParams;
            cp.Style |= WS_MINIMIZEBOX | WS_SYSMENU;
            return cp;
        }
    }

    protected override void WndProc(ref Message message) {
        const int hitTest = 0x84;
        if (message.Msg == hitTest && WindowState == FormWindowState.Normal) {
            Point p = PointToClient(new Point(unchecked((int)message.LParam.ToInt64())));
            bool left = p.X < 4, right = p.X >= Width-4;
            bool top = p.Y < 4, bottom = p.Y >= Height-4;
            if (left || right || top || bottom) {
                int edge = top ? (left ? 13 : right ? 14 : 12) :
                    bottom ? (left ? 16 : right ? 17 : 15) : left ? 10 : 11;
                message.Result = (IntPtr)edge;
                return;
            }
        }
        base.WndProc(ref message);
    }
}
'@
    [void][SwarmWindow]::SetProcessDPIAware()
    [void][SwarmWindow]::SetCurrentProcessExplicitAppUserModelID('SwarmMacro.Desktop')
    [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::SetLoaderDllFolderPath($sdk)
    [Windows.Forms.Application]::EnableVisualStyles()
    $window = [SwarmWindow]::new($url, (Join-Path $settings 'desktop-webview'))
    $window.Icon = [Drawing.Icon]::new((Join-Path $PSScriptRoot 'Swarm.ico'), [Windows.Forms.SystemInformation]::IconSize)
    # Retire only this window when the server exits or changes session.
    $urlFile = Join-Path $settings 'desktop-url.txt'
    $watch = New-Object Windows.Forms.Timer
    $watch.Interval = 1000
    $watch.Add_Tick({
        try {
            if (!(Test-Path -LiteralPath $urlFile) -or [IO.File]::ReadAllText($urlFile).Trim() -cne $url) { $window.Close() }
        } catch {}
    })
    $watch.Start()
    try { [Windows.Forms.Application]::Run($window) } finally { $watch.Dispose() }
    if ($window.Failed) { throw 'WebView2 initialization failed.' }
} catch {
    [IO.File]::WriteAllText((Join-Path $settings 'window-error.log'), $_.Exception.Message.Replace($url,'[local]'))
    $edge = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft\Edge\Application\msedge.exe'
    if (Test-Path $edge) {
        Start-Process $edge -ArgumentList ('--user-data-dir="'+(Join-Path $settings 'desktop-edge')+'" --no-first-run --window-size=920,680 --app='+$url)
    } else { Start-Process $url }
} finally {
    $guard.ReleaseMutex()
    $guard.Dispose()
}
