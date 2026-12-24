#!/bin/bash
cd /home/container || exit 1

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

PROXY_JAVA_FLAGS="-Xms128M -XX:MaxRAMPercentage=85.0 -XX:+UseG1GC -XX:G1HeapRegionSize=4M -XX:+UnlockExperimentalVMOptions -XX:+ParallelRefProcEnabled -XX:+AlwaysPreTouch -XX:MaxInlineLevel=15 -Dterminal.jline=false -Dterminal.ansi=true"

status_bar() {
    local percent=$1
    local label=$2
    local width=30
    local filled=$(( percent * width / 100 ))
    local empty=$(( width - filled ))
    local bar=""
    for ((i=0; i<filled; i++)); do bar+="#"; done
    for ((i=0; i<empty; i++)); do bar+="-"; done
    echo -e "${CYAN}[${bar}]${NC} ${YELLOW}${percent}%${NC} | ${label}"
}

download_file() {
    echo -e "${YELLOW}Downloading: $2${NC}"
    curl -L --progress-bar -A "Pterodactyl-UniversalEgg/1.0" -o "$2" "$1"
    if [ ! -s "$2" ]; then
        echo -e "${RED}ERROR: Downloaded file is empty or missing ($2).${NC}"
        return 1
    fi
    return 0
}

fetch_paper_project() {
    local project=$1
    local version=$2
    local ua="Pterodactyl-UniversalEgg/1.0"
    local api_v3="https://fill.papermc.io/v3/projects/${project}"

    if [ "$version" = "latest" ] || [ -z "$version" ]; then
        version=$(curl -sS -A "$ua" "$api_v3" | jq -r '.versions | to_entries | sort_by(.key) | reverse | .[0].value | sort | reverse | .[0] // empty')
    fi

    local builds_json
    builds_json=$(curl -sS -A "$ua" "${api_v3}/versions/${version}/builds")
    local build_id
    build_id=$(echo "$builds_json" | jq -r '.[0].id // empty')
    local dl_url
    dl_url=$(echo "$builds_json" | jq -r '.[0].downloads | to_entries[0].value.url // empty')

    if [ -z "$build_id" ] || [ "$build_id" = "null" ]; then
        local api_v2="https://api.papermc.io/v2/projects/${project}"
        if [ "$version" = "latest" ] || [ -z "$version" ]; then
            version=$(curl -sS -A "$ua" "$api_v2" | jq -r '.versions[-1] // empty')
        fi
        local b2
        b2=$(curl -sS -A "$ua" "${api_v2}/versions/${version}" | jq -r '.builds[-1] // empty')
        local jar_name
        jar_name=$(curl -sS -A "$ua" "${api_v2}/versions/${version}/builds/${b2}" | jq -r '.downloads.application.name // empty')
        if [ -n "$b2" ] && [ "$b2" != "null" ] && [ -n "$jar_name" ]; then
            build_id="$b2"
            dl_url="${api_v2}/versions/${version}/builds/${b2}/downloads/${jar_name}"
        fi
    fi

    if [ -z "$dl_url" ] && [ -n "$build_id" ] && [ "$build_id" != "null" ]; then
        dl_url="https://fill.papermc.io/v3/projects/${project}/versions/${version}/builds/${build_id}/downloads/${project}-${version}-${build_id}.jar"
    fi

    echo "${version}|${build_id}|${dl_url}"
}

if [ -n "${PROXY_TYPE_OVERRIDE}" ] && [ "${PROXY_TYPE_OVERRIDE}" != "0" ] && [ "${PROXY_TYPE_OVERRIDE}" != "menu" ] && [ ! -f proxy.conf ]; then
    PROXY_TYPE="${PROXY_TYPE_OVERRIDE}"
    PROXY_VERSION="${PROXY_VERSION:-latest}"
    printf 'PROXY_TYPE="%s"\nPROXY_VERSION="%s"\n' "${PROXY_TYPE}" "${PROXY_VERSION}" > proxy.conf
fi

if [ ! -f proxy.conf ]; then
    echo -e "${GREEN}=================================================${NC}"
    echo -e "${GREEN}       UNIVERSAL MINECRAFT PROXY SETUP           ${NC}"
    echo -e "${GREEN}=================================================${NC}"
    echo "1. Velocity"
    echo "2. BungeeCord"
    echo "3. Waterfall"
    echo -e "${GREEN}=================================================${NC}"
    echo "Select proxy type [1-3] (default 1):"
    read -r choice
    choice=$(echo "$choice" | tr -d '\r\n ')
    [ -z "$choice" ] && choice="1"
    case "$choice" in
        1) PROXY_TYPE="1"; PROXY_NAME="Velocity" ;;
        2) PROXY_TYPE="2"; PROXY_NAME="BungeeCord" ;;
        3) PROXY_TYPE="3"; PROXY_NAME="Waterfall" ;;
        *) PROXY_TYPE="1"; PROXY_NAME="Velocity" ;;
    esac

    echo "Enter version (press Enter for latest):"
    read -r pver
    pver=$(echo "$pver" | tr -d '\r\n ')
    [ -z "$pver" ] && pver="latest"
    PROXY_VERSION="$pver"
    printf 'PROXY_TYPE="%s"\nPROXY_NAME="%s"\nPROXY_VERSION="%s"\n' "${PROXY_TYPE}" "${PROXY_NAME}" "${PROXY_VERSION}" > proxy.conf
else
    source ./proxy.conf
fi

MARKER=".installed_proxy_${PROXY_TYPE}_${PROXY_VERSION}"

if [ ! -f "$MARKER" ]; then
    status_bar 20 "Preparing proxy installation (${PROXY_NAME:-Type $PROXY_TYPE})..."
    case "${PROXY_TYPE}" in
        1)
            IFS='|' read -r PROXY_VERSION BUILD DL_URL <<< "$(fetch_paper_project velocity "$PROXY_VERSION")"
            if [ -z "$DL_URL" ] || [ "$BUILD" = "null" ]; then
                echo -e "${RED}ERROR: Could not resolve Velocity build for ${PROXY_VERSION}.${NC}"
                exit 1
            fi
            status_bar 50 "Downloading Velocity ${PROXY_VERSION} build ${BUILD}..."
            download_file "$DL_URL" "proxy.jar"
            ;;
        2)
            status_bar 50 "Downloading BungeeCord latest build..."
            download_file "https://ci.md-5.net/job/BungeeCord/lastSuccessfulBuild/artifact/bootstrap/target/BungeeCord.jar" "proxy.jar"
            ;;
        3)
            IFS='|' read -r PROXY_VERSION BUILD DL_URL <<< "$(fetch_paper_project waterfall "$PROXY_VERSION")"
            if [ -z "$DL_URL" ] || [ "$BUILD" = "null" ]; then
                echo -e "${RED}ERROR: Could not resolve Waterfall build for ${PROXY_VERSION}.${NC}"
                exit 1
            fi
            status_bar 50 "Downloading Waterfall ${PROXY_VERSION} build ${BUILD}..."
            download_file "$DL_URL" "proxy.jar"
            ;;
    esac

    if ! unzip -t proxy.jar >/dev/null 2>&1; then
        echo -e "${RED}ERROR: proxy.jar is invalid/corrupt. Aborting.${NC}"
        exit 1
    fi

    printf 'PROXY_TYPE="%s"\nPROXY_NAME="%s"\nPROXY_VERSION="%s"\n' "${PROXY_TYPE}" "${PROXY_NAME:-Type_${PROXY_TYPE}}" "${PROXY_VERSION}" > proxy.conf
    touch ".installed_proxy_${PROXY_TYPE}_${PROXY_VERSION}"
    status_bar 100 "Proxy installation complete! Starting proxy..."
else
    status_bar 100 "Proxy already installed (${PROXY_NAME:-Type $PROXY_TYPE} ${PROXY_VERSION})"
fi

echo -e "${GREEN}Done (Proxy Startup)!${NC}"
exec java $PROXY_JAVA_FLAGS -jar proxy.jar
