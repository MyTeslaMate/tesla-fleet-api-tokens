# Select region
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "Tesla Fleet API - Token Generator" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

Write-Host "Please select your region:" -ForegroundColor Yellow
Write-Host "1 - North America / Asia-Pacific (excluding China)"
Write-Host "2 - Europe / Middle East / Africa"
Write-Host "3 - China"

$region = Read-Host -Prompt "Enter your choice (1, 2, or 3)"

switch ($region) {
    "1" {
        $fleetApiUrl = "https://fleet-api.prd.na.vn.cloud.tesla.com"
        $authUrl = "https://fleet-auth.prd.vn.cloud.tesla.com"
        $regionName = "North America / Asia-Pacific"
    }
    "2" {
        $fleetApiUrl = "https://fleet-api.prd.eu.vn.cloud.tesla.com"
        $authUrl = "https://fleet-auth.prd.vn.cloud.tesla.com"
        $regionName = "Europe / Middle East / Africa"
    }
    "3" {
        $fleetApiUrl = "https://fleet-api.prd.cn.vn.cloud.tesla.cn"
        $authUrl = "https://auth.tesla.cn"
        $regionName = "China"
    }
    default {
        Write-Host "Invalid choice. Please run the script again." -ForegroundColor Red
        exit 1
    }
}

Write-Host "`nSelected region: $regionName" -ForegroundColor Green

param (
    [Parameter(Mandatory=$true)]
    [string]$ApiDomain
)

$clientId = Read-Host -Prompt "Please paste the client_id"
$clientSecret = Read-Host -Prompt "Please paste the client_secret"

Write-Host "`n1 - Fetching Partner Token ($regionName)..." -ForegroundColor Cyan

$tokenParams = @{
    Uri         = "$authUrl/oauth2/v3/token"
    Method      = "Post"
    ContentType = "application/x-www-form-urlencoded"
    Body        = @{
        grant_type    = "client_credentials"
        client_id     = $clientId
        client_secret = $clientSecret
        scope         = "openid vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds"
        audience      = $fleetApiUrl
    }
}

$tokenResp = Invoke-RestMethod @tokenParams
$ACCESS_TOKEN = $tokenResp.access_token

Write-Host "2 - Registering Partner Account ($regionName)..." -ForegroundColor Cyan

$regBody = @{ domain = "app-$ApiDomain.myteslamate.com" } | ConvertTo-Json
$regParams = @{
    Uri         = "$fleetApiUrl/api/1/partner_accounts"
    Method      = "Post"
    Headers     = @{ Authorization = "Bearer $ACCESS_TOKEN" }
    ContentType = "application/json"
    Body        = $regBody
}

try {
    $regResp = Invoke-RestMethod @regParams
    Write-Host "Success: Application registered!" -ForegroundColor Green
} catch {
    Write-Host "Error during registration: $_" -ForegroundColor Red
    exit 1
}

Write-Host "`n3 - Please open this link in your browser and log in:" -ForegroundColor Yellow
$authorizationUrl = "$authUrl/oauth2/v3/authorize?client_id=$clientId&redirect_uri=https%3A%2F%2Fapp.myteslamate.com%2Fauth%2Ftesla%2Fuser%2Fcallback&scope=openid+offline_access+user_data+vehicle_device_data+vehicle_location+vehicle_cmds+vehicle_charging_cmds+energy_device_data+energy_cmds&response_type=code&prompt=login&state=$clientId"
Write-Host $authorizationUrl

$code = Read-Host -Prompt "`nPlease paste the code from the website"

Write-Host "`n4 - Generating final tokens..." -ForegroundColor Cyan

$finalParams = @{
    Uri         = "$authUrl/oauth2/v3/token"
    Method      = "Post"
    ContentType = "application/x-www-form-urlencoded"
    Body        = @{
        grant_type    = "authorization_code"
        client_id     = $clientId
        client_secret = $clientSecret
        code          = $code
        redirect_uri  = "https://app.myteslamate.com/auth/tesla/user/callback"
    }
}

$finalResp = Invoke-RestMethod @finalParams

Write-Host "`n--------------------------------------------" -ForegroundColor Green
Write-Host "YOUR TOKENS:"
Write-Host "Access: $($finalResp.access_token)"
Write-Host "Refresh: $($finalResp.refresh_token)"
Write-Host "--------------------------------------------"