# Tesla Tokens Generator for Tesla Fleet API

## Description
This project offers streamlined scripts to generate access/refresh tokens from your own [Tesla Application API](https://developer.tesla.com/docs/fleet-api).

Ideal for generating tokens compatible with TeslaMate, evcc, or similar applications. These scripts are crafted for effortless execution on multiple operating systems, including Windows, Linux, and macOS.

## Prerequisites

Before using the scripts, you need to create an account on [MyTeslaMate](https://app.myteslamate.com/) and go to the [Tesla API section](https://app.myteslamate.com/tesla) to setup your own Tesla API Application.

Attention, the domain parameter depends on your user, so it is important to copy the customized installation script from the [Tesla API section](https://app.myteslamate.com/tesla) of your MyTeslaMate account.

## Usage

Both scripts take two optional arguments:

| Argument | Description |
| --- | --- |
| `DOMAIN` | Your MyTeslaMate domain id, e.g. `12345` (`app-12345.myteslamate.com` is accepted as well). |
| `REGION` | Region of your Tesla account: `na` (North America / Asia-Pacific), `eu` (Europe / Middle East / Africa) or `cn` (China). |

If an argument is omitted, the script asks for it. The script then asks for the `client_id` and `client_secret` of your Tesla application, registers your application in the selected region and prints a Tesla login link. After logging in, paste the code shown on MyTeslaMate (or the whole callback URL) to get your tokens.

### Windows
To execute the script on Windows, use the following command in PowerShell (Windows PowerShell 5.1 or PowerShell 7, e.g. in Windows Terminal):

```powershell
iex "& { $(iwr -UseBasicParsing https://raw.githubusercontent.com/MyTeslaMate/tesla-fleet-api-tokens/refs/heads/main/tokens.ps1) } REPLACE_WITH_YOUR_CUSTOM_DOMAIN eu"
```

### MacOs or Linux
To run the script on Linux, use the following command in your terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/MyTeslaMate/tesla-fleet-api-tokens/refs/heads/main/tokens.sh | bash -s -- REPLACE_WITH_YOUR_CUSTOM_DOMAIN eu
```

Replace `eu` with your region, or leave it out to choose it interactively.


## License
This project is licensed under the MIT License. See the [`LICENSE`](LICENCE.md) file for more details.
