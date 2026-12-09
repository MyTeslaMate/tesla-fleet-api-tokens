#!/usr/bin/env bash
#
# Tesla Fleet API token generator for MyTeslaMate (macOS / Linux).
#
# Usage:
#   tokens.sh [DOMAIN] [REGION]
#
#   DOMAIN  Your MyTeslaMate domain id (e.g. 12345). "app-12345.myteslamate.com"
#           or a full URL are accepted as well. Prompted for when omitted.
#   REGION  na | eu | cn. Prompted for when omitted.
#
# Example:
#   curl -fsSL https://raw.githubusercontent.com/MyTeslaMate/tesla-fleet-api-tokens/refs/heads/main/tokens.sh | bash -s -- 12345 eu

set -u

REDIRECT_URI="https://app.myteslamate.com/auth/tesla/user/callback"
PARTNER_SCOPES="openid vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds"
USER_SCOPES="openid offline_access user_data vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

info()    { printf '\033[1;34m%s\033[0m\n' "$*"; }
success() { printf '\033[1;32m%s\033[0m\n' "$*"; }
fail() {
    printf '\033[1;31mError: %s\033[0m\n' "$1" >&2
    [ -n "${2:-}" ] && printf '%s\n' "$2" >&2
    exit 1
}

# Strip surrounding whitespace (including the \r of Windows-style pastes).
trim() {
    local s="${1//$'\r'/}"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

# Read user input from the terminal, so it also works with "curl ... | bash".
ask() {
    local answer
    read -r -p "$1" answer </dev/tty || fail "Cannot read input from the terminal."
    trim "$answer"
}

# Extract a string field from a flat JSON response without needing jq.
json_field() {
    printf '%s' "$2" | tr -d '\n' | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p"
}

# POST with curl; sets HTTP_STATUS and HTTP_BODY.
post() {
    local output
    output=$(curl -sS -X POST -w '\n%{http_code}' "$@") || fail "Request to Tesla failed (network error)."
    HTTP_STATUS="${output##*$'\n'}"
    HTTP_BODY="${output%$'\n'*}"
}

# Accepts "12345", "app-12345.myteslamate.com" or "https://app-12345.myteslamate.com/".
normalize_domain() {
    local d
    d=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    d="${d#http://}"
    d="${d#https://}"
    d="${d%%/*}"
    d="${d%.myteslamate.com}"
    d="${d#app-}"
    printf '%s' "$d"
}

# Accepts "1"/"na", "2"/"eu", "3"/"cn" (case-insensitive).
normalize_region() {
    case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
        1|na) printf 'na' ;;
        2|eu) printf 'eu' ;;
        3|cn) printf 'cn' ;;
    esac
}

# Accepts the bare code or a full callback URL containing "code=...".
extract_code() {
    local c="$1"
    if [[ "$c" == *"code="* ]]; then
        c="${c#*code=}"
        c="${c%%&*}"
    fi
    printf '%s' "$c"
}

# ---------------------------------------------------------------------------
# Inputs
# ---------------------------------------------------------------------------

command -v curl >/dev/null 2>&1 || fail "curl is required but not installed."

echo "========================================"
echo " Tesla Fleet API - Token Generator"
echo "========================================"
echo

REGION=$(normalize_region "$(trim "${2:-}")")
if [ -z "$REGION" ]; then
    echo "Select the region of your Tesla account:"
    echo "  1 - North America / Asia-Pacific (excluding China)"
    echo "  2 - Europe / Middle East / Africa"
    echo "  3 - China"
    REGION=$(normalize_region "$(ask "Your choice (1, 2 or 3): ")")
    [ -n "$REGION" ] || fail "Invalid region. Please choose 1, 2 or 3."
fi

case "$REGION" in
    na)
        REGION_NAME="North America / Asia-Pacific"
        FLEET_API_URL="https://fleet-api.prd.na.vn.cloud.tesla.com"
        AUTH_URL="https://fleet-auth.prd.vn.cloud.tesla.com"
        ;;
    eu)
        REGION_NAME="Europe / Middle East / Africa"
        FLEET_API_URL="https://fleet-api.prd.eu.vn.cloud.tesla.com"
        AUTH_URL="https://fleet-auth.prd.vn.cloud.tesla.com"
        ;;
    cn)
        REGION_NAME="China"
        FLEET_API_URL="https://fleet-api.prd.cn.vn.cloud.tesla.cn"
        AUTH_URL="https://auth.tesla.cn"
        ;;
esac
success "Region: $REGION_NAME"
echo

DOMAIN_ID=$(normalize_domain "$(trim "${1:-}")")
if [ -z "$DOMAIN_ID" ]; then
    DOMAIN_ID=$(normalize_domain "$(ask "Your MyTeslaMate domain id (e.g. 12345): ")")
fi
[[ "$DOMAIN_ID" =~ ^[a-z0-9-]+$ ]] || fail "Invalid MyTeslaMate domain: '$DOMAIN_ID'."
APP_DOMAIN="app-$DOMAIN_ID.myteslamate.com"
success "Domain: $APP_DOMAIN"
echo

CLIENT_ID=$(ask "Paste the client_id of your Tesla application: ")
[ -n "$CLIENT_ID" ] || fail "client_id must not be empty."
CLIENT_SECRET=$(ask "Paste the client_secret of your Tesla application: ")
[ -n "$CLIENT_SECRET" ] || fail "client_secret must not be empty."
echo

# ---------------------------------------------------------------------------
# 1 - Partner token
# ---------------------------------------------------------------------------

info "1 - Requesting a partner token..."
post -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=client_credentials" \
    --data-urlencode "client_id=$CLIENT_ID" \
    --data-urlencode "client_secret=$CLIENT_SECRET" \
    --data-urlencode "scope=$PARTNER_SCOPES" \
    --data-urlencode "audience=$FLEET_API_URL" \
    "$AUTH_URL/oauth2/v3/token"

PARTNER_TOKEN=$(json_field access_token "$HTTP_BODY")
[ "$HTTP_STATUS" = "200" ] && [ -n "$PARTNER_TOKEN" ] \
    || fail "Could not get a partner token (HTTP $HTTP_STATUS). Check client_id and client_secret." "$HTTP_BODY"

# ---------------------------------------------------------------------------
# 2 - Partner account registration
# ---------------------------------------------------------------------------

info "2 - Registering $APP_DOMAIN in region $REGION_NAME..."
post -H "Content-Type: application/json" \
    -H "Authorization: Bearer $PARTNER_TOKEN" \
    --data "{\"domain\":\"$APP_DOMAIN\"}" \
    "$FLEET_API_URL/api/1/partner_accounts"

[ "$HTTP_STATUS" = "200" ] || fail "Could not register your application (HTTP $HTTP_STATUS)." "$HTTP_BODY"

# ---------------------------------------------------------------------------
# 3 - User authorization
# ---------------------------------------------------------------------------

AUTHORIZE_URL="$AUTH_URL/oauth2/v3/authorize?response_type=code&client_id=$CLIENT_ID&redirect_uri=https%3A%2F%2Fapp.myteslamate.com%2Fauth%2Ftesla%2Fuser%2Fcallback&scope=${USER_SCOPES// /+}&prompt=login&state=$CLIENT_ID"

echo
info "3 - Open this link, log in with your Tesla account and copy the code shown on MyTeslaMate:"
echo
success "$AUTHORIZE_URL"
echo
CODE=$(extract_code "$(ask "Paste the code: ")")
[ -n "$CODE" ] || fail "The code must not be empty."
echo

# ---------------------------------------------------------------------------
# 4 - Token exchange
# ---------------------------------------------------------------------------

info "4 - Generating your tokens..."
post -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=authorization_code" \
    --data-urlencode "client_id=$CLIENT_ID" \
    --data-urlencode "client_secret=$CLIENT_SECRET" \
    --data-urlencode "code=$CODE" \
    --data-urlencode "audience=$FLEET_API_URL" \
    --data-urlencode "redirect_uri=$REDIRECT_URI" \
    "$AUTH_URL/oauth2/v3/token"

ACCESS_TOKEN=$(json_field access_token "$HTTP_BODY")
REFRESH_TOKEN=$(json_field refresh_token "$HTTP_BODY")
[ "$HTTP_STATUS" = "200" ] && [ -n "$ACCESS_TOKEN" ] \
    || fail "Could not generate your tokens (HTTP $HTTP_STATUS). The code is single-use and expires quickly, so run the script again if needed." "$HTTP_BODY"

echo
echo "--------------------------------------------"
success "Your Tesla Fleet API tokens ($REGION_NAME):"
echo "--------------------------------------------"
printf '\033[1;32maccess_token:\033[0m  %s\n' "$ACCESS_TOKEN"
printf '\033[1;32mrefresh_token:\033[0m %s\n' "$REFRESH_TOKEN"
echo
echo "Fleet API base URL for your region: $FLEET_API_URL"
