#!/bin/bash

# Copyright (C) 2026, Arghyadeep Mondal <github.com/arghya339>

CreateAppIcon() {
  responseJson=$(curl -sL "https://api.github.com/repos/pengsrc/BingPaper/contents/BingPaper/Images.xcassets/AppIcon%20Bing.appiconset?ref=master")
  name=($(jq -r '.[].name' <<< "$responseJson"))
  download_url=($(jq -r '.[].download_url' <<< "$responseJson"))
  iconset="$BingWallpaper/Bing.iconset"
  mkdir -p $iconset
  for ((i=0; i<${#name[@]}; i++)); do
    [ "${name[i]}" == "Contents.json" ] && continue
    while true; do
      curl -L --progress-bar -C - -o "$iconset/${name[i]}" "${download_url[i]}" && break || sleep 5
    done
  done
  iconutil -c icns $iconset -o $BingWallpaper/AppIcon.icns && rm -rf $iconset
}
CreateScriptLaunchpadShortcuts() {
  shortcutLabel=${1}
  scriptPath=${2}
  Interactive=${3:-true}
  [ ! -f "$BingWallpaper/AppIcon.icns" ] && CreateAppIcon
  mkdir -p "/Applications/${shortcutLabel}.app/Contents/Resources"
  cp "$BingWallpaper/AppIcon.icns" "/Applications/${shortcutLabel}.app/Contents/Resources/AppIcon.icns"
  mkdir -p "/Applications/${shortcutLabel}.app/Contents/MacOS"
  [ $Interactive == true ] && echo -e "#!/bin/bash\nosascript -e 'tell application \"Terminal\" to do script \"bash ${scriptPath}\"'\nosascript -e 'tell application \"System Events\" to set frontmost of process \"Terminal\" to true'" > "/Applications/${shortcutLabel}.app/Contents/MacOS/launcher" || echo -e "#!/bin/bash\nexport PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"\nsource ${scriptPath}" > "/Applications/${shortcutLabel}.app/Contents/MacOS/launcher"
  chmod +x "/Applications/${shortcutLabel}.app/Contents/MacOS/launcher"
  cat > "/Applications/${shortcutLabel}.app/Contents/Info.plist" <<EOL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>launcher</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
</dict>
</plist>
EOL
  touch /Applications/${shortcutLabel}.app
  killall Dock
}
[ ! -d "/Applications/bingwall.app/" ] && CreateScriptLaunchpadShortcuts "bingwall" "$HOME/.BingWallpaper.sh"
[ ! -d "/Applications/setwall.app/" ] && CreateScriptLaunchpadShortcuts "setwall" "$BingWallpaper/SetWallpaper.sh" "false"

[ -f "$BingWallpaperJson" ] && AutoUpdatesDependencies=$(jq -r '.AutoUpdatesDependencies' "$BingWallpaperJson" 2>/dev/null) || AutoUpdatesDependencies=true

case "$(sw_vers --productVersion)" in
  27.*) codename="GoldenGate" ;;
  26.*) codename="Tahoe" ;;
  15.*) codename="Sequoia" ;;
  14.*) codename="Sonoma" ;;
  13.*) codename="Ventura" ;;
  12.*) codename="Monterey" ;;
  11.*) codename="BigSur" ;;
  10.15*) codename="Catalina" ;;
  10.14*) codename="Mojave" ;;
  10.13*) codename="HighSierra" ;;
  10.12*) codename="Sierra" ;;
  10.11*) codename="ElCapitan" ;;
  10.10*) codename="Yosemite" ;;
  10.9*) codename="Mavericks" ;;
  10.8*) codename="MountainLion" ;;
  10.7*) codename="Lion" ;;
  10.6*) codename="SnowLeopard" ;;
esac

installPort() {
  ghRespJson=$(curl -sL https://api.github.com/repos/macports/macports-base/releases/latest)
  if jq --version &>/dev/null; then
    dlUrl=$(jq -r --arg ew "-$codename.pkg" '.assets[] | select(.name | endswith($ew)) | .browser_download_url' <<< "$ghRespJson")
  else
    dlUrl=$(grep -o '"browser_download_url": *"[^"]*"' <<< "$ghRespJson" | sed 's/.*"\(https[^"]*\)"/\1/' | grep -- "-${codename}.pkg$")
  fi
  fileName=$(basename $dlUrl)

  echo -e "$running Downloading $fileName from $dlUrl.."
  while true; do
    curl -L --progress-bar -C - -o $HOME/Downloads/$fileName $dlUrl && break || sleep 5
  done

  echo -e "$running Installing $fileName package.."
  sudo installer -pkg ~/Downloads/$fileName -target "/Volumes/Macintosh HD" -allowUntrusted &>/dev/null && { echo "success"; rm -f ~/Downloads/$fileName; } || echo "failure"
}

pkgUpdate() {
  if grep -q "^$1" <<< "$outdatedPorts"; then
    echo -e "$running Upgrading $1 ports"
    sudo port -N upgrade $1 &>/dev/null
  fi
}

pkgInstall() {
  if grep -q "$1" <<< "$installedPorts"; then
    pkgUpdate "$1"
  else
    echo -e "$running Installing $1 ports.."
    sudo port -N install $1 &>/dev/null
  fi
}

pkgUninstall() {
  installedPorts=$(port installed)
  if grep -q "$1" <<< "$installedPorts"; then
    echo -e "$running Uninstalling $1 ports.."
    sudo port -N uninstall $1
  fi
}

dependencies() {
  port version &>/dev/null && sudo port selfupdate &>/dev/null || installPort
  installedPorts=$(port installed 2>/dev/null); outdatedPorts=$(port outdated 2>/dev/null)
  
  pkgInstall "bash"
  pkgInstall "grep"
  pkgInstall "curl"
  pkgInstall "jq"
}
[ $AutoUpdatesDependencies == true ] && checkInternet && dependencies

SystemLocale=$(defaults read -g AppleLocale | cut -d'@' -f1 | awk -F'_' '{print $1"-"$2}')
displaysResolutionFormat=$(system_profiler SPDisplaysDataType | grep -o "[0-9]* x [0-9]*" | head -1 | tr -d ' ')
displaysResolutionWidth=$(cut -d'x' -f1 <<< "$displaysResolutionFormat")
displaysResolutionHeight=$(cut -d'x' -f2 <<< "$displaysResolutionFormat")

# https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html
LaunchAgents() {
  mkdir -p $HOME/Library/LaunchAgents/
  cat > "$HOME/Library/LaunchAgents/com.${USER}.bingwall.plist" <<EOL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.${USER}.bingwall</string>

    <key>ProgramArguments</key>
    <array>
        <string>/Users/${USER}/.BingWallpaper/SetWallpaper.sh</string>
    </array>

    <key>KeepAlive</key>
    <dict>
        <key>NetworkState</key>
        <true/>
    </dict>

    <key>RunAtLoad</key>
    <${Boot}/>
EOL
  if [ "$Scheduler" != "None" ]; then
    if [ -z "$SchedulerS" ]; then
      case "$Scheduler" in
        15min) SchedulerS=$((60 * 15)) ;;
        30min) SchedulerS=$((60 * 30)) ;;
        1h) SchedulerS=$((60 * 60)) ;;
        3h) SchedulerS=$((60 * 60 * 3)) ;;
        6h) SchedulerS=$((60 * 60 * 6)) ;;
        9h) SchedulerS=$((60 * 60 * 9)) ;;
        12h) SchedulerS=$((60 * 60 * 12)) ;;
      esac
    fi
    cat >> "$HOME/Library/LaunchAgents/com.${USER}.bingwall.plist" <<EOL

    <key>StartInterval</key>
    <integer>${SchedulerS}</integer>
EOL
  fi
  if [ "$Timer" != "None" ]; then
    HH="${Timer%:*}"
    MM="${Timer#*:}"
    cat >> "$HOME/Library/LaunchAgents/com.${USER}.bingwall.plist" <<EOL

    <key>StartCalendarInterval</key>
    <dict>
        <key>Minute</key>
        <integer>${MM}</integer>
        <key>Hour</key>
        <integer>${HH}</integer>
    </dict>
EOL
  fi
  cat >> "$HOME/Library/LaunchAgents/com.${USER}.bingwall.plist" <<EOL

    <key>StandardOutPath</key>
    <string>/tmp/bingwall.stdout</string>
    <key>StandardErrorPath</key>
    <string>/tmp/bingwall.stderr</string>
</dict>
</plist>
EOL
  launchctl unload $HOME/Library/LaunchAgents/com.${USER}.bingwall.plist
  launchctl load $HOME/Library/LaunchAgents/com.${USER}.bingwall.plist
  launchctl list | grep bingwall
}