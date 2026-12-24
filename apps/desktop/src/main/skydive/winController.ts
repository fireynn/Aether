import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn, type ChildProcess } from 'node:child_process';
import { screen } from 'electron';

export interface WinWindowInfo {
  title: string;
  processName: string;
}

export interface WinCursorPos {
  x: number;
  y: number;
}

export interface WinUiElement {
  name: string;
  controlType: string;
  x: number; // 0..1000 center
  y: number; // 0..1000 center
  w: number; // 0..1000
  h: number; // 0..1000
}

const PS_WORKER_SCRIPT = `
$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class AetherWin32 {
    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }

    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT lpPoint);
    [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, int dx, int dy, int dwData, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int nIndex);

    public const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    public const uint MOUSEEVENTF_LEFTUP = 0x0004;
    public const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
    public const uint MOUSEEVENTF_RIGHTUP = 0x0010;
    public const uint MOUSEEVENTF_WHEEL = 0x0800;
    public const uint KEYEVENTF_KEYUP = 0x0002;

    public static void LeftClick(int x, int y) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(18);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(15);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, UIntPtr.Zero);
    }

    public static void DoubleClick(int x, int y) {
        LeftClick(x, y);
        System.Threading.Thread.Sleep(45);
        LeftClick(x, y);
    }

    public static void RightClick(int x, int y) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(18);
        mouse_event(MOUSEEVENTF_RIGHTDOWN, 0, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(15);
        mouse_event(MOUSEEVENTF_RIGHTUP, 0, 0, 0, UIntPtr.Zero);
    }

    public static void Drag(int x1, int y1, int x2, int y2) {
        SetCursorPos(x1, y1);
        System.Threading.Thread.Sleep(25);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, UIntPtr.Zero);
        int steps = 12;
        for (int i = 1; i <= steps; i++) {
            int cx = x1 + ((x2 - x1) * i) / steps;
            int cy = y1 + ((y2 - y1) * i) / steps;
            SetCursorPos(cx, cy);
            System.Threading.Thread.Sleep(12);
        }
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, UIntPtr.Zero);
    }

    public static void Scroll(int x, int y, int delta) {
        SetCursorPos(x, y);
        System.Threading.Thread.Sleep(15);
        mouse_event(MOUSEEVENTF_WHEEL, 0, 0, delta, UIntPtr.Zero);
    }

    public static void PressVk(byte vk) {
        keybd_event(vk, 0, 0, UIntPtr.Zero);
        System.Threading.Thread.Sleep(15);
        keybd_event(vk, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }
}
"@
[AetherWin32]::SetProcessDPIAware() | Out-Null

function Send-Hotkey([string]$combo) {
    $parts = $combo.ToLower().Split('+') | ForEach-Object { $_.Trim() }
    $mods = @()
    $mainKey = $null
    $vkMap = @{
        'ctrl'=0x11; 'control'=0x11; 'alt'=0x12; 'shift'=0x10; 'win'=0x5B; 'meta'=0x5B;
        'enter'=0x0D; 'return'=0x0D; 'tab'=0x09; 'esc'=0x1B; 'escape'=0x1B; 'space'=0x20;
        'backspace'=0x08; 'delete'=0x2E; 'del'=0x2E; 'home'=0x24; 'end'=0x23;
        'pgup'=0x21; 'pgdn'=0x22; 'up'=0x26; 'down'=0x28; 'left'=0x25; 'right'=0x27;
        'f1'=0x70; 'f2'=0x71; 'f3'=0x72; 'f4'=0x73; 'f5'=0x74; 'f6'=0x75;
        'f7'=0x76; 'f8'=0x77; 'f9'=0x78; 'f10'=0x79; 'f11'=0x7A; 'f12'=0x7B
    }
    foreach ($p in $parts) {
        if ($p -in @('ctrl','control','alt','shift','win','meta')) {
            $mods += [byte]$vkMap[$p]
        } elseif ($vkMap.ContainsKey($p)) {
            $mainKey = [byte]$vkMap[$p]
        } elseif ($p.Length -eq 1) {
            $ch = [char]$p.ToUpper()
            $mainKey = [byte][int]$ch
        }
    }
    foreach ($m in $mods) { [AetherWin32]::keybd_event($m, 0, 0, [UIntPtr]::Zero) }
    if ($null -ne $mainKey) {
        [AetherWin32]::keybd_event($mainKey, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 18
        [AetherWin32]::keybd_event($mainKey, 0, 0x0002, [UIntPtr]::Zero)
    }
    [Array]::Reverse($mods)
    foreach ($m in $mods) { [AetherWin32]::keybd_event($m, 0, 0x0002, [UIntPtr]::Zero) }
}

[Console]::Out.WriteLine('{"ready":true}')
[Console]::Out.Flush()

while ($true) {
    $line = [Console]::In.ReadLine()
    if ($null -eq $line) { break }
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    try {
        $req = $line | ConvertFrom-Json
        $id = $req.id
        $op = $req.op
        $res = @{ id = $id; ok = $true }
        switch ($op) {
            'move' {
                [AetherWin32]::SetCursorPos([int]$req.x, [int]$req.y) | Out-Null
            }
            'click' {
                [AetherWin32]::LeftClick([int]$req.x, [int]$req.y)
            }
            'double_click' {
                [AetherWin32]::DoubleClick([int]$req.x, [int]$req.y)
            }
            'right_click' {
                [AetherWin32]::RightClick([int]$req.x, [int]$req.y)
            }
            'drag' {
                [AetherWin32]::Drag([int]$req.x1, [int]$req.y1, [int]$req.x2, [int]$req.y2)
            }
            'scroll' {
                [AetherWin32]::Scroll([int]$req.x, [int]$req.y, [int]$req.delta)
            }
            'type' {
                $txt = [string]$req.text
                if ($txt.Length -gt 0) {
                    [System.Windows.Forms.Clipboard]::SetText($txt)
                    Start-Sleep -Milliseconds 20
                    Send-Hotkey 'ctrl+v'
                }
            }
            'hotkey' {
                Send-Hotkey ([string]$req.keys)
            }
            'cursor' {
                $pt = New-Object AetherWin32+POINT
                [AetherWin32]::GetCursorPos([ref]$pt) | Out-Null
                $res.x = $pt.X
                $res.y = $pt.Y
            }
            'list_windows' {
                $wins = Get-Process | Where-Object { $_.MainWindowTitle -ne '' } | Select-Object -First 20 | ForEach-Object {
                    @{ title = $_.MainWindowTitle; processName = $_.ProcessName }
                }
                $res.windows = @($wins)
            }
            'focus_window' {
                $needle = ([string]$req.title).ToLower()
                $target = Get-Process | Where-Object { $_.MainWindowTitle -ne '' -and $_.MainWindowTitle.ToLower().Contains($needle) } | Select-Object -First 1
                if ($null -ne $target -and $target.MainWindowHandle -ne [IntPtr]::Zero) {
                    [AetherWin32]::ShowWindow($target.MainWindowHandle, 9) | Out-Null
                    [AetherWin32]::SetForegroundWindow($target.MainWindowHandle) | Out-Null
                    $res.focused = $target.MainWindowTitle
                } else {
                    $res.ok = $false
                    $res.error = 'Window not found'
                }
            }
            'launch' {
                $cmd = ([string]$req.command).Trim()
                $low = $cmd.ToLower()
                $launched = $false
                if ($low -eq 'steam' -or $low -eq 'steam.exe') {
                    $steamExe = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -Name 'SteamExe' -ErrorAction SilentlyContinue).SteamExe
                    $candidates = @($steamExe, 'C:\Program Files (x86)\Steam\steam.exe', 'C:\Program Files\Steam\steam.exe', 'D:\Steam\steam.exe') | Where-Object { $_ -and (Test-Path $_) }
                    if ($candidates.Count -gt 0) {
                        Start-Process $candidates[0]
                        $launched = $true
                    }
                }
                if (-not $launched -and -not ($low -match '^(notepad|calc|explorer|cmd|powershell|msedge|chrome)$') -and -not $low.Contains('://')) {
                    $dirs = @(
                        "$env:ProgramData\Microsoft\Windows\Start Menu\Programs",
                        "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
                        "$env:USERPROFILE\Desktop"
                    )
                    foreach ($d in $dirs) {
                        if (-not (Test-Path $d)) { continue }
                        $lnk = Get-ChildItem -Path $d -Recurse -Filter '*.lnk' -ErrorAction SilentlyContinue | Where-Object { $_.BaseName.ToLower().Contains($low) } | Select-Object -First 1
                        if ($null -ne $lnk) {
                            Start-Process $lnk.FullName
                            $launched = $true
                            break
                        }
                    }
                }
                if (-not $launched) {
                    Start-Process $cmd
                }
            }
            'ui_elements' {
                $sw = [AetherWin32]::GetSystemMetrics(0)
                $sh = [AetherWin32]::GetSystemMetrics(1)
                if ($sw -le 0) { $sw = 1920 }
                if ($sh -le 0) { $sh = 1080 }
                $items = @()
                try {
                    $desktop = [System.Windows.Automation.AutomationElement]::RootElement
                    $topWins = $desktop.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
                    $targetWin = $null
                    for ($wIdx = 0; $wIdx -lt $topWins.Count; $wIdx++) {
                        $wEl = $topWins.Item($wIdx)
                        if ($wEl.Current.IsOffscreen) { continue }
                        $wName = ($wEl.Current.Name + '').Trim()
                        if ([string]::IsNullOrWhiteSpace($wName)) { continue }
                        if ($wName -match 'Aether|Skydive|Taskbar|Program Manager') { continue }
                        $wr = $wEl.Current.BoundingRectangle
                        if ([double]::IsInfinity($wr.Width) -or $wr.Width -lt 200 -or $wr.Height -lt 150) { continue }
                        $targetWin = $wEl
                        break
                    }
                    if ($null -ne $targetWin) {
                        $all = $targetWin.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
                        $count = [Math]::Min($all.Count, 260)
                        for ($i = 0; $i -lt $count; $i++) {
                            $el = $all.Item($i)
                            if ($el.Current.IsOffscreen) { continue }
                            $ct = $el.Current.ControlType.ProgrammaticName -replace '^ControlType\.', ''
                            if ($ct -notin @('Button','Edit','TabItem','MenuItem','Hyperlink','ListItem','CheckBox','ComboBox')) { continue }
                            $nm = ($el.Current.Name + '').Trim()
                            if ([string]::IsNullOrWhiteSpace($nm)) { continue }
                            $rect = $el.Current.BoundingRectangle
                            if ([double]::IsInfinity($rect.Width) -or $rect.Width -lt 6 -or $rect.Height -lt 6) { continue }
                            $cx = [int][Math]::Round((($rect.X + $rect.Width / 2.0) / $sw) * 1000.0)
                            $cy = [int][Math]::Round((($rect.Y + $rect.Height / 2.0) / $sh) * 1000.0)
                            $nw = [int][Math]::Round(($rect.Width / $sw) * 1000.0)
                            $nh = [int][Math]::Round(($rect.Height / $sh) * 1000.0)
                            if ($cx -lt 0 -or $cx -gt 1000 -or $cy -lt 0 -or $cy -gt 1000) { continue }
                            $items += @{ name = $nm.Substring(0, [Math]::Min(48, $nm.Length)); controlType = $ct; x = $cx; y = $cy; w = $nw; h = $nh }
                            if ($items.Count -ge 45) { break }
                        }
                    }
                } catch {}
                $res.elements = @($items)
            }
        }
        [Console]::Out.WriteLine(($res | ConvertTo-Json -Compress -Depth 4))
        [Console]::Out.Flush()
    } catch {
        $errObj = @{ id = $req.id; ok = $false; error = $_.Exception.Message }
        [Console]::Out.WriteLine(($errObj | ConvertTo-Json -Compress))
        [Console]::Out.Flush()
    }
}
`;

export class WindowsDesktopController {
  private proc: ChildProcess | null = null;
  private readyPromise: Promise<void> | null = null;
  private buffer = '';
  private nextId = 1;
  private pending = new Map<number, { resolve: (val: Record<string, unknown>) => void; reject: (err: Error) => void }>();

  async ensureStarted(): Promise<void> {
    if (process.platform !== 'win32') {
      throw new Error('Skydive desktop control is currently supported on Windows.');
    }
    if (this.proc && !this.proc.killed && this.readyPromise) {
      return this.readyPromise;
    }

    this.readyPromise = new Promise<void>((resolve, reject) => {
      // Write PS worker to a temp .ps1 file to avoid Windows CreateProcess ENAMETOOLONG limit (~8191 chars)
      const scriptPath = path.join(os.tmpdir(), 'aether_skydive_win_worker.ps1');
      fs.writeFileSync(scriptPath, '\uFEFF' + PS_WORKER_SCRIPT, 'utf8');
      const child = spawn(
        'powershell.exe',
        ['-NoProfile', '-Sta', '-ExecutionPolicy', 'Bypass', '-File', scriptPath],
        {
          windowsHide: true,
          stdio: ['pipe', 'pipe', 'pipe'],
        }
      );
      this.proc = child;
      let isReady = false;

      const timer = setTimeout(() => {
        if (!isReady) reject(new Error('Windows controller startup timeout'));
      }, 10_000);

      child.stdout?.on('data', (chunk: Buffer) => {
        this.buffer += chunk.toString('utf8');
        let nl = this.buffer.indexOf('\n');
        while (nl >= 0) {
          const line = this.buffer.slice(0, nl).trim();
          this.buffer = this.buffer.slice(nl + 1);
          if (line) {
            try {
              const obj = JSON.parse(line) as Record<string, unknown>;
              if (obj.ready && !isReady) {
                isReady = true;
                clearTimeout(timer);
                resolve();
              } else if (typeof obj.id === 'number') {
                const slot = this.pending.get(obj.id);
                if (slot) {
                  this.pending.delete(obj.id);
                  slot.resolve(obj);
                }
              }
            } catch {
              // ignore non-JSON noise
            }
          }
          nl = this.buffer.indexOf('\n');
        }
      });

      child.on('exit', () => {
        this.proc = null;
        this.readyPromise = null;
        for (const slot of this.pending.values()) {
          slot.reject(new Error('Windows controller exited'));
        }
        this.pending.clear();
      });

      child.on('error', (err) => {
        clearTimeout(timer);
        if (!isReady) reject(err);
      });
    });

    return this.readyPromise;
  }

  private async sendOp(payload: Record<string, unknown>): Promise<Record<string, unknown>> {
    await this.ensureStarted();
    if (!this.proc?.stdin) throw new Error('Controller stdin unavailable');
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      const timeout = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`Controller op ${String(payload.op)} timed out`));
      }, 8000);
      this.pending.set(id, {
        resolve: (val) => {
          clearTimeout(timeout);
          resolve(val);
        },
        reject: (err) => {
          clearTimeout(timeout);
          reject(err);
        },
      });
      this.proc!.stdin!.write(`${JSON.stringify({ id, ...payload })}\n`);
    });
  }

  /** Converts normalized 0..1000 coordinates to physical Windows pixels on the primary display */
  toPhysicalPixels(nx: number, ny: number): { px: number; py: number; dipX: number; dipY: number } {
    const primary = screen.getPrimaryDisplay();
    const sf = primary.scaleFactor || 1;
    const clampedX = Math.max(0, Math.min(1000, nx));
    const clampedY = Math.max(0, Math.min(1000, ny));
    const dipX = Math.round((clampedX / 1000) * primary.size.width);
    const dipY = Math.round((clampedY / 1000) * primary.size.height);
    const px = Math.round(dipX * sf);
    const py = Math.round(dipY * sf);
    return { px, py, dipX, dipY };
  }

  async move(nx: number, ny: number): Promise<void> {
    const { px, py } = this.toPhysicalPixels(nx, ny);
    await this.sendOp({ op: 'move', x: px, y: py });
  }

  async click(nx: number, ny: number): Promise<void> {
    const { px, py } = this.toPhysicalPixels(nx, ny);
    await this.sendOp({ op: 'click', x: px, y: py });
  }

  async doubleClick(nx: number, ny: number): Promise<void> {
    const { px, py } = this.toPhysicalPixels(nx, ny);
    await this.sendOp({ op: 'double_click', x: px, y: py });
  }

  async rightClick(nx: number, ny: number): Promise<void> {
    const { px, py } = this.toPhysicalPixels(nx, ny);
    await this.sendOp({ op: 'right_click', x: px, y: py });
  }

  async drag(nx1: number, ny1: number, nx2: number, ny2: number): Promise<void> {
    const a = this.toPhysicalPixels(nx1, ny1);
    const b = this.toPhysicalPixels(nx2, ny2);
    await this.sendOp({ op: 'drag', x1: a.px, y1: a.py, x2: b.px, y2: b.py });
  }

  async scroll(nx: number, ny: number, delta: number): Promise<void> {
    const { px, py } = this.toPhysicalPixels(nx, ny);
    await this.sendOp({ op: 'scroll', x: px, y: py, delta });
  }

  async typeText(text: string): Promise<void> {
    await this.sendOp({ op: 'type', text });
  }

  async hotkey(keys: string): Promise<void> {
    await this.sendOp({ op: 'hotkey', keys });
  }

  async getCursorPos(): Promise<WinCursorPos> {
    const res = await this.sendOp({ op: 'cursor' });
    return { x: Number(res.x || 0), y: Number(res.y || 0) };
  }

  async listWindows(): Promise<WinWindowInfo[]> {
    const res = await this.sendOp({ op: 'list_windows' });
    return Array.isArray(res.windows) ? (res.windows as WinWindowInfo[]) : [];
  }

  async focusWindow(title: string): Promise<boolean> {
    const res = await this.sendOp({ op: 'focus_window', title });
    return Boolean(res.ok);
  }

  async launchApp(command: string): Promise<void> {
    await this.sendOp({ op: 'launch', command });
  }

  async getUiElements(): Promise<WinUiElement[]> {
    const primary = screen.getPrimaryDisplay();
    const sf = primary.scaleFactor || 1;
    const res = await this.sendOp({
      op: 'ui_elements',
      screenW: Math.round(primary.size.width * sf),
      screenH: Math.round(primary.size.height * sf),
    });
    return Array.isArray(res.elements) ? (res.elements as WinUiElement[]) : [];
  }

  dispose(): void {
    try {
      this.proc?.kill();
    } catch {
      // ignore
    }
    this.proc = null;
    this.readyPromise = null;
  }
}
