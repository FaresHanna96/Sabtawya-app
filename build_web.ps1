# Build and deploy sabtawya web app
# Run from project root: .\build_web.ps1
# -Force: every phone below this build must update before it can be used.
# -NoPush: do not send the "new version" notice to every user (send_update_push.ps1);
#          the Friday reminder is still pointed at this version.
param([switch]$Force, [switch]$NoPush)


$url = "https://fxclufgfkvfrhdleyndf.supabase.co"
$key = "sb_publishable_5j2lzDrUoKL3RUlJTIBoag_fU8ClIuT"

# Every release builds the APKs first, so the download page and the in-app
# update always get this build, never one left from the last release.
& "$PSScriptRoot\build_apk.ps1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# --no-web-resources-cdn: the drawing engine comes from our site, so app-sw.js
# can save it and the app opens without internet.
& "D:\dev\flutter\bin\flutter.bat" build web --release --no-web-resources-cdn `
    "--dart-define=SUPABASE_URL=$url" `
    "--dart-define=SUPABASE_ANON_KEY=$key"

if ($LASTEXITCODE -eq 0) {
    # The download page (apk.html) serves the APKs from the site itself, so
    # they ship with every deploy. Two APKs (see build_apk.ps1): the main arm64
    # one and one for old 32-bit phones. Both must be there, or a download
    # link would 404, so stop instead.
    foreach ($apk in "sabtawya.apk", "sabtawya-armv7.apk") {
        if (-not (Test-Path "$PSScriptRoot\$apk")) {
            Write-Error "$apk is missing from the project root: run build_apk.ps1 first."
            exit 1
        }
        Copy-Item "$PSScriptRoot\$apk" "build/web/$apk" -Force
    }

    # The APKs must be this pubspec's build. version.json is stamped from
    # pubspec, so an APK left over from the last release would be installed,
    # still be below min_build, and send every phone round the forced update
    # for ever (1.0.69 shipped like that). Flutter's split APKs carry
    # versionCode = ABI*1000 + build; the files in the project root must be
    # the ones that build wrote.
    $wantBuild = [int](Select-String -Path "$PSScriptRoot\pubspec.yaml" -Pattern '^version:\s*\S+\+(\d+)').Matches[0].Groups[1].Value
    $out = "$PSScriptRoot\build\app\outputs\flutter-apk"
    $meta = Get-Content "$PSScriptRoot\build\app\outputs\apk\release\output-metadata.json" -ErrorAction SilentlyContinue | ConvertFrom-Json
    foreach ($pair in @(@("sabtawya.apk", "app-arm64-v8a-release.apk"), @("sabtawya-armv7.apk", "app-armeabi-v7a-release.apk"))) {
        $el = $meta.elements | Where-Object { $_.outputFile -eq $pair[1] }
        $built = if ($el) { [int]$el.versionCode % 1000 } else { -1 }
        $same = (Test-Path "$out\$($pair[1])") -and
            ((Get-FileHash "$PSScriptRoot\$($pair[0])").Hash -eq (Get-FileHash "$out\$($pair[1])").Hash)
        if ($built -ne $wantBuild -or -not $same) {
            Write-Error "$($pair[0]) is not build $wantBuild (found $built): run build_apk.ps1 first."
            exit 1
        }
    }

    # version.json: what the app compares itself with (update banner) and what
    # the download page shows, so its facts can never go stale again.
    $ver = (Select-String -Path "$PSScriptRoot\pubspec.yaml" -Pattern '^version:\s*(\S+)\+(\d+)').Matches[0].Groups
    $apkFile = Get-Item "$PSScriptRoot\sabtawya.apk"
    # Each APK's SHA-256: the app downloads its own APK and refuses to install
    # a file that does not match (tampered or cut short).
    $hash64 = (Get-FileHash "$PSScriptRoot\sabtawya.apk" -Algorithm SHA256).Hash.ToLower()
    $hash32 = (Get-FileHash "$PSScriptRoot\sabtawya-armv7.apk" -Algorithm SHA256).Hash.ToLower()
    # min_build: the oldest build allowed to run. Kept from the live site unless
    # -Force raises it to this build, so a normal release never locks anyone out.
    $minBuild = [int]$ver[2].Value
    if (-not $Force) {
        try {
            $live = Invoke-RestMethod "https://sabtawya.vercel.app/version.json" -TimeoutSec 15
            if ($live.min_build) { $minBuild = [int]$live.min_build } else { $minBuild = 0 }
        } catch { $minBuild = 0 }
    }
    $info = [ordered]@{
        version = $ver[1].Value
        build   = [int]$ver[2].Value
        min_build = $minBuild
        date    = $apkFile.LastWriteTime.ToString("yyyy-MM-dd")
        size_mb = [math]::Round($apkFile.Length / 1MB)
        apk     = [ordered]@{
            arm64 = [ordered]@{ url = "https://sabtawya.vercel.app/sabtawya.apk"; sha256 = $hash64 }
            armv7 = [ordered]@{ url = "https://sabtawya.vercel.app/sabtawya-armv7.apk"; sha256 = $hash32 }
        }
    }
    # The iPhone app follows its own entry: Apple approves a build days after
    # the APK is out. ios_release.json says which build is on the App Store
    # (update it only after approval); with no url, iPhones are told nothing.
    $iosFile = "$PSScriptRoot\ios_release.json"
    if (Test-Path $iosFile) {
        $ios = Get-Content $iosFile -Raw | ConvertFrom-Json
        if ($ios.url) { $info.ios = $ios }
    }
    $info | ConvertTo-Json -Depth 4 | Set-Content -Path build/web/version.json -Encoding ascii

    # The download page reads version.json, but its built-in text is what shows
    # before that loads or without it: write the same facts there too.
    $months = 'يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'
    $d = $apkFile.LastWriteTime
    $page = [IO.File]::ReadAllText("$PWD\build\web\apk.html", [Text.Encoding]::UTF8)
    $page = $page -replace '(<b id="fVer">)[^<]*', "`${1}$($info.version)"
    $page = $page -replace '(<b id="fSize">)[^<]*', "`${1}$($info.size_mb) ميغابايت"
    $page = $page -replace '(<b id="fDate">)[^<]*', "`${1}$($d.Day) $($months[$d.Month - 1]) $($d.Year)"
    [IO.File]::WriteAllText("$PWD\build\web\apk.html", $page, (New-Object Text.UTF8Encoding $false))

    # Copy cache-control config so Vercel serves assets with proper headers
    Copy-Item vercel.json build/web/vercel.json -Force
    npx vercel deploy --prod --project sabtawya build/web
    # Free plan: 10 GB of deployment storage. Keep only the live deployment
    # and one backup (only after a successful deploy).
    if ($LASTEXITCODE -eq 0) {
        # Before anyone is told: the live site must hand out exactly this
        # build. version.json, each live APK's bytes and the download page's
        # version are checked; any mismatch stops here, before the notice.
        $live = Invoke-RestMethod "https://sabtawya.vercel.app/version.json?t=$([DateTimeOffset]::Now.ToUnixTimeSeconds())" -TimeoutSec 30
        $problems = @()
        if ($live.build -ne $info.build -or $live.version -ne $info.version) {
            $problems += "version.json says $($live.version) build $($live.build)"
        }
        foreach ($abi in 'arm64', 'armv7') {
            $tmp = Join-Path $env:TEMP "sabtawya-live-$abi.apk"
            Invoke-WebRequest $info.apk.$abi.url -OutFile $tmp -UseBasicParsing -Headers @{ 'Cache-Control' = 'no-cache' }
            $got = (Get-FileHash $tmp -Algorithm SHA256).Hash.ToLower()
            Remove-Item $tmp -ErrorAction SilentlyContinue
            if ($got -ne $info.apk.$abi.sha256) { $problems += "the live $abi APK is not this build" }
        }
        $livePage = (Invoke-WebRequest "https://sabtawya.vercel.app/apk.html?t=$([DateTimeOffset]::Now.ToUnixTimeSeconds())" -UseBasicParsing).Content
        if ($livePage -notmatch "<b id=`"fVer`">$([regex]::Escape($info.version))<") {
            $problems += "apk.html does not show $($info.version)"
        }
        if ($problems.Count -gt 0) {
            Write-Error ("Live site check failed, nobody was notified: " + ($problems -join '; '))
            exit 1
        }
        Write-Host "Live site checked: version.json, both APKs and apk.html are $($info.version) (build $($info.build))."

        & "$PSScriptRoot\prune_vercel.ps1" -Project sabtawya
        # Every release points the Friday reminder at itself and tells every user:
        # a push and a bell entry that open the update (-NoPush: the reminder only).
        & "$PSScriptRoot\send_update_push.ps1" -ReminderOnly:$NoPush
    }
}
# A failed build, deploy or reminder update must fail the whole release.
exit $LASTEXITCODE
