# Lance le jeu, et signale au club sur quelle machine l'envoyer.
#   .\outils\jouer.ps1                          cherche Godot tout seul
#   .\outils\jouer.ps1 C:\chemin\Godot.exe      si tu l'as ailleurs
#   setx GODOT C:\chemin\Godot.exe              une bonne fois pour toutes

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

if (-not $Godot) { $Godot = $env:GODOT }

if (-not $Godot) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $Godot = $cmd.Source }
}

if (-not $Godot) {
    # Godot ne s'installe pas, il se telecharge : chaque poste le laisse ou il veut
    # et le nom du fichier porte le numero de version. On cherche donc au motif dans
    # les endroits habituels, version la plus recente d'abord, plutot que des chemins
    # en dur qui ne valent que pour une machine.
    $dossiers = @(
        "$env:USERPROFILE\Downloads",
        "$env:USERPROFILE\Desktop",
        "$env:LOCALAPPDATA\Programs\Godot",
        "$env:ProgramFiles\Godot",
        (Split-Path -Parent $racine)
    )
    $Godot = $dossiers |
        Where-Object { Test-Path $_ } |
        ForEach-Object { Get-ChildItem -Path $_ -Filter "Godot*.exe" -File -Recurse -Depth 1 -ErrorAction SilentlyContinue } |
        Where-Object { $_.Name -notlike "*console*" } |
        Sort-Object Name -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}

if (-not $Godot) {
    Write-Host "Godot introuvable. Donne le chemin :"
    Write-Host "  .\outils\jouer.ps1 C:\chemin\vers\Godot.exe"
    Write-Host "ou une bonne fois pour toutes :"
    Write-Host "  setx GODOT C:\chemin\vers\Godot.exe"
    exit 1
}

Write-Host "Godot : $Godot"

& $Godot --path $racine
