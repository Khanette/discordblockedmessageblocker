<#
.SYNOPSIS
    Completely hides "X blocked / ignored message" rows in the Windows Discord Desktop app.
.DESCRIPTION
    Injects a lightweight Electron hook into Discord's local discord_desktop_core\index.js.
    It hooks webContents creation, injects hide-blocked.css, and runs a tiny React Fiber
    MutationObserver that identifies MESSAGE_GROUP_BLOCKED and MESSAGE_GROUP_IGNORED groups
    reliably even when Discord obfuscates CSS class names to pure hashes.
    Makes zero network requests, never touches tokens or account data, and restores the
    exact original file when run with -Action Uninstall.
.EXAMPLE
    .\hide-blocked.ps1 -Action Install -RestartDiscord
    .\hide-blocked.ps1 -Action Status
    .\hide-blocked.ps1 -Action Uninstall -RestartDiscord
#>

[CmdletBinding()]
param(
    [ValidateSet('Install', 'Uninstall', 'Status')]
    [string]$Action = 'Install',

    [ValidateSet('All', 'Discord', 'DiscordPTB', 'DiscordCanary')]
    [string]$Channel = 'All',

    [switch]$RestartDiscord,

    [string]$LocalAppDataOverride = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$StartMarker = '// === DISCORD_HIDE_BLOCKED_START ==='
$EndMarker   = '// === DISCORD_HIDE_BLOCKED_END ==='
$Utf8NoBom   = New-Object System.Text.UTF8Encoding($false)
$LogPath     = Join-Path $env:TEMP 'discord-blocked-message-blocker.log'

function Get-DiscordChannels {
    if ($Channel -eq 'All') {
        return @('Discord', 'DiscordPTB', 'DiscordCanary')
    }
    return @($Channel)
}

function Get-DiscordCoreTargets {
    $baseRoot = if ($LocalAppDataOverride) { $LocalAppDataOverride } else { $env:LOCALAPPDATA }
    $targets = New-Object System.Collections.Generic.List[object]

    foreach ($ch in (Get-DiscordChannels)) {
        $channelDir = Join-Path $baseRoot $ch
        if (-not (Test-Path -LiteralPath $channelDir -PathType Container)) {
            continue
        }

        $appDirs = Get-ChildItem -LiteralPath $channelDir -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
            Sort-Object {
                $verText = $_.Name -replace '^app-', ''
                try { [version]$verText } catch { [version]'0.0.0.0' }
            } -Descending

        foreach ($appDir in $appDirs) {
            $modulesDir = Join-Path $appDir.FullName 'modules'
            if (-not (Test-Path -LiteralPath $modulesDir -PathType Container)) {
                continue
            }

            $coreDirs = Get-ChildItem -LiteralPath $modulesDir -Directory -Filter 'discord_desktop_core*' -ErrorAction SilentlyContinue
            foreach ($coreDir in $coreDirs) {
                $indexJs = Join-Path (Join-Path $coreDir.FullName 'discord_desktop_core') 'index.js'
                if (Test-Path -LiteralPath $indexJs -PathType Leaf) {
                    $targets.Add([PSCustomObject]@{
                        Channel = $ch
                        Version = $appDir.Name
                        Path    = $indexJs
                    })
                }
            }
        }
    }

    return $targets
}

function Build-RendererScript {
    return @'
(() => {
  if (window.__dhbObserverActive) return;
  window.__dhbObserverActive = true;

  const HIDDEN_ATTR = 'data-dhb-hidden';
  const TARGET_TYPES = new Set(['MESSAGE_GROUP_BLOCKED', 'MESSAGE_GROUP_IGNORED']);

  function getFiber(el) {
    if (!el) return null;
    const keys = Object.keys(el);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      if (k.startsWith('__reactFiber$') || k.startsWith('__reactInternalInstance$')) {
        return el[k];
      }
    }
    return null;
  }

  function findBlockedHostFromElement(el) {
    let fiber = getFiber(el);
    let steps = 0;
    while (fiber && steps < 25) {
      const props = fiber.memoizedProps;
      const msgType = props && props.messages && props.messages.type;
      if (msgType && TARGET_TYPES.has(msgType)) {
        let child = fiber.child;
        let depth = 0;
        while (child && depth < 10) {
          if (child.stateNode instanceof HTMLElement) {
            return child.stateNode;
          }
          child = child.child;
          depth++;
        }
        return el;
      }
      fiber = fiber.return;
      steps++;
    }
    return null;
  }

  function scan() {
    const seenBlocked = new Set();

    const groups = document.querySelectorAll('[role="group"]');
    for (let i = 0; i < groups.length; i++) {
      const host = findBlockedHostFromElement(groups[i]);
      if (host) {
        seenBlocked.add(host);
        if (host.getAttribute(HIDDEN_ATTR) !== '1') {
          host.setAttribute(HIDDEN_ATTR, '1');
        }
      }
    }

    const lists = document.querySelectorAll('ol[data-list-id="chat-messages"]');
    for (let i = 0; i < lists.length; i++) {
      const children = lists[i].children;
      for (let j = 0; j < children.length; j++) {
        const el = children[j];
        if (seenBlocked.has(el)) continue;
        const host = findBlockedHostFromElement(el);
        if (host) {
          seenBlocked.add(host);
          if (host.getAttribute(HIDDEN_ATTR) !== '1') {
            host.setAttribute(HIDDEN_ATTR, '1');
          }
        }
      }
    }

    const prev = document.querySelectorAll('[' + HIDDEN_ATTR + '="1"]');
    for (let i = 0; i < prev.length; i++) {
      const el = prev[i];
      if (!seenBlocked.has(el) && !findBlockedHostFromElement(el)) {
        el.removeAttribute(HIDDEN_ATTR);
      }
    }
  }

  let scheduled = false;
  function scheduleScan() {
    if (scheduled) return;
    scheduled = true;
    Promise.resolve().then(() => {
      scheduled = false;
      try { scan(); } catch (_e) {}
    });
  }

  const observer = new MutationObserver(scheduleScan);
  function start() {
    const root = document.body || document.documentElement;
    if (!root) {
      setTimeout(start, 200);
      return;
    }
    observer.observe(root, { childList: true, subtree: true });
    scan();
  }

  start();
})();
'@
}

function Build-InjectedBlock {
    param([string]$CssContent)

    $cssJson = ConvertTo-Json -InputObject $CssContent -Compress
    $rendererJson = ConvertTo-Json -InputObject (Build-RendererScript) -Compress

    $lines = @(
        $StartMarker
        '(() => {'
        '  try {'
        "    const fs = require('fs');"
        "    const os = require('os');"
        "    const path = require('path');"
        "    const { app, BrowserWindow, webContents } = require('electron');"
        "    const HIDE_BLOCKED_CSS = $cssJson;"
        "    const RENDERER_SCRIPT = $rendererJson;"
        "    const LOG_PATH = path.join(os.tmpdir(), 'discord-blocked-message-blocker.log');"
        '    const attached = new WeakSet();'
        ''
        '    const writeLog = (msg) => {'
        '      try {'
        "        fs.writeFileSync(LOG_PATH, new Date().toISOString() + ' ' + msg + '\n', 'utf8');"
        '      } catch (_e) {}'
        '    };'
        ''
        '    const isDiscordUrl = (url) => {'
        "      return typeof url === 'string' && (url.includes('discord.com') || url.includes('discordapp.com'));"
        '    };'
        ''
        '    const attachWebContents = (wc) => {'
        '      if (!wc || wc.isDestroyed() || attached.has(wc)) return;'
        '      attached.add(wc);'
        ''
        '      let insertedKey = null;'
        '      let chain = Promise.resolve();'
        '      const inject = () => {'
        '        chain = chain.then(async () => {'
        '          if (wc.isDestroyed()) return;'
        '          const url = wc.getURL();'
        '          if (!isDiscordUrl(url)) return;'
        '          if (insertedKey) {'
        '            await wc.removeInsertedCSS(insertedKey).catch(() => {});'
        '            insertedKey = null;'
        '          }'
        '          if (wc.isDestroyed()) return;'
        '          insertedKey = await wc.insertCSS(HIDE_BLOCKED_CSS).catch(() => null);'
        '          if (wc.isDestroyed()) return;'
        '          await wc.executeJavaScript(RENDERER_SCRIPT, false).catch(() => {});'
        "          writeLog('Injected into ' + url);"
        '        });'
        '      };'
        ''
        "      wc.on('dom-ready', inject);"
        "      wc.on('did-finish-load', inject);"
        "      wc.on('did-navigate', inject);"
        '      inject();'
        '    };'
        ''
        "    writeLog('Hook loaded in discord_desktop_core');"
        ''
        "    app.on('web-contents-created', (_event, wc) => {"
        '      attachWebContents(wc);'
        '    });'
        ''
        "    app.on('browser-window-created', (_event, win) => {"
        '      if (win && !win.isDestroyed()) {'
        '        attachWebContents(win.webContents);'
        '      }'
        '    });'
        ''
        '    app.whenReady()'
        '      .then(() => {'
        '        for (const wc of webContents.getAllWebContents()) {'
        '          attachWebContents(wc);'
        '        }'
        '        for (const win of BrowserWindow.getAllWindows()) {'
        '          if (win && !win.isDestroyed()) {'
        '            attachWebContents(win.webContents);'
        '          }'
        '        }'
        '      })'
        '      .catch(() => {});'
        '  } catch (_err) {}'
        '})();'
        $EndMarker
    )

    return ($lines -join "`n")
}

function Remove-InjectedBlock {
    param([string]$Content)

    $pattern = '(?s)' + [regex]::Escape($StartMarker) + '.*?' + [regex]::Escape($EndMarker) + '\r?\n?'
    return [regex]::Replace($Content, $pattern, '')
}

function Test-HasInjectedBlock {
    param([string]$Content)

    return ($Content.Contains($StartMarker) -and $Content.Contains($EndMarker))
}

function Restart-DiscordChannels {
    param([string[]]$ChannelsToRestart)

    $baseRoot = if ($LocalAppDataOverride) { $LocalAppDataOverride } else { $env:LOCALAPPDATA }

    foreach ($ch in ($ChannelsToRestart | Select-Object -Unique)) {
        $procs = Get-Process -Name $ch -ErrorAction SilentlyContinue
        if ($procs) {
            Write-Host "  Stopping $ch..." -ForegroundColor Yellow
            $procs | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 1200

            $updateExe = Join-Path (Join-Path $baseRoot $ch) 'Update.exe'
            if (Test-Path -LiteralPath $updateExe -PathType Leaf) {
                Write-Host "  Restarting $ch..." -ForegroundColor Cyan
                Start-Process -FilePath $updateExe -ArgumentList "--processStart", "$ch.exe"
            } else {
                Write-Host "  Could not restart $ch automatically (Update.exe not found); please reopen it manually." -ForegroundColor Yellow
            }
        }
    }
}

$targets = @(Get-DiscordCoreTargets)
if ($targets.Count -eq 0) {
    Write-Host 'No Discord Desktop installation found.' -ForegroundColor Red
    Write-Host "Searched: $(if ($LocalAppDataOverride) { $LocalAppDataOverride } else { $env:LOCALAPPDATA })\Discord*" -ForegroundColor DarkGray
    exit 1
}

if ($Action -eq 'Status') {
    Write-Host 'Detected Discord installations:' -ForegroundColor Cyan
    foreach ($t in $targets) {
        $raw = [System.IO.File]::ReadAllText($t.Path, $Utf8NoBom)
        $active = Test-HasInjectedBlock -Content $raw
        $badge = if ($active) { '[ACTIVE]' } else { '[NOT INSTALLED]' }
        $color = if ($active) { 'Green' } else { 'Yellow' }
        Write-Host ("  {0,-16} {1} ({2}) -> {3}" -f $badge, $t.Channel, $t.Version, $t.Path) -ForegroundColor $color
    }
    if (Test-Path -LiteralPath $LogPath -PathType Leaf) {
        $lastLog = [System.IO.File]::ReadAllText($LogPath, $Utf8NoBom).Trim()
        if ($lastLog) {
            Write-Host ''
            Write-Host "Last runtime hook status: $lastLog" -ForegroundColor DarkGray
        }
    }
    exit 0
}

$touchedChannels = New-Object System.Collections.Generic.List[string]

if ($Action -eq 'Install') {
    $cssPath = Join-Path $PSScriptRoot 'hide-blocked.css'
    if (-not (Test-Path -LiteralPath $cssPath -PathType Leaf)) {
        Write-Host "CSS file not found: $cssPath" -ForegroundColor Red
        exit 1
    }

    $cssContent = [System.IO.File]::ReadAllText($cssPath, $Utf8NoBom).Trim()
    $injectedBlock = Build-InjectedBlock -CssContent $cssContent

    foreach ($t in $targets) {
        $raw = [System.IO.File]::ReadAllText($t.Path, $Utf8NoBom)
        $clean = Remove-InjectedBlock -Content $raw
        $clean = $clean.TrimStart("`r", "`n")
        if (-not $clean) {
            $clean = "module.exports = require('./core.asar');"
        }

        $updated = $injectedBlock + "`n" + $clean
        [System.IO.File]::WriteAllText($t.Path, $updated, $Utf8NoBom)
        $touchedChannels.Add($t.Channel)
        Write-Host "  [OK] Installed: $($t.Channel) ($($t.Version))" -ForegroundColor Green
        Write-Host "       $($t.Path)" -ForegroundColor DarkGray
    }

    if ($RestartDiscord -and -not $LocalAppDataOverride) {
        Restart-DiscordChannels -ChannelsToRestart $touchedChannels.ToArray()
    } else {
        Write-Host ''
        Write-Host 'Fully quit Discord from the system tray and reopen it for changes to take effect.' -ForegroundColor Cyan
    }
    exit 0
}

if ($Action -eq 'Uninstall') {
    foreach ($t in $targets) {
        $raw = [System.IO.File]::ReadAllText($t.Path, $Utf8NoBom)
        if (Test-HasInjectedBlock -Content $raw) {
            $restored = (Remove-InjectedBlock -Content $raw).TrimStart("`r", "`n")
            if (-not $restored) {
                $restored = "module.exports = require('./core.asar');"
            }
            [System.IO.File]::WriteAllText($t.Path, $restored, $Utf8NoBom)
            $touchedChannels.Add($t.Channel)
            Write-Host "  [OK] Uninstalled: $($t.Channel) ($($t.Version))" -ForegroundColor Green
        } else {
            Write-Host "  [--] Already clean: $($t.Channel) ($($t.Version))" -ForegroundColor DarkGray
        }
    }

    if (Test-Path -LiteralPath $LogPath -PathType Leaf) {
        Remove-Item -LiteralPath $LogPath -ErrorAction SilentlyContinue
    }

    if ($RestartDiscord -and -not $LocalAppDataOverride -and $touchedChannels.Count -gt 0) {
        Restart-DiscordChannels -ChannelsToRestart $touchedChannels.ToArray()
    }
    exit 0
}
