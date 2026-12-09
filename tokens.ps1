<#
    Tesla Fleet API token generator for MyTeslaMate (Windows PowerShell 5.1 / PowerShell 7+).

    Usage:
      .\tokens.ps1 [[-ApiDomain] <domain>] [[-Region] <na|eu|cn>]

      ApiDomain  Your MyTeslaMate domain id (e.g. 12345). "app-12345.myteslamate.com"
                 or a full URL are accepted as well. Prompted for when omitted.
      Region     na | eu | cn. Prompted for when omitted.

    One-liner:
      iex "& { $(iwr -UseBasicParsing https://raw.githubusercontent.com/MyTeslaMate/tesla-fleet-api-tokens/refs/heads/main/tokens.ps1) } 12345 eu"

    All requests use Invoke-RestMethod instead of curl.exe, so the JSON body is
    built by PowerShell itself and no quote escaping is involved. This keeps the
    script working in Windows Terminal / PowerShell 7.3+, where native argument
    passing changed and the old curl.exe escaping broke the "domain" parameter.

    The script never calls "exit": when it runs through "iex", exit would close
    the whole PowerShell window and hide the error message.
#>
param (
    [string]$ApiDomain,
    [string]$Region
)

$RedirectUri   = "https://app.myteslamate.com/auth/tesla/user/callback"
$PartnerScopes = "openid vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds"
$UserScopes    = "openid offline_access user_data vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds"

$Regions = @{
    na = @{ Name = "North America / Asia-Pacific";  FleetApiUrl = "https://fleet-api.prd.na.vn.cloud.tesla.com"; AuthUrl = "https://fleet-auth.prd.vn.cloud.tesla.com" }
    eu = @{ Name = "Europe / Middle East / Africa"; FleetApiUrl = "https://fleet-api.prd.eu.vn.cloud.tesla.com"; AuthUrl = "https://fleet-auth.prd.vn.cloud.tesla.com" }
    cn = @{ Name = "China";                         FleetApiUrl = "https://fleet-api.prd.cn.vn.cloud.tesla.cn";  AuthUrl = "https://auth.tesla.cn" }
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

function Write-Step([string]$Text)    { Write-Host $Text -ForegroundColor Cyan }
function Write-Success([string]$Text) { Write-Host $Text -ForegroundColor Green }

function Read-Value([string]$Prompt) {
    $value = Read-Host -Prompt $Prompt
    if ($null -eq $value) { return "" }
    return $value.Trim()
}

# Accepts "12345", "app-12345.myteslamate.com" or "https://app-12345.myteslamate.com/".
function ConvertTo-DomainId([string]$Value) {
    $d = $Value.Trim().ToLowerInvariant()
    $d = $d -replace '^https?://', ''
    $d = ($d -split '/')[0]
    $d = $d -replace '\.myteslamate\.com$', ''
    $d = $d -replace '^app-', ''
    return $d
}

# Accepts "1"/"na", "2"/"eu", "3"/"cn" (case-insensitive).
function ConvertTo-RegionKey([string]$Value) {
    switch ($Value.Trim().ToLowerInvariant()) {
        { $_ -in "1", "na" } { return "na" }
        { $_ -in "2", "eu" } { return "eu" }
        { $_ -in "3", "cn" } { return "cn" }
    }
    return ""
}

# Accepts the bare code or a full callback URL containing "code=...".
function Get-AuthCode([string]$Value) {
    if ($Value -match 'code=([^&]+)') { return $Matches[1] }
    return $Value
}

# Runs Invoke-RestMethod and turns HTTP errors into a readable message,
# including Tesla's response body.
function Invoke-Tesla([hashtable]$Request, [string]$ErrorText) {
    try {
        return Invoke-RestMethod @Request
    } catch {
        $detail = $_.ErrorDetails.Message
        if (-not $detail) { $detail = $_.Exception.Message }
        throw "$ErrorText`n$detail"
    }
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

function Invoke-TokenGenerator {
    # Windows PowerShell 5.1 may not enable TLS 1.2 by default.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host " Tesla Fleet API - Token Generator"       -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""

    # Region
    $regionKey = ConvertTo-RegionKey "$Region"
    if (-not $regionKey) {
        Write-Host "Select the region of your Tesla account:" -ForegroundColor Yellow
        Write-Host "  1 - North America / Asia-Pacific (excluding China)"
        Write-Host "  2 - Europe / Middle East / Africa"
        Write-Host "  3 - China"
        $regionKey = ConvertTo-RegionKey (Read-Value "Your choice (1, 2 or 3)")
        if (-not $regionKey) { throw "Invalid region. Please choose 1, 2 or 3." }
    }
    $r = $Regions[$regionKey]
    Write-Success "Region: $($r.Name)"
    Write-Host ""

    # Domain
    $domainId = ConvertTo-DomainId "$ApiDomain"
    if (-not $domainId) {
        $domainId = ConvertTo-DomainId (Read-Value "Your MyTeslaMate domain id (e.g. 12345)")
    }
    if ($domainId -notmatch '^[a-z0-9-]+$') { throw "Invalid MyTeslaMate domain: '$domainId'." }
    $appDomain = "app-$domainId.myteslamate.com"
    Write-Success "Domain: $appDomain"
    Write-Host ""

    # Credentials
    $clientId = Read-Value "Paste the client_id of your Tesla application"
    if (-not $clientId) { throw "client_id must not be empty." }
    $clientSecret = Read-Value "Paste the client_secret of your Tesla application"
    if (-not $clientSecret) { throw "client_secret must not be empty." }
    Write-Host ""

    # 1 - Partner token
    Write-Step "1 - Requesting a partner token..."
    $partner = Invoke-Tesla -ErrorText "Could not get a partner token. Check client_id and client_secret." -Request @{
        Uri         = "$($r.AuthUrl)/oauth2/v3/token"
        Method      = "Post"
        ContentType = "application/x-www-form-urlencoded"
        Body        = @{
            grant_type    = "client_credentials"
            client_id     = $clientId
            client_secret = $clientSecret
            scope         = $PartnerScopes
            audience      = $r.FleetApiUrl
        }
    }
    if (-not $partner.access_token) { throw "Could not get a partner token: the response contains no access_token." }

    # 2 - Partner account registration
    Write-Step "2 - Registering $appDomain in region $($r.Name)..."
    $null = Invoke-Tesla -ErrorText "Could not register your application." -Request @{
        Uri         = "$($r.FleetApiUrl)/api/1/partner_accounts"
        Method      = "Post"
        Headers     = @{ Authorization = "Bearer $($partner.access_token)" }
        ContentType = "application/json"
        Body        = (@{ domain = $appDomain } | ConvertTo-Json -Compress)
    }

    # 3 - User authorization
    $authorizeUrl = "$($r.AuthUrl)/oauth2/v3/authorize?response_type=code" +
        "&client_id=$([Uri]::EscapeDataString($clientId))" +
        "&redirect_uri=$([Uri]::EscapeDataString($RedirectUri))" +
        "&scope=$($UserScopes -replace ' ', '+')" +
        "&prompt=login" +
        "&state=$([Uri]::EscapeDataString($clientId))"

    Write-Host ""
    Write-Step "3 - Open this link, log in with your Tesla account and copy the code shown on MyTeslaMate:"
    Write-Host ""
    Write-Success $authorizeUrl
    Write-Host ""
    $code = Get-AuthCode (Read-Value "Paste the code")
    if (-not $code) { throw "The code must not be empty." }
    Write-Host ""

    # 4 - Token exchange
    Write-Step "4 - Generating your tokens..."
    $tokens = Invoke-Tesla -ErrorText "Could not generate your tokens. The code is single-use and expires quickly, so run the script again if needed." -Request @{
        Uri         = "$($r.AuthUrl)/oauth2/v3/token"
        Method      = "Post"
        ContentType = "application/x-www-form-urlencoded"
        Body        = @{
            grant_type    = "authorization_code"
            client_id     = $clientId
            client_secret = $clientSecret
            code          = $code
            audience      = $r.FleetApiUrl
            redirect_uri  = $RedirectUri
        }
    }
    if (-not $tokens.access_token) { throw "Could not generate your tokens: the response contains no access_token." }

    Write-Host ""
    Write-Host "--------------------------------------------"
    Write-Success "Your Tesla Fleet API tokens ($($r.Name)):"
    Write-Host "--------------------------------------------"
    Write-Host "access_token:  $($tokens.access_token)"
    Write-Host "refresh_token: $($tokens.refresh_token)"
    Write-Host ""
    Write-Host "Fleet API base URL for your region: $($r.FleetApiUrl)"
}

try {
    Invoke-TokenGenerator
} catch {
    Write-Host ""
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
}
