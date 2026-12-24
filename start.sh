#!/bin/bash
cd /home/container || exit 1

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

JAVA_FLAGS="-Xms128M -XX:MaxRAMPercentage=85.0 -XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1HeapRegionSize=8M -XX:G1ReservePercent=20 -XX:G1HeapWastePercent=5 -XX:G1MixedGCCountTarget=4 -XX:InitiatingHeapOccupancyPercent=15 -XX:G1MixedGCLiveThresholdPercent=90 -XX:G1RSetUpdatingPauseTimePercent=5 -XX:SurvivorRatio=32 -XX:+PerfDisableSharedMem -XX:MaxTenuringThreshold=1 -Dusing.aikars.flags=https://mcflags.emc.gs -Daikars.new.flags=true -Dterminal.jline=false -Dterminal.ansi=true"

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
    local url=$1
    local out=$2
    echo -e "${YELLOW}Downloading: ${out}${NC}"
    curl -L --progress-bar -A "Pterodactyl-UniversalEgg/1.0" -o "$out" "$url"
    if [ ! -s "$out" ]; then
        echo -e "${RED}ERROR: Downloaded file is empty or missing (${out}).${NC}"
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

    # Fallback to v2 if v3 fails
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

# Override check
if [ -n "${SERVER_TYPE_OVERRIDE}" ] && [ "${SERVER_TYPE_OVERRIDE}" != "0" ] && [ "${SERVER_TYPE_OVERRIDE}" != "menu" ] && [ ! -f server.conf ]; then
    SERVER_TYPE="${SERVER_TYPE_OVERRIDE}"
    MC_VERSION="${MC_VERSION:-latest}"
    printf 'SERVER_TYPE="%s"\nMC_VERSION="%s"\n' "${SERVER_TYPE}" "${MC_VERSION}" > server.conf
    echo -e "${YELLOW}Using override: Type=${SERVER_TYPE}, Version=${MC_VERSION}${NC}"
fi

# Interactive Menu
if [ ! -f server.conf ]; then
    echo -e "${GREEN}=================================================${NC}"
    echo -e "${GREEN}       UNIVERSAL MINECRAFT SERVER SETUP          ${NC}"
    echo -e "${GREEN}=================================================${NC}"
    echo "1. Vanilla"
    echo "2. Paper"
    echo "3. Purpur"
    echo "4. Spigot"
    echo "5. Fabric"
    echo "6. Forge"
    echo "7. NeoForge"
    echo "8. MohistMC"
    echo "9. Quilt"
    echo "10. Vanilla Bedrock (BDS)"
    echo "11. PocketMineMP"
    echo "12. PowerNukkitX"
    echo -e "${GREEN}=================================================${NC}"
    echo "Select server type [1-12] (default 2):"
    read -r choice
    choice=$(echo "$choice" | tr -d '\r\n ')
    [ -z "$choice" ] && choice="2"
    case "$choice" in
        1) SERVER_TYPE="1"; SERVER_NAME="Vanilla" ;;
        2) SERVER_TYPE="2"; SERVER_NAME="Paper" ;;
        3) SERVER_TYPE="3"; SERVER_NAME="Purpur" ;;
        4) SERVER_TYPE="4"; SERVER_NAME="Spigot" ;;
        5) SERVER_TYPE="5"; SERVER_NAME="Fabric" ;;
        6) SERVER_TYPE="6"; SERVER_NAME="Forge" ;;
        7) SERVER_TYPE="7"; SERVER_NAME="NeoForge" ;;
        8) SERVER_TYPE="8"; SERVER_NAME="MohistMC" ;;
        9) SERVER_TYPE="9"; SERVER_NAME="Quilt" ;;
        10) SERVER_TYPE="10"; SERVER_NAME="Vanilla Bedrock" ;;
        11) SERVER_TYPE="11"; SERVER_NAME="PocketMineMP" ;;
        12) SERVER_TYPE="12"; SERVER_NAME="PowerNukkitX" ;;
        *) SERVER_TYPE="2"; SERVER_NAME="Paper" ;;
    esac

    echo "Enter version (press Enter for latest, e.g. 1.21.1):"
    read -r mc_ver_in
    mc_ver_in=$(echo "$mc_ver_in" | tr -d '\r\n ')
    [ -z "$mc_ver_in" ] && mc_ver_in="latest"
    MC_VERSION="$mc_ver_in"

    printf 'SERVER_TYPE="%s"\nSERVER_NAME="%s"\nMC_VERSION="%s"\n' "${SERVER_TYPE}" "${SERVER_NAME}" "${MC_VERSION}" > server.conf
    echo -e "${GREEN}Saved: ${SERVER_NAME} (${MC_VERSION})${NC}"
else
    source ./server.conf
    echo -e "${GREEN}Loaded config: ${SERVER_NAME:-Type $SERVER_TYPE} (${MC_VERSION})${NC}"
fi

MARKER=".installed_${SERVER_TYPE}_${MC_VERSION}"

if [ ! -f "$MARKER" ]; then
    echo -e "${CYAN}=================================================${NC}"
    status_bar 10 "Preparing installation for ${SERVER_NAME:-Type $SERVER_TYPE}..."
    echo -e "${CYAN}=================================================${NC}"

    case "${SERVER_TYPE}" in
        1)
            status_bar 30 "Fetching Vanilla manifest..."
            MANIFEST=$(curl -s https://piston-meta.mojang.com/mc/game/version_manifest_v2.json)
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(echo "$MANIFEST" | jq -r '.latest.release')
            URL=$(echo "$MANIFEST" | jq -r --arg v "$MC_VERSION" '.versions[] | select(.id==$v) | .url')
            DL=$(curl -s "$URL" | jq -r '.downloads.server.url')
            status_bar 50 "Downloading Vanilla ${MC_VERSION}..."
            download_file "$DL" "server.jar"
            ;;
        2)
            status_bar 30 "Fetching Paper version..."
            IFS='|' read -r MC_VERSION BUILD DL_URL <<< "$(fetch_paper_project paper "$MC_VERSION")"
            if [ -z "$DL_URL" ] || [ "$BUILD" = "null" ]; then
                echo -e "${RED}ERROR: Could not resolve Paper build for ${MC_VERSION}.${NC}"
                exit 1
            fi
            status_bar 50 "Downloading Paper ${MC_VERSION} build ${BUILD}..."
            download_file "$DL_URL" "server.jar"
            ;;
        3)
            status_bar 30 "Fetching Purpur version..."
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(curl -s https://api.purpurmc.org/v2/purpur | jq -r '.versions[-1]')
            status_bar 50 "Downloading Purpur ${MC_VERSION}..."
            download_file "https://api.purpurmc.org/v2/purpur/${MC_VERSION}/latest/download" "server.jar"
            ;;
        4)
            status_bar 30 "Fetching Spigot version..."
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(curl -s https://piston-meta.mojang.com/mc/game/version_manifest_v2.json | jq -r '.latest.release')
            status_bar 50 "Downloading Spigot ${MC_VERSION}..."
            download_file "https://download.getbukkit.org/spigot/spigot-${MC_VERSION}.jar" "server.jar" || \
            download_file "https://cdn.getbukkit.org/spigot/spigot-${MC_VERSION}.jar" "server.jar"
            ;;
        5)
            status_bar 30 "Fetching Fabric version..."
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(curl -s https://meta.fabricmc.net/v2/versions/game | jq -r '.[] | select(.stable==true) | .version' | head -n1)
            LOADER=$(curl -s https://meta.fabricmc.net/v2/versions/loader | jq -r '.[0].version')
            INSTALLER=$(curl -s https://meta.fabricmc.net/v2/versions/installer | jq -r '.[0].version')
            status_bar 50 "Downloading Fabric ${MC_VERSION}..."
            download_file "https://meta.fabricmc.net/v2/versions/loader/${MC_VERSION}/${LOADER}/${INSTALLER}/server/jar" "server.jar"
            ;;
        6)
            status_bar 30 "Fetching Forge version..."
            PROMOS=$(curl -s https://files.minecraftforge.net/net/minecraftforge/forge/promotions_slim.json)
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(echo "$PROMOS" | jq -r '.promos | keys[]' | grep -- '-recommended$' | sed 's/-recommended//' | sort -V | tail -n1)
            FORGE_VER=$(echo "$PROMOS" | jq -r --arg v "$MC_VERSION" '.promos["\($v)-recommended"] // .promos["\($v)-latest"]')
            status_bar 50 "Downloading Forge ${MC_VERSION}-${FORGE_VER} installer..."
            download_file "https://maven.minecraftforge.net/net/minecraftforge/forge/${MC_VERSION}-${FORGE_VER}/forge-${MC_VERSION}-${FORGE_VER}-installer.jar" "forge-installer.jar"
            status_bar 75 "Running Forge Server Installer..."
            java -jar forge-installer.jar --installServer
            ;;
        7)
            status_bar 30 "Fetching NeoForge version..."
            META=$(curl -s https://maven.neoforged.net/releases/net/neoforged/neoforge/maven-metadata.xml)
            if [ "$MC_VERSION" = "latest" ]; then
                NEO_VER=$(echo "$META" | grep -oP '(?<=<latest>)[^<]+')
                MC_VERSION="1.${NEO_VER%.*}"
            else
                PREFIX="${MC_VERSION#1.}"
                NEO_VER=$(echo "$META" | grep -oP "(?<=<version>)${PREFIX}\.[^<]+" | tail -n1)
            fi
            status_bar 50 "Downloading NeoForge ${NEO_VER} installer..."
            download_file "https://maven.neoforged.net/releases/net/neoforged/neoforge/${NEO_VER}/neoforge-${NEO_VER}-installer.jar" "neoforge-installer.jar"
            status_bar 75 "Running NeoForge Server Installer..."
            java -jar neoforge-installer.jar --installServer
            ;;
        8)
            status_bar 30 "Fetching MohistMC version..."
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(curl -s https://mohistmc.com/api/v2/projects/mohist | jq -r '.versions[-1]')
            BUILD=$(curl -s "https://mohistmc.com/api/v2/projects/mohist/${MC_VERSION}/builds" | jq -r '.builds[-1].id')
            status_bar 50 "Downloading MohistMC ${MC_VERSION} build ${BUILD}..."
            download_file "https://mohistmc.com/api/v2/projects/mohist/${MC_VERSION}/builds/${BUILD}/download" "server.jar"
            ;;
        9)
            status_bar 30 "Fetching Quilt version..."
            [ "$MC_VERSION" = "latest" ] && MC_VERSION=$(curl -s https://meta.quiltmc.org/v3/versions/game | jq -r '.[] | select(.stable==true) | .version' | head -n1)
            QLOADER=$(curl -s https://meta.quiltmc.org/v3/versions/loader | jq -r '.[0].version')
            QINST=$(curl -s https://meta.quiltmc.org/v3/versions/installer | jq -r '.[0].version')
            status_bar 50 "Downloading Quilt installer..."
            download_file "https://maven.quiltmc.org/repository/release/org/quiltmc/quilt-installer/${QINST}/quilt-installer-${QINST}.jar" "quilt-installer.jar"
            status_bar 75 "Installing Quilt server ${MC_VERSION}..."
            java -jar quilt-installer.jar install server "${MC_VERSION}" "${QLOADER}" --install-dir=. --download-server
            ;;
        10)
            status_bar 30 "Resolving Bedrock Dedicated Server..."
            if [ "$MC_VERSION" = "latest" ]; then
                BDS_URL=$(curl -s https://www.minecraft.net/en-us/download/server/bedrock | grep -oP 'https://www\.minecraft\.net/bedrockdedicatedserver/bin-linux/bedrock-server-[0-9.]+\.zip' | head -n1)
            else
                BDS_URL="https://www.minecraft.net/bedrockdedicatedserver/bin-linux/bedrock-server-${MC_VERSION}.zip"
            fi
            status_bar 50 "Downloading Vanilla Bedrock server..."
            download_file "$BDS_URL" "bedrock.zip"
            status_bar 80 "Extracting Bedrock server files..."
            unzip -o bedrock.zip >/dev/null
            chmod +x bedrock_server
            ;;
        11)
            status_bar 30 "Fetching PocketMine-MP release..."
            PMMP_URL=$(curl -s https://api.github.com/repos/pmmp/PocketMine-MP/releases/latest | jq -r '.assets[] | select(.name=="PocketMine-MP.phar") | .browser_download_url' | head -n1)
            status_bar 50 "Downloading PocketMine-MP.phar..."
            download_file "$PMMP_URL" "PocketMine-MP.phar"
            status_bar 70 "Downloading PHP binaries..."
            download_file "https://github.com/pmmp/PHP-Binaries/releases/latest/download/PHP-Linux-x86_64-PM5.tar.gz" "php-bin.tar.gz"
            status_bar 85 "Extracting PHP binaries..."
            mkdir -p php-bin
            tar -xzf php-bin.tar.gz -C php-bin --strip-components=1
            ;;
        12)
            status_bar 30 "Fetching PowerNukkitX release..."
            PNX_URL=$(curl -s https://api.github.com/repos/PowerNukkitX/PowerNukkitX/releases/latest | jq -r '.assets[] | select(.name | endswith(".jar")) | .browser_download_url' | head -n1)
            status_bar 50 "Downloading PowerNukkitX..."
            download_file "$PNX_URL" "server.jar"
            ;;
    esac

    # Validate server.jar for Java-based types
    if [ "${SERVER_TYPE}" = "1" ] || [ "${SERVER_TYPE}" = "2" ] || [ "${SERVER_TYPE}" = "3" ] || [ "${SERVER_TYPE}" = "4" ] || [ "${SERVER_TYPE}" = "5" ] || [ "${SERVER_TYPE}" = "8" ] || [ "${SERVER_TYPE}" = "12" ]; then
        if ! unzip -t server.jar >/dev/null 2>&1; then
            echo -e "${RED}ERROR: server.jar is invalid/corrupt. Aborting.${NC}"
            exit 1
        fi
    fi

    printf 'eula=true\n' > eula.txt
    printf 'SERVER_TYPE="%s"\nSERVER_NAME="%s"\nMC_VERSION="%s"\n' "${SERVER_TYPE}" "${SERVER_NAME:-Type_${SERVER_TYPE}}" "${MC_VERSION}" > server.conf
    touch ".installed_${SERVER_TYPE}_${MC_VERSION}"
    status_bar 100 "Installation complete! Starting server..."
    echo -e "${CYAN}=================================================${NC}"
else
    status_bar 100 "Server files already installed (${SERVER_NAME:-Type $SERVER_TYPE} ${MC_VERSION})"
fi

echo -e "${GREEN}Done (Startup)! For help, type 'help'${NC}"

case "${SERVER_TYPE}" in
    1|2|3|4|5|8|12) exec java $JAVA_FLAGS -jar server.jar nogui ;;
    6) if [ -f run.sh ]; then printf '%s\n' "$JAVA_FLAGS" > user_jvm_args.txt; exec bash run.sh nogui; else FJAR=$(ls forge-*.jar | head -n1); exec java $JAVA_FLAGS -jar "$FJAR" nogui; fi ;;
    7) printf '%s\n' "$JAVA_FLAGS" > user_jvm_args.txt; exec bash run.sh nogui ;;
    9) exec java $JAVA_FLAGS -jar quilt-server-launch.jar nogui ;;
    10) exec env LD_LIBRARY_PATH=. ./bedrock_server ;;
    11) PHP_BIN=$(find php-bin -name php -type f | head -n1); chmod +x "$PHP_BIN"; exec "$PHP_BIN" PocketMine-MP.phar ;;
esac
