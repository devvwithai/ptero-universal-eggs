#!/bin/bash
cd /home/container || exit 1

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

PROXY_JAVA_FLAGS="-Xms128M -XX:MaxRAMPercentage=85.0 -XX:+UseG1GC -XX:G1HeapRegionSize=4M -XX:+UnlockExperimentalVMOptions -XX:+ParallelRefProcEnabled -XX:+AlwaysPreTouch -XX:MaxInlineLevel=15 -Dterminal.jline=false -Dterminal.ansi=true"

if [ -n "${PROXY_TYPE_OVERRIDE}" ] && [ "${PROXY_TYPE_OVERRIDE}" != "0" ] && [ "${PROXY_TYPE_OVERRIDE}" != "menu" ] && [ ! -f proxy.conf ]; then
    PROXY_TYPE="${PROXY_TYPE_OVERRIDE}"
    PROXY_VERSION="${PROXY_VERSION:-latest}"
    cat << EOF > proxy.conf
PROXY_TYPE="${PROXY_TYPE}"
PROXY_VERSION="${PROXY_VERSION}"
EOF
fi

if [ ! -f proxy.conf ]; then
    echo -e "${GREEN}=================================================${NC}"
    echo -e "${GREEN}       UNIVERSAL MINECRAFT PROXY SETUP           ${NC}"
    echo -e "${GREEN}=================================================${NC}"
    echo "1. Velocity"
    echo "2. BungeeCord"
    echo "3. Waterfall"
    echo -e "${GREEN}=================================================${NC}"
    echo -n "Select proxy type [1-3] (default 1): "
    read -r -t 300 choice
    choice=$(echo "$choice" | tr -d '\r\n ')
    if [ -z "$choice" ]; then choice="1"; fi
    case "$choice" in
        1) PROXY_TYPE="1"; PROXY_NAME="Velocity" ;;
        2) PROXY_TYPE="2"; PROXY_NAME="BungeeCord" ;;
        3) PROXY_TYPE="3"; PROXY_NAME="Waterfall" ;;
        *) echo -e "${RED}Invalid choice, defaulting to Velocity.${NC}"; PROXY_TYPE="1"; PROXY_NAME="Velocity" ;;
    esac
    echo -n "Enter version (press Enter for latest): "
    read -r -t 60 pver
    pver=$(echo "$pver" | tr -d '\r\n ')
    if [ -z "$pver" ]; then pver="latest"; fi
    PROXY_VERSION="$pver"
    cat << EOF > proxy.conf
PROXY_TYPE="${PROXY_TYPE}"
PROXY_NAME="${PROXY_NAME}"
PROXY_VERSION="${PROXY_VERSION}"
EOF
else
    source ./proxy.conf
fi

MARKER=".installed_proxy_${PROXY_TYPE}_${PROXY_VERSION}"

if [ ! -f "$MARKER" ]; then
    echo -e "${YELLOW}Installing Proxy Type ${PROXY_TYPE} (${PROXY_VERSION})...${NC}"
    case "${PROXY_TYPE}" in
        1)
            if [ "$PROXY_VERSION" = "latest" ]; then PROXY_VERSION=$(curl -s https://api.papermc.io/v2/projects/velocity | jq -r '.versions[-1]'); fi
            BUILD=$(curl -s "https://api.papermc.io/v2/projects/velocity/versions/$PROXY_VERSION" | jq -r '.builds[-1]')
            JAR=$(curl -s "https://api.papermc.io/v2/projects/velocity/versions/$PROXY_VERSION/builds/$BUILD" | jq -r '.downloads.application.name')
            curl -sSL -o proxy.jar "https://api.papermc.io/v2/projects/velocity/versions/$PROXY_VERSION/builds/$BUILD/downloads/$JAR"
            ;;
        2)
            curl -sSL -o proxy.jar "https://ci.md-5.net/job/BungeeCord/lastSuccessfulBuild/artifact/bootstrap/target/BungeeCord.jar"
            ;;
        3)
            if [ "$PROXY_VERSION" = "latest" ]; then PROXY_VERSION=$(curl -s https://api.papermc.io/v2/projects/waterfall | jq -r '.versions[-1]'); fi
            BUILD=$(curl -s "https://api.papermc.io/v2/projects/waterfall/versions/$PROXY_VERSION" | jq -r '.builds[-1]')
            JAR=$(curl -s "https://api.papermc.io/v2/projects/waterfall/versions/$PROXY_VERSION/builds/$BUILD" | jq -r '.downloads.application.name')
            curl -sSL -o proxy.jar "https://api.papermc.io/v2/projects/waterfall/versions/$PROXY_VERSION/builds/$BUILD/downloads/$JAR"
            ;;
    esac
    touch ".installed_proxy_${PROXY_TYPE}_${PROXY_VERSION}"
fi

echo -e "${GREEN}Done (Proxy Startup)!${NC}"
exec java $PROXY_JAVA_FLAGS -jar proxy.jar
