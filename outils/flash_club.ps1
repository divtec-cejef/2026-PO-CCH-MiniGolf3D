# Installe le firmware sur le M5StickS3 et le rend autonome : le club redemarre
# seul a l'allumage, sans PC ni cable.
#   .\outils\flash_club.ps1

$racine = Split-Path -Parent $PSScriptRoot

python -m pip install --quiet mpremote

python -m mpremote resume fs cp "$racine\firmware\club.py" :club.py
if (-not $?) {
    Write-Host "Stick introuvable ou port occupe : fermer l'onglet UIFlow2, il gardait le port."
    exit 1
}

# main.py est lu au demarrage : c'est lui qui lance club.py sans le PC
python -m mpremote resume fs cp "$racine\firmware\main.py" :main.py

# boot_option 2 = connecter le WiFi puis lancer main.py. Par defaut UIFlow2 est
# sur 1, qui s'arrete au menu de demarrage et n'execute jamais main.py.
python -m mpremote resume exec "import esp32; nvs = esp32.NVS('uiflow'); nvs.set_u8('boot_option', 2); nvs.commit(); print('boot_option = 2')"

python -m mpremote resume reset

Write-Host ""
Write-Host "Club installe. Il redemarre : tenir le club en position de jeu"
Write-Host "pendant le compte a rebours affiche a l'ecran."
Write-Host "Pour revenir au menu UIFlow2 : maintenir BtnA pendant l'allumage."
