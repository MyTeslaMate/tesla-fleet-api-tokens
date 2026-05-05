#!/bin/bash

echo "========================================"
echo "Tesla Fleet API - Token Generator"
echo "========================================"
echo ""
echo "Please select your region:"
echo "1 - North America / Asia-Pacific (excluding China)"
echo "2 - Europe / Middle East / Africa"
echo "3 - China"

read -p "Enter your choice (1, 2, or 3): " region </dev/tty
echo

case $region in
    1)
        FLEET_API_URL="https://fleet-api.prd.na.vn.cloud.tesla.com"
        AUTH_URL="https://fleet-auth.prd.vn.cloud.tesla.com"
        REGION_NAME="North America / Asia-Pacific"
        ;;
    2)
        FLEET_API_URL="https://fleet-api.prd.eu.vn.cloud.tesla.com"
        AUTH_URL="https://fleet-auth.prd.vn.cloud.tesla.com"
        REGION_NAME="Europe / Middle East / Africa"
        ;;
    3)
        FLEET_API_URL="https://fleet-api.prd.cn.vn.cloud.tesla.cn"
        AUTH_URL="https://auth.tesla.cn"
        REGION_NAME="China"
        ;;
    *)
        echo -e "\033[1;31mInvalid choice. Please run the script again.\033[0m"
        exit 1
        ;;
esac

echo -e "\033[1;32mSelected region: $REGION_NAME\033[0m"
echo ""

read -p "Please enter the API_DOMAIN (e.g., myteslamate): " API_DOMAIN </dev/tty

if [ -z "$API_DOMAIN" ]; then
    echo -e "\033[1;31mError: API_DOMAIN cannot be empty.\033[0m"
    exit 1
fi

read -p "Please paste the client_id of your Tesla application: " clientId </dev/tty
echo
read -p "Please paste the client_secret of your Tesla application: " clientSecret </dev/tty
echo

echo -e "\033[1;34m1 - Fetching Partner Token ($REGION_NAME)...\033[0m"

response=$(curl --request POST -s \
    --header "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=client_credentials" \
    --data-urlencode "client_id=$clientId" \
    --data-urlencode "client_secret=$clientSecret" \
    --data-urlencode "scope=openid vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds energy_device_data energy_cmds" \
    --data-urlencode "audience=$FLEET_API_URL" \
    "$AUTH_URL/oauth2/v3/token")

token=$(echo "$response" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')

if [ -z "$token" ] || [ "$token" = "null" ]; then
    echo "\033[1;31mError, your access token is empty. Here is the error detail:\033[0m"
    echo "$response"
    exit 1
fi

echo -e "\033[1;34m2 - Register your Tesla application in $REGION_NAME...\033[0m"

response=$(curl --request POST -s \
    --header "Content-Type: application/json" \
    --header "Authorization: Bearer $token" \
    --data "{ \"domain\": \"app-$API_DOMAIN.myteslamate.com\" }" \
    "$FLEET_API_URL/api/1/partner_accounts")

error=$(echo "$response" | sed -n 's/.*"error":"\([^"]*\)".*/\1/p')

if [ ! -z "$error" ] && [ "$error" != "null" ]; then
    echo -e "\033[1;31mError registering your application. Here is the error detail:\033[0m"
    echo "$response"
    exit 1
fi

echo -e "\033[1;34m3 - Last step, click now on this link to log in and copy/paste the code needed to complete tokens generation:\033[0m"
echo ""
echo -e "\033[1;32m$AUTH_URL/oauth2/v3/authorize?client_id=$clientId&redirect_uri=https%3A%2F%2Fapp.myteslamate.com%2Fauth%2Ftesla%2Fuser%2Fcallback&scope=openid+offline_access+user_data+vehicle_device_data+vehicle_location+vehicle_cmds+vehicle_charging_cmds+energy_device_data+energy_cmds&response_type=code&prompt=login&state=$clientId\033[0m"
echo ""
read -p "Please paste the code displayed on MyTeslamate after Tesla login: " code </dev/tty
echo

response=$(curl -s -X POST \
    -H "Content-Type: application/x-www-form-urlencoded" \
    --data-urlencode "grant_type=authorization_code" \
    --data-urlencode "client_id=$clientId" \
    --data-urlencode "client_secret=$clientSecret" \
    --data-urlencode "code=$code" \
    --data-urlencode "redirect_uri=https://app.myteslamate.com/auth/tesla/user/callback" \
    "$AUTH_URL/oauth2/v3/token")

error=$(echo "$response" | grep "error")
if [ ! -z "$error" ] && [ "$error" != "null" ]; then
    echo -e "\033[1;31mError logging into your application. Here is the error detail:\033[0m"
    echo "$error"
    exit 1
fi

echo -e "\033[1;34m4 - Your Tesla API access and refresh tokens:\033[0m"
access_token=$(echo "$response" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')
refresh_token=$(echo "$response" | sed -n 's/.*"refresh_token":"\([^"]*\)".*/\1/p')
echo -e "\033[1;32maccess_token:\033[0m $access_token"
echo -e "\033[1;32mrefresh_token:\033[0m $refresh_token"
