# Preset buttons for a Dayton Audio AERO speaker (LinkPlay A28, firmware 3.6.4009).
#   .\aero-preset.ps1 list                                     show each preset and whether it is ready
#   .\aero-preset.ps1 restore                                  refill presets after the speaker lost power
#   .\aero-preset.ps1 set -Slot 5 -Name "WXYZ" -Url "http://..."   change a preset
#   .\aero-preset.ps1 play -Slot 1                             same as pressing the button
#
# The speaker permanently stores the stream address of ONE preset only: the lowest-numbered one here.
# The others work until it loses power, then need "restore". Stations are kept in aero-stations.json.
param(
    [Parameter(Mandatory)][ValidateSet('list', 'restore', 'set', 'play')][string]$Action,
    [ValidateRange(1, 6)][int]$Slot,
    [string]$Name,
    [string]$Url,
    [string]$Speaker = '192.168.1.38'
)
$ErrorActionPreference = 'Stop'
$service = 'urn:schemas-wiimu-com:service:PlayQueue:1'
$stationFile = Join-Path $PSScriptRoot 'aero-stations.json'

function ConvertTo-XmlText([string]$Text) { [Security.SecurityElement]::Escape($Text) }

function Invoke-PlayQueue([string]$Command, [string]$ArgName, [string]$ArgValue) {
    $arg = if ($ArgName) { "<$ArgName>$(ConvertTo-XmlText $ArgValue)</$ArgName>" } else { '' }
    $body = '<?xml version="1.0" encoding="utf-8"?>' +
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">' +
        "<s:Body><u:$Command xmlns:u=`"$service`">$arg</u:$Command></s:Body></s:Envelope>"
    $r = Invoke-WebRequest -UseBasicParsing -Method Post -TimeoutSec 15 `
        -Uri "http://${Speaker}:49152/upnp/control/PlayQueue1" `
        -ContentType 'text/xml; charset="utf-8"' `
        -Headers @{ SOAPACTION = "`"$service#$Command`"" } `
        -Body ([Text.Encoding]::UTF8.GetBytes($body))
    $text = if ($r.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($r.Content) } else { $r.Content }
    $node = ([xml]$text).SelectSingleNode('//QueueContext')
    if ($node) { $node.InnerText }
}

function Get-Station {
    if (Test-Path $stationFile) {
        # Assign first: Windows PowerShell 5.1 emits a JSON array as a single object.
        $data = Get-Content $stationFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $data | ForEach-Object { $_ } | Sort-Object { [int]$_.Slot }
    }
}

function Get-KeyMap {
    $map = @{}
    $xml = [xml](Invoke-PlayQueue 'GetKeyMapping')
    foreach ($i in 1..6) {
        $node = $xml.SelectSingleNode("/KeyList/Key$i/Name")
        if ($node) { $map[$i] = $node.InnerText }
    }
    $map
}

# The stream address stored under a playlist name, or nothing if it is missing or was emptied.
function Get-StoredUrl([string]$Queue) {
    if (-not $Queue) { return }
    try { $xml = [xml](Invoke-PlayQueue 'BrowseQueue' 'QueueName' $Queue) } catch { return }
    $node = $xml.SelectSingleNode('/PlayList/Tracks/Track1/URL')
    if ($node) { $node.InnerText }
}

function New-Playlist([string]$Queue, [string]$Title, [string]$Address) {
    $n = ConvertTo-XmlText $Title
    $u = ConvertTo-XmlText $Address
    $didl = '<?xml version="1.0"?><DIDL-Lite xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" xmlns:song="www.wiimu.com/song/" xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/">' +
        "<upnp:class>object.item.audioItem.musicTrack</upnp:class><item><song:bitrate>0</song:bitrate><song:id>0</song:id><dc:title>$n</dc:title><upnp:artist>$n</upnp:artist><upnp:album></upnp:album>" +
        "<res protocolInfo=`"http-get:*:audio/mpeg:DLNA.ORG_PN=MP3;DLNA.ORG_OP=01;`" duration=`"0`">$u</res><upnp:albumArtURI></upnp:albumArtURI></item></DIDL-Lite>"
    '<?xml version="1.0"?>' +
    "<PlayList><ListName>$(ConvertTo-XmlText $Queue)</ListName><ListInfo><Radio>1</Radio><SourceName>CustomRadio</SourceName><PicUrl></PicUrl><TrackNumber>1</TrackNumber><SearchUrl></SearchUrl><Quality>0</Quality></ListInfo>" +
    "<Tracks><Track1><URL>$u</URL><Metadata>$(ConvertTo-XmlText $didl)</Metadata><Id>0</Id><Key></Key><Source>CustomRadio</Source></Track1></Tracks></PlayList>"
}

function Test-Ready($Stations) {
    $map = Get-KeyMap
    foreach ($s in $Stations) {
        if ((Get-StoredUrl $map[[int]$s.Slot]) -ne $s.Url) { return $false }
        if (($map[[int]$s.Slot] -replace '_#~.*$', '') -ne $s.Name) { return $false }
    }
    $true
}

function Restore-Preset {
    $stations = @(Get-Station)
    if (-not $stations) { throw "No stations found in $stationFile." }
    if (Test-Ready $stations) { 'All presets are already working.'; return }

    foreach ($old in (Get-KeyMap).Values) {
        try { $null = Invoke-PlayQueue 'DeleteQueue' 'QueueName' $old } catch { }
    }
    $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $names = @{}
    $command = 'CreateQueue'    # The only kind whose address survives a power-off, and only one can exist.
    foreach ($s in $stations) {
        $names[[int]$s.Slot] = '{0}_#~{1}' -f $s.Name, $stamp
        $null = Invoke-PlayQueue $command 'QueueContext' (New-Playlist $names[[int]$s.Slot] $s.Name $s.Url)
        $command = 'AppendQueue'
    }
    $keys = '<Key0></Key0>' + (-join (1..6 | ForEach-Object {
        if ($names[$_]) { "<Key$_><Name>$(ConvertTo-XmlText $names[$_])</Name><Source>CustomRadio</Source><PicUrl></PicUrl></Key$_>" }
        else { "<Key$_></Key$_>" }
    }))
    $null = Invoke-PlayQueue 'SetKeyMapping' 'QueueContext' ('<?xml version="1.0"?>' +
        "<KeyList><ListName>KeyMappingQueue</ListName><MaxNumber>7</MaxNumber>$keys</KeyList>")
    # Deleting any playlist appears to make the speaker write its playlists to permanent storage.
    $null = Invoke-PlayQueue 'AppendQueue' 'QueueContext' (New-Playlist 'Dummy' 'Dummy' $stations[0].Url)
    $null = Invoke-PlayQueue 'DeleteQueue' 'QueueName' 'Dummy'

    if (-not (Test-Ready $stations)) { throw 'The speaker accepted the commands but some presets are not ready.' }
    "Restored $($stations.Count) presets."
}

switch ($Action) {
    'list' {
        $map = Get-KeyMap
        foreach ($i in 1..6) {
            if (-not $map[$i]) { "Preset ${i}: (empty)"; continue }
            $state = if (Get-StoredUrl $map[$i]) { 'ready' } else { 'needs restore' }
            "Preset ${i}: $($map[$i] -replace '_#~.*$', '') ($state)"
        }
    }
    'restore' { Restore-Preset }
    'play' {
        if (-not $Slot) { throw 'Add -Slot with a number from 1 to 6.' }
        (Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 -Uri "http://$Speaker/httpapi.asp?command=MCUKeyShortClick:$Slot").Content
    }
    'set' {
        if (-not $Slot -or -not $Name -or -not $Url) { throw 'Add -Slot, -Name and -Url.' }
        $stations = @(Get-Station | Where-Object { [int]$_.Slot -ne $Slot }) +
            [pscustomobject]@{ Slot = $Slot; Name = $Name; Url = $Url }
        ConvertTo-Json @($stations | Sort-Object { [int]$_.Slot }) | Set-Content $stationFile -Encoding UTF8
        Restore-Preset
    }
}
