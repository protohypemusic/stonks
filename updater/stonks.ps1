<#
 Stonks updater. Fetches auction house prices for the WoW Forever addon Stonks and keeps the addon itself up to date.
 Windows runs it every 10 minutes; most runs only look at the clock and stop. It writes to two places: its own folder and
 Interface\AddOns\Stonks. It reads one saved file, Stonks.lua, to see which realm type and faction you play. It sends nothing about you.
 Prices: Data by Umbral Market, https://umbralmarket.com/forever
 stonks.ps1 -Install | -Uninstall | -Now
#>
param([switch]$Install, [switch]$Uninstall, [switch]$Now, [string]$Game, [string]$Realm, [switch]$NoTask)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$Tool = 4
$Repo = 'protohypemusic/stonks'
$Site = 'https://umbralmarket.com/api/forever/v1'
$Agent = "stonks-addon-updater/$Tool (+https://github.com/$Repo)"
$TaskName = 'Stonks updater'
$HomeDir = Join-Path $env:USERPROFILE 'Stonks Updater'
$Here = if ($Install) { $HomeDir } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$ConfigFile = Join-Path $Here 'config.json'
$LogFile = Join-Path $Here 'log.txt'

function Log($text) {
    $line = '{0:yyyy-MM-dd HH:mm} {1}' -f (Get-Date), $text
    if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 200KB) { Set-Content $LogFile (Get-Content $LogFile -Tail 200) -Encoding UTF8 }
    Add-Content $LogFile $line -Encoding UTF8
    if ($Install -or $Now) { Write-Host $text }
}
function Epoch { [int64]([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalSeconds }
function Fetch($url) {
    $r = [Net.HttpWebRequest]::Create($url)
    $r.UserAgent = $Agent; $r.Timeout = 60000; $r.ReadWriteTimeout = 60000
    $r.AutomaticDecompression = [Net.DecompressionMethods]'GZip, Deflate'
    $a = $r.GetResponse()
    try {
        $m = New-Object IO.MemoryStream
        $a.GetResponseStream().CopyTo($m)
        return ,$m.ToArray()
    } finally { $a.Close() }
}
function FetchText($url) { [Text.Encoding]::UTF8.GetString((Fetch $url)) }
function SaveConfig($c) { $c | ConvertTo-Json -Depth 5 | Set-Content $ConfigFile -Encoding UTF8 }

# Turns one auction house's answers into the Lua table the addon reads. In C# because PowerShell needs minutes for 30,000 rows.
$Code = @'
using System; using System.Collections; using System.Collections.Generic; using System.Globalization; using System.Text; using System.Web.Script.Serialization;
public static class StonksFeed {
    static Dictionary<string, object> Parse(string s) { var j = new JavaScriptSerializer(); j.MaxJsonLength = int.MaxValue; j.RecursionLimit = 50; return (Dictionary<string, object>)j.DeserializeObject(s); }
    static double Num(object o) { return o == null ? 0 : Convert.ToDouble(o, CultureInfo.InvariantCulture); }
    static string Int(double d) { return ((long)Math.Floor(d)).ToString(CultureInfo.InvariantCulture); }
    static string Quote(string s) { var b = new StringBuilder("\""); foreach (char c in s) { if (c == '"' || c == '\\') b.Append('\\'); b.Append(c < ' ' ? ' ' : c); } return b.Append('"').ToString(); }
    static string Days(object[] days, int field, int last) {
        var b = new StringBuilder();
        for (int j = Math.Max(0, days.Length - last); j < days.Length; j++) { var d = days[j] as object[]; if (b.Length > 0) b.Append(','); b.Append(d == null ? "0" : Int(Num(d[field]))); }
        return b.ToString();
    }
    static double Middle(List<double> a) { a.Sort(); int n = a.Count; return n == 0 ? 0 : n % 2 == 1 ? a[n / 2] : (a[n / 2 - 1] + a[n / 2]) / 2; }
    // The item's own track record: every time it got cheap enough to buy, did it reach the relist price or at least a profit within a week? Counted at most once per three days.
    static string Record(object[] days, int low, int mkt, int qty, int[] score) {
        int n = days.Length, won = 0, lost = 0, last = -9; var x = new double[n][];
        for (int j = 0; j < n; j++) { var d = days[j] as object[]; if (d != null) x[j] = new[] { Num(d[low]), Num(d[mkt]), Num(d[qty]) }; }
        for (int d = 14; d < n - 7; d++) {
            if (x[d] == null || d - last < 3) continue;
            var week = new List<double>(); var listed = new List<double>();
            for (int j = d - 3; j <= d; j++) if (x[j] != null) week.Add(x[j][1]);
            for (int j = d - 7; j < d; j++) if (x[j] != null) listed.Add(x[j][2]);
            if (week.Count < 3 || listed.Count < 5) continue;
            double normal = Middle(listed), target = Math.Min(x[d][1] * 0.98, Middle(week)), paid = x[d][0];
            if (normal <= 0 || paid <= 0 || x[d][2] >= 1.5 * normal || paid > target * 0.95 / 1.1 || paid > 0.92 * x[d][1]) continue;
            bool win = false;
            for (int j = d + 1; j <= d + 7 && !win; j++) win = x[j] != null && x[j][0] >= target;
            if (!win) win = Math.Min(target, x[d + 7] != null ? x[d + 7][0] : paid) * 0.95 > paid;
            if (win) won++; else lost++;
            // The scoreboard: how each risk grade did in the last three weeks that are finished. Same rules as in Logic.lua.
            if (score != null && d >= n - 28 && x[d][1] >= 100) {
                bool reached = false; for (int j = d - 7; j < d; j++) if (x[j] != null && x[j][0] >= target) reached = true;
                double share = x[d][2] / normal; int points = (share < 0.9 ? 0 : share < 1.15 ? 1 : 2) + (reached ? 0 : 1) + (paid >= 4000 ? 1 : 0);
                score[(points == 0 ? 0 : points < 3 ? 2 : 4) + (win ? 0 : 1)]++;
            }
            last = d;
        }
        return won + lost == 0 ? "" : ",R=\"" + won + "," + lost + "\"";
    }
    public static string House(string itemsJson, string histJson, string key) {
        var a = Parse(itemsJson); var h = Parse(histJson); var f = new Dictionary<string, int>(); var fields = (object[])a["fields"];
        for (int j = 0; j < fields.Length; j++) f[(string)fields[j]] = j;
        var g = new Dictionary<string, int>(); fields = (object[])h["fields"]; for (int j = 0; j < fields.Length; j++) g[(string)fields[j]] = j;
        var rows = new Dictionary<int, object[]>(); var order = new List<int>();
        foreach (object[] r in (object[])a["rows"]) {
            int id = Convert.ToInt32(r[f["id"]]); bool plain = string.IsNullOrEmpty(Convert.ToString(r[f["bkey"]])) && string.IsNullOrEmpty(Convert.ToString(r[f["sfx"]]));
            if (!rows.ContainsKey(id)) { order.Add(id); rows[id] = r; } else if (plain) rows[id] = r;
        }
        var hist = (Dictionary<string, object>)h["items"]; var b = new StringBuilder(); int n = 0; var score = new int[6]; var trade = new HashSet<int> { 0, 1, 3, 5, 7, 9, 15 };
        foreach (int id in order) {
            var r = rows[id]; double p = Num(r[f["minp"]]), v = Num(r[f["mkt"]]), e = Num(r[f["med"]]), sold = Num(r[f["sold_per_day"]]), w = Num(r[f["avg_sale"]]); object days; hist.TryGetValue(id.ToString(CultureInfo.InvariantCulture), out days);
            if (p <= 0 || v <= 0 || (days == null && sold < 0.2)) continue;
            b.Append("[" + id + "]={n=" + Quote(Convert.ToString(r[f["name"]])) + ",p=" + Int(p) + ",v=" + Int(v));
            if (e > 0 && e != v) b.Append(",e=" + Int(e));
            b.Append(",q=" + Int(Num(r[f["qty"]])) + ",z=" + Int(Num(r[f["cls"]])));
            if (sold >= 1) b.Append(",f=" + Int(sold));
            if (Num(r[f["sale_rate"]]) > 0) b.Append(",a=" + Int(Num(r[f["sale_rate"]]) * 100 + 0.0001));
            if (w > 0) b.Append(",w=" + Int(w));
            var d = days as object[];
            if (d != null) b.Append(",H=\"" + Days(d, g["mkt"], 30) + "\",L=\"" + Days(d, g["minp"], 8) + "\",Q=\"" + Days(d, g["qty"], 8) + "\"" + Record(d, g["minp"], g["mkt"], g["qty"], sold >= 8 && Num(r[f["sale_rate"]]) >= 0.25 && trade.Contains((int)Num(r[f["cls"]])) ? score : null));
            b.Append("},\n"); n++;
        }
        if (n < 100) throw new Exception("only " + n + " items came back");
        return "[\"" + key + "\"]={ts=" + Int(Num(a["ts"])) + ",d=" + Int(Num(((object[])h["days"])[((object[])h["days"]).Length - 1])) + ",R=\"" + string.Join(",", score) + "\",items=function() return {\n" + b.Append("} end},\n").ToString();
    }
}
'@

function FindGame {
    $try = @()
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft', 'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
        $v = (Get-ItemProperty $k -ErrorAction SilentlyContinue).InstallPath
        if ($v) { $v = $v.TrimEnd('\'); $try += ($v -replace '\\[^\\]+$', '\_forever_'), "$v\_forever_" }
    }
    foreach ($d in (Get-PSDrive -PSProvider FileSystem | Where-Object Free)) {
        foreach ($p in 'World of Warcraft', 'Program Files (x86)\World of Warcraft', 'Program Files\World of Warcraft', 'Games\World of Warcraft', 'Blizzard\World of Warcraft') { $try += "$($d.Root)$p\_forever_" }
    }
    $try | Where-Object { Test-Path $_ } | Select-Object -First 1
}
# Which auction houses to fetch: the ones your characters used in the last three weeks. The addon notes them in its own saved file.
function Wanted($c) {
    $found = @{}; $limit = (Epoch) - 21 * 86400
    foreach ($s in (Get-ChildItem (Join-Path $c.game 'WTF\Account\*\SavedVariables\Stonks.lua') -ErrorAction SilentlyContinue)) {
        $t = [IO.File]::ReadAllText($s.FullName)
        $m = [regex]::Match($t, '\["want"\] = \{([^{}]*)\}')
        foreach ($w in [regex]::Matches($m.Groups[1].Value, '\["([ABDE]-(?:horde|alliance))"\] = (\d+)')) { if ([int64]$w.Groups[2].Value -gt $limit) { $found[$w.Groups[1].Value] = 1 } }
        $r = [regex]::Match($t, '\["region"\] = "(us|eu)"')
        if ($r.Success) { $c.region = $r.Groups[1].Value }
    }
    if ($found.Count) { return @($found.Keys | Sort-Object) }
    return @("$($c.set)-horde", "$($c.set)-alliance")
}
# WoW reads the list of an addon's files only when it starts, so a version with other files has to wait until it is closed.
function Running($c) { [bool](Get-Process -Name 'Wow*' -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path.StartsWith($c.game, 'OrdinalIgnoreCase') }) }
function UpdatePrices($c, $keys) {
    if (-not ('StonksFeed' -as [type])) { Add-Type -TypeDefinition $Code -ReferencedAssemblies System.Web.Extensions }
    $sets = (FetchText "$Site/houses?region=$($c.region)" | ConvertFrom-Json).sets
    $out = New-Object Text.StringBuilder
    [void]$out.Append("-- Written by the Stonks updater. Data by Umbral Market, https://umbralmarket.com/forever`nStonks_Prices = {tool=$Tool,region=`"$($c.region)`",houses={`n")
    $good = 0
    foreach ($key in $keys) {
        $new = $false
        $kept = Join-Path $Here "prices-$($c.region)-$key.lua"          # the last good answer, in case one fails
        try {
        $set, $side = $key -split '-'
        $id = ($sets | Where-Object set -eq $set).houses.$side
        if ($id -is [psobject] -and $id.house) { $id = $id.house } elseif ($id -is [psobject] -and $id.id) { $id = $id.id }
        if (-not $id) { throw 'no such auction house' }
        $items = FetchText "$Site/items?region=$($c.region)&set=$set&faction=$side"
        $old = Join-Path $Here "history-$($c.region)-$key.json"          # daily values: a few times a day is plenty
        if ((Test-Path $old) -and ((Get-Date) - (Get-Item $old).LastWriteTime).TotalHours -lt 5) { $hist = [IO.File]::ReadAllText($old) }
        else { $hist = FetchText "$Site/history?region=$($c.region)&house=$id"; $new = $true }
        $text = [StonksFeed]::House($items, $hist, $key)
        [IO.File]::WriteAllText($kept, $text)
        if ($new) { [IO.File]::WriteAllText($old, $hist) }
        } catch {
            Log "No new prices for ${key}: $($_.Exception.Message)"
            if (-not (Test-Path $kept)) { continue }
            $text = [IO.File]::ReadAllText($kept)
        }
        [void]$out.Append($text); $good++
    }
    if (-not $good) { throw 'no prices could be fetched' }
    [void]$out.Append("}}`n")
    $to = Join-Path $c.game 'Interface\AddOns\Stonks\Prices.lua'
    [IO.File]::WriteAllText("$to.tmp", $out.ToString(), (New-Object Text.UTF8Encoding $false))
    Move-Item "$to.tmp" $to -Force
    Log "Prices updated: $($keys -join ', ')"
}
function TocFiles($text) { (($text -split "`r?`n") | Where-Object { $_ -and $_ -notmatch '^\s*#' } | ForEach-Object { $_.Trim() }) -join '|' }
function TocVersion($text) { if ($text -match '(?m)^## Version:\s*([\d.]+)') { [version]$Matches[1] } else { [version]'0.0' } }
function UpdateAddon($c, $running) {
    $dir = Join-Path $c.game 'Interface\AddOns\Stonks'; $toc = Join-Path $dir 'Stonks.toc'
    $have = if (Test-Path $toc) { [IO.File]::ReadAllText($toc) } else { '' }
    $rel = FetchText "https://api.github.com/repos/$Repo/releases/latest" | ConvertFrom-Json
    if ($rel.tag_name -notmatch '^v(\d+(\.\d+)+)$' -or [version]$Matches[1] -le (TocVersion $have)) { return }
    $asset = $rel.assets | Where-Object name -eq 'Stonks.zip'
    if (-not $asset) { return }
    if (-not $asset.browser_download_url.StartsWith("https://github.com/$Repo/releases/download/")) { throw 'unexpected download address' }
    $bytes = Fetch $asset.browser_download_url
    $sum = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) -replace '-').ToLower()
    if ($asset.digest -and $asset.digest -ne "sha256:$sum") { throw 'the download does not match its checksum' }
    Add-Type -AssemblyName System.IO.Compression
    $zip = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(,$bytes)))
    $files = @{}
    foreach ($e in $zip.Entries) {
        if ($e.FullName.EndsWith('/')) { continue }
        # only addon files, only inside the addon's own folder
        if ($e.FullName -notmatch '^Stonks/([\w-]+/)?[\w.-]+\.(lua|toc|tga|ttf|txt|md)$' -or $e.FullName -match '\.\.') { throw "unexpected file in the download: $($e.FullName)" }
        $m = New-Object IO.MemoryStream; $s = $e.Open(); $s.CopyTo($m); $s.Close()
        $files[$e.FullName.Substring(7)] = $m.ToArray()
    }
    $new = [Text.Encoding]::UTF8.GetString($files['Stonks.toc'])
    if ($running -and $have -and (TocFiles $new) -ne (TocFiles $have)) { Log "Stonks $($rel.tag_name) is ready and goes in once WoW is closed"; return 'wait' }
    foreach ($n in $files.Keys) {
        if ($n -eq 'Stonks.toc') { continue }
        $to = Join-Path $dir $n
        if ($n -eq 'Prices.lua' -and (Test-Path $to)) { continue }
        [void](New-Item -ItemType Directory -Force (Split-Path -Parent $to))
        [IO.File]::WriteAllBytes($to, $files[$n])
    }
    [IO.File]::WriteAllBytes($toc, $files['Stonks.toc'])            # last, so a broken run is simply tried again
    Log "Stonks updated to $($rel.tag_name)"
}

# A small window with one button per realm type. Gives back 1 to 4, or nothing when it is closed.
function AskRealm {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [Windows.Forms.Application]::EnableVisualStyles()
    $f = New-Object Windows.Forms.Form
    $f.Text = 'Stonks'; $f.AutoScaleMode = 'Dpi'; $f.ClientSize = New-Object Drawing.Size(420, 236)
    $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.TopMost = $true
    $f.BackColor = [Drawing.Color]::FromArgb(8, 20, 60); $f.ForeColor = [Drawing.Color]::White; $f.Font = New-Object Drawing.Font('Segoe UI', 11)
    $l = New-Object Windows.Forms.Label
    $l.Text = 'Which realm type do you play on?'; $l.Font = New-Object Drawing.Font('Segoe UI Semibold', 14); $l.SetBounds(20, 18, 380, 34); $f.Controls.Add($l)
    $names = 'PvP', 'PvE', 'Roleplay', 'Roleplay PvP'
    for ($i = 0; $i -lt 4; $i++) {
        $b = New-Object Windows.Forms.Button
        $b.Text = $names[$i]; $b.Tag = "$($i + 1)"; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.Cursor = 'Hand'
        $b.BackColor = [Drawing.Color]::FromArgb(29, 91, 224); $b.FlatAppearance.MouseOverBackColor = [Drawing.Color]::FromArgb(58, 118, 245)
        $b.SetBounds(20 + 194 * ($i % 2), 68 + 62 * [Math]::Floor($i / 2), 186, 54)
        $b.Add_Click({ $this.FindForm().Tag = $this.Tag; $this.FindForm().Close() })
        $f.Controls.Add($b)
    }
    $h = New-Object Windows.Forms.Label
    $h.Text = 'Play on more than one? Pick any. Stonks notices the others.'; $h.Font = New-Object Drawing.Font('Segoe UI', 9); $h.ForeColor = [Drawing.Color]::FromArgb(170, 190, 235); $h.SetBounds(20, 200, 380, 24); $f.Controls.Add($h)
    [void]$f.ShowDialog()
    $f.Tag
}

if ($Uninstall) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "The updater no longer runs. To remove the rest, delete '$HomeDir' and the Stonks folder in Interface\AddOns."
    return
}
if ($Install) {
    Write-Host "`n  STONKS`n  Auction house prices for WoW Forever. Data by Umbral Market, umbralmarket.com/forever`n"
    if (-not $Game) { $Game = FindGame }
    if (-not $Game) {
        Add-Type -AssemblyName System.Windows.Forms
        Write-Host '  WoW Forever was not found. Pick its _forever_ folder in the window that opens.'
        $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Pick the _forever_ folder inside World of Warcraft'
        if ($d.ShowDialog() -eq 'OK') { $Game = $d.SelectedPath }
    }
    if (-not $Game -or -not ((Test-Path "$Game\Interface") -or (Test-Path "$Game\Wow.exe"))) { Write-Host '  That is not a WoW Forever folder. Nothing was installed.'; return }
    Write-Host "  Found WoW Forever in $Game"
    $region = 'us'; $wtf = Join-Path $Game 'WTF\Config.wtf'
    if ((Test-Path $wtf) -and ([IO.File]::ReadAllText($wtf) -match 'SET portal "(\w+)"') -and $Matches[1] -eq 'EU') { $region = 'eu' }
    $sets = @{ '1' = 'A'; '2' = 'B'; '3' = 'D'; '4' = 'E' }
    if (-not $sets[$Realm]) { Write-Host '  Pick your realm type in the window that opens.'; $Realm = AskRealm }
    if (-not $sets[$Realm]) { Write-Host '  No realm type picked. Nothing was installed.'; return }
    [void](New-Item -ItemType Directory -Force $HomeDir)
    if ((Split-Path -Parent $MyInvocation.MyCommand.Path) -ne $HomeDir) { Copy-Item $MyInvocation.MyCommand.Path (Join-Path $HomeDir 'stonks.ps1') -Force }
    $c = [pscustomobject]@{ game = $Game; region = $region; set = $sets[$Realm]; prices = 0; addon = 0; keys = '' }
    SaveConfig $c
    Write-Host '  Getting the addon and the first prices. This takes about a minute.'
    $toc = Join-Path $Game 'Interface\AddOns\Stonks\Stonks.toc'
    try { if ((UpdateAddon $c (Running $c)) -eq 'wait') { Write-Host '  WoW is running. Close it and the new version goes in by itself within ten minutes.' } }
    catch { Log "  The addon could not be downloaded: $($_.Exception.Message)" }
    if (-not (Test-Path $toc)) { Write-Host '  Nothing was installed. Check your internet connection and run this again.'; return }
    try { $keys = Wanted $c; UpdatePrices $c $keys; $c.prices = Epoch; $c.keys = $keys -join ' '; SaveConfig $c }
    catch { Log "  No prices yet, the updater keeps trying: $($_.Exception.Message)" }
    if (-not $NoTask) {
        $arg = '--headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $HomeDir 'stonks.ps1')
        $act = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\conhost.exe" -Argument $arg
        $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes((Get-Random -Minimum 2 -Maximum 12)) -RepetitionInterval (New-TimeSpan -Minutes 10)
        $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
        [void](Register-ScheduledTask -TaskName $TaskName -Action $act -Trigger $trg -Settings $set -Description 'Keeps the WoW addon Stonks and its prices up to date' -Force)
    }
    Write-Host "`n  Done. Restart WoW if it is running, then type /stonks`n"
    return
}

try {
    $c = Get-Content $ConfigFile -Raw | ConvertFrom-Json
    if (-not (Test-Path (Join-Path $c.game 'Interface\AddOns\Stonks\Stonks.toc'))) { return }       # the addon was removed: leave it that way
    $running = Running $c
    $t = Epoch
    # a new version: looked for every 20 minutes. A bit less here, because Windows does not start this on the exact second
    if ($Now -or $t - $c.addon -ge 1140) {
        try { $wait = UpdateAddon $c $running } catch { Log "Addon update failed: $($_.Exception.Message)" }
        if ($wait -ne 'wait') { $c.addon = $t; SaveConfig $c }
    }
    $keys = Wanted $c
    # Umbral has new prices once an hour: fetch hourly while you play, every three hours otherwise
    if ($Now -or $t - $c.prices -ge $(if ($running) { 3300 } else { 10800 }) -or ($keys -join ' ') -ne $c.keys) {
        UpdatePrices $c $keys
        $c.prices = $t; $c.keys = $keys -join ' '; SaveConfig $c
    }
} catch { Log "Failed: $($_.Exception.Message)"; exit 1 }
