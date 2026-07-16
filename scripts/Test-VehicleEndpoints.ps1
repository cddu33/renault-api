<#
.SYNOPSIS
    Exerce les commandes de la CLI renault-api listees dans l'issue
    https://github.com/hacf-fr/renault-api/issues/1747 (documentation d'un nouveau vehicule).

.DESCRIPTION
    Enchaine l'authentification, puis tous les endpoints "http get" en lecture, puis
    (en option, avec confirmation) les actions "http post" qui ont un effet reel sur
    le vehicule (demarrage de charge, klaxon, feux). Le resultat de chaque appel est
    affiche a l'ecran et enregistre dans un fichier journal a coller dans l'issue.

.PARAMETER AccountId
    Identifiant de compte Kamereon a utiliser. Si omis, la valeur deja stockee par
    "renault-api login" / "renault-api set" (ou une invite interactive) est utilisee.

.PARAMETER Vin
    VIN du vehicule a utiliser. Meme comportement par defaut que -AccountId.

.PARAMETER Install
    Installe/mets a jour "renault-api[cli]" via pip avant de continuer.

.PARAMETER Login
    Lance "renault-api login" (invite interactive pour user/mot de passe) avant les tests.

.PARAMETER IncludeActions
    Execute en plus les 3 commandes "http post" (demarrage de charge, feux, klaxon).
    Desactive par defaut car ces commandes ont un effet physique reel sur le vehicule.

.PARAMETER Force
    Avec -IncludeActions, ne pas demander de confirmation avant chaque action.

.PARAMETER LogPath
    Chemin du fichier journal genere. Par defaut : .\renault-api-test-<horodatage>.log

.EXAMPLE
    .\Test-VehicleEndpoints.ps1 -Install -Login

.EXAMPLE
    .\Test-VehicleEndpoints.ps1 -AccountId "abc123" -Vin "VF1XXXXXXXXXXXXXX" -IncludeActions
#>

[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string]$AccountId,
    [string]$Vin,
    [switch]$Install,
    [switch]$Login,
    [switch]$IncludeActions,
    [switch]$Force,
    [string]$LogPath = ".\renault-api-test-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
)

$ErrorActionPreference = 'Stop'
if ($Force) { $ConfirmPreference = 'None' }

$getEndpoints = [ordered]@{
    'alerts'                 = '/commerce/v1/accounts/{account_id}/kamereon/vehicles/{vin}/alerts'
    'battery-status'         = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v2/cars/{vin}/battery-status'
    'charge-history'         = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/charge-history'
    'charge-mode'            = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/charge-mode'
    'charge-schedule'        = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/charge-schedule'
    'charging-settings'      = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/charging-settings'
    'cockpit'                = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/cockpit'
    'hvac-history'           = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/hvac-history'
    'hvac-sessions'          = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/hvac-sessions'
    'hvac-settings'          = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/hvac-settings'
    'hvac-status'            = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/hvac-status'
    'location'               = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/location'
    'lock-status'            = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/lock-status'
    'notification-settings'  = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/notification-settings'
    'pressure'               = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/pressure'
    'res-state'              = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/res-state'
}

# JSON en guillemets simples : sous PowerShell, contrairement a bash, les " internes
# n'ont pas besoin d'etre echappees avec \" tant que la chaine globale est entre guillemets simples.
$postActions = [ordered]@{
    'charging-start'       = @{
        Endpoint = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/actions/charging-start'
        Body     = '{"data": {"type": "ChargingStart", "attributes": {"action": "start"}}}'
        Warning  = 'Va demarrer la charge du vehicule.'
    }
    'horn-lights (lights)' = @{
        Endpoint = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/actions/horn-lights'
        Body     = '{"data": {"type": "HornLights", "attributes": {"action": "start", "target": "lights"}}}'
        Warning  = 'Va faire clignoter les feux du vehicule.'
    }
    'horn-lights (horn)'   = @{
        Endpoint = '/commerce/v1/accounts/{account_id}/kamereon/kca/car-adapter/v1/cars/{vin}/actions/horn-lights'
        Body     = '{"data": {"type": "HornLights", "attributes": {"action": "start", "target": "horn"}}}'
        Warning  = 'Va faire klaxonner le vehicule.'
    }
}

$results = New-Object System.Collections.Generic.List[object]

function Write-Log {
    param([string]$Text)
    $Text | Tee-Object -FilePath $LogPath -Append | Out-Null
    Write-Host $Text
}

function Invoke-RenaultApi {
    param([Parameter(Mandatory)][string[]]$Arguments)

    Write-Log "`$ renault-api $($Arguments -join ' ')"
    $output = & renault-api @Arguments 2>&1 | Out-String
    $exitCode = $LASTEXITCODE
    Write-Log $output.TrimEnd()
    return [pscustomobject]@{
        Success = ($exitCode -eq 0)
        Output  = $output
    }
}

if (-not (Get-Command renault-api -ErrorAction SilentlyContinue) -and -not $Install) {
    throw "La commande 'renault-api' est introuvable. Relancez avec -Install, ou executez 'pip install renault-api[cli]' au prealable."
}

if ($Install) {
    Write-Log '=== Installation / mise a jour de renault-api[cli] ==='
    pip install --upgrade "renault-api[cli]" 2>&1 | Tee-Object -FilePath $LogPath -Append
}

if ($Login) {
    Write-Log '=== renault-api login ==='
    renault-api login
}

if ($AccountId -or $Vin) {
    $setArgs = @('set')
    if ($AccountId) { $setArgs += @('--account', $AccountId) }
    if ($Vin) { $setArgs += @('--vin', $Vin) }
    Invoke-RenaultApi -Arguments $setArgs | Out-Null
}

Write-Log '=== renault-api status ==='
renault-api status | Tee-Object -FilePath $LogPath -Append

Write-Log "`n=== Endpoints GET ($($getEndpoints.Count)) ==="
foreach ($name in $getEndpoints.Keys) {
    $result = Invoke-RenaultApi -Arguments @('http', 'get', $getEndpoints[$name])
    $results.Add([pscustomobject]@{
        Type     = 'GET'
        Endpoint = $name
        Success  = $result.Success
    })
    Write-Log ''
}

if ($IncludeActions) {
    Write-Log "`n=== Actions POST ($($postActions.Count)) ==="
    foreach ($name in $postActions.Keys) {
        $action = $postActions[$name]
        $proceed = $PSCmdlet.ShouldProcess($name, $action.Warning)
        if (-not $proceed) {
            Write-Log "Ignore : $name (non confirme)"
            $results.Add([pscustomobject]@{ Type = 'POST'; Endpoint = $name; Success = $null })
            continue
        }
        $result = Invoke-RenaultApi -Arguments @('--log', 'http', 'post', $action.Endpoint, $action.Body)
        $results.Add([pscustomobject]@{
            Type     = 'POST'
            Endpoint = $name
            Success  = $result.Success
        })
        Write-Log ''
    }
}
else {
    Write-Log "`n(Actions POST ignorees : relancer avec -IncludeActions pour les tester.)"
}

Write-Log "`n=== Resume ==="
$summary = $results | Format-Table -Property Type, Endpoint, Success | Out-String -Width 200
Write-Log $summary
Write-Log "Journal complet enregistre dans : $LogPath"
