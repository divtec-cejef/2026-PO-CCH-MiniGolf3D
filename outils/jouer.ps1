# Lance le jeu, et signale au club sur quelle machine l'envoyer.
#   .\outils\jouer.ps1                          cherche Godot tout seul
#   .\outils\jouer.ps1 C:\chemin\Godot.exe      si tu l'as ailleurs

param([string]$Godot)

$racine = Split-Path -Parent $PSScriptRoot

# quelle carte reseau mene au reseau local : la machine peut en avoir plusieurs
# (adaptateurs VMware) et l'annonce partirait sinon sur la mauvaise
$sonde = New-Object System.Net.Sockets.UdpClient
$sonde.Connect("8.8.8.8", 1)
$local = $sonde.Client.LocalEndPoint.Address.ToString()
$sonde.Close()

$udp = New-Object System.Net.Sockets.UdpClient (New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Parse($local)), 0)
$udp.EnableBroadcast = $true
$octets = [Text.Encoding]::UTF8.GetBytes("pc")
$diffusion = $local -replace '\.\d+$', '.255'
# trois fois : le club ne guette les ordres que cinq fois par seconde
1..3 | ForEach-Object { $udp.Send($octets, $octets.Length, $diffusion, 4211) | Out-Null; Start-Sleep -Milliseconds 120 }
$udp.Close()
Write-Host "club prevenu : les mesures arrivent sur $local"

if (-not $Godot) {
    $candidats = @()
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $candidats += $cmd.Source }
    $candidats += "$env:USERPROFILE\Downloads\Godot_v4.7.1-stable_win64.exe"
    $candidats += "$env:LOCALAPPDATA\Programs\Godot\Godot.exe"
    $Godot = $candidats | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}

if (-not $Godot) {
    Write-Host "Godot introuvable. Donne le chemin :"
    Write-Host "  .\outils\jouer.ps1 C:\chemin\vers\Godot.exe"
    exit 1
}

& $Godot --path $racine
