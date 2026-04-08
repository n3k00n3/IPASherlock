#!/usr/bin/env bash
# =============================================================================
# Detects the language and framework used in an iOS .ipa file.
#
# Usage: ./detect_ipa_framework.sh <file.ipa>
#
# Detected frameworks:
#   - Flutter
#   - React Native
#   - Xamarin
#   - OutSystems
#   - Swift (native)
#   - Objective-C (native)
#
# Compatible with bash 3.2+ (macOS default) — no associative arrays used.
# =============================================================================

set -euo pipefail

# ── Terminal colors ───────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

# ── Utility functions ─────────────────────────────────────────────────────────
print_header() {
    echo ""
    echo -e "${BOLD}${BLUE}╔══════════════════════════════════════════════════╗${RESET}"
    echo -e "${BOLD}${BLUE}║                IPASherlock v1.0.                 ║${RESET}"
    echo -e "${BOLD}${BLUE}╚══════════════════════════════════════════════════╝${RESET}"
    echo ""
}

print_result() {
    local framework="$1"
    local language="$2"
    local confidence="$3"
    local details="$4"

    echo -e "${BOLD}${GREEN}╔══════════════════════════════════════════════════╗${RESET}"
    echo -e "${BOLD}${GREEN}║  ANALYSIS RESULT                                 ║${RESET}"
    echo -e "${BOLD}${GREEN}╠══════════════════════════════════════════════════╣${RESET}"
    echo -e "${BOLD}${GREEN}║${RESET}  Framework : ${BOLD}${CYAN}${framework}${RESET}"
    echo -e "${BOLD}${GREEN}║${RESET}  Language  : ${BOLD}${CYAN}${language}${RESET}"
    echo -e "${BOLD}${GREEN}║${RESET}  Confidence: ${confidence}"
    echo -e "${BOLD}${GREEN}╠══════════════════════════════════════════════════╣${RESET}"
    echo -e "${BOLD}${GREEN}║  Evidence found:                                 ║${RESET}"
    while IFS= read -r line; do
        echo -e "${BOLD}${GREEN}║${RESET}  * ${line}"
    done <<< "$details"
    echo -e "${BOLD}${GREEN}╚══════════════════════════════════════════════════╝${RESET}"
    echo ""
}

log_info()  { echo -e "  ${CYAN}[INFO]${RESET}  $*"; }
log_found() { echo -e "  ${GREEN}[FOUND]${RESET} $*"; }
log_warn()  { echo -e "  ${RED}[WARN]${RESET}  $*"; }

# ── Input validation ──────────────────────────────────────────────────────────
if [[ $# -ne 1 ]]; then
    echo -e "${RED}Usage: $0 <file.ipa>${RESET}"
    exit 1
fi

IPA_FILE="$1"

if [[ ! -f "$IPA_FILE" ]]; then
    echo -e "${RED}Error: File not found: ${IPA_FILE}${RESET}"
    exit 1
fi

if [[ "${IPA_FILE##*.}" != "ipa" ]]; then
    log_warn "File extension is not .ipa. Continuing anyway..."
fi

# Check for required dependencies
for cmd in unzip strings grep find; do
    if ! command -v "$cmd" &>/dev/null; then
        echo -e "${RED}Error: command '${cmd}' not found. Please install it and try again.${RESET}"
        exit 1
    fi
done

# ── IPA extraction ────────────────────────────────────────────────────────────
print_header
log_info "File  : ${BOLD}${IPA_FILE}${RESET}"
log_info "Size  : $(du -sh "$IPA_FILE" | cut -f1)"
echo ""

# Create a temporary working directory; clean it up automatically on exit
WORK_DIR=$(mktemp -d /tmp/ipa_analysis_XXXXXX)
trap 'rm -rf "$WORK_DIR"' EXIT

log_info "Extracting IPA to ${WORK_DIR}..."
if ! unzip -q "$IPA_FILE" -d "$WORK_DIR" 2>/dev/null; then
    echo -e "${RED}Error: Could not extract the IPA. Make sure it is a valid archive.${RESET}"
    exit 1
fi

# Locate the .app bundle inside the Payload directory
APP_DIR=$(find "$WORK_DIR/Payload" -maxdepth 1 -name "*.app" -type d 2>/dev/null | head -1)
if [[ -z "$APP_DIR" ]]; then
    echo -e "${RED}Error: No valid .app bundle found inside the IPA.${RESET}"
    exit 1
fi

APP_NAME=$(basename "$APP_DIR" .app)
log_info "App found: ${BOLD}${APP_NAME}${RESET}"
echo ""

# Locate the main executable binary (same name as the .app by convention)
BINARY="${APP_DIR}/${APP_NAME}"
if [[ ! -f "$BINARY" ]]; then
    # Fallback: search for any executable file in the bundle root
    BINARY=$(find "$APP_DIR" -maxdepth 1 -type f -perm /111 | head -1)
fi

# ── Score variables ───────────────────────────────────────────────────────────
SCORE_FLUTTER=0
SCORE_REACTNATIVE=0
SCORE_XAMARIN=0
SCORE_OUTSYSTEMS=0
SCORE_SWIFT=0
SCORE_OBJC=0

# Evidence strings — newline-separated list built up as hints are found
EVIDENCE_FLUTTER=""
EVIDENCE_REACTNATIVE=""
EVIDENCE_XAMARIN=""
EVIDENCE_OUTSYSTEMS=""
EVIDENCE_SWIFT=""
EVIDENCE_OBJC=""

# add_evidence <framework_key> <message> [points]
# Increments the score for a framework and appends the evidence message.
add_evidence() {
    local key="$1"
    local msg="$2"
    local points="${3:-1}"

    case "$key" in
        flutter)
            SCORE_FLUTTER=$((SCORE_FLUTTER + points))
            EVIDENCE_FLUTTER="${EVIDENCE_FLUTTER:+${EVIDENCE_FLUTTER}
}${msg}"
            ;;
        reactnative)
            SCORE_REACTNATIVE=$((SCORE_REACTNATIVE + points))
            EVIDENCE_REACTNATIVE="${EVIDENCE_REACTNATIVE:+${EVIDENCE_REACTNATIVE}
}${msg}"
            ;;
        xamarin)
            SCORE_XAMARIN=$((SCORE_XAMARIN + points))
            EVIDENCE_XAMARIN="${EVIDENCE_XAMARIN:+${EVIDENCE_XAMARIN}
}${msg}"
            ;;
        outsystems)
            SCORE_OUTSYSTEMS=$((SCORE_OUTSYSTEMS + points))
            EVIDENCE_OUTSYSTEMS="${EVIDENCE_OUTSYSTEMS:+${EVIDENCE_OUTSYSTEMS}
}${msg}"
            ;;
        swift)
            SCORE_SWIFT=$((SCORE_SWIFT + points))
            EVIDENCE_SWIFT="${EVIDENCE_SWIFT:+${EVIDENCE_SWIFT}
}${msg}"
            ;;
        objc)
            SCORE_OBJC=$((SCORE_OBJC + points))
            EVIDENCE_OBJC="${EVIDENCE_OBJC:+${EVIDENCE_OBJC}
}${msg}"
            ;;
    esac

    log_found "${CYAN}${key}${RESET}: $msg (+${points}pt)"
}

# Helper to retrieve a score by key name
get_score() {
    case "$1" in
        flutter)     echo "$SCORE_FLUTTER" ;;
        reactnative) echo "$SCORE_REACTNATIVE" ;;
        xamarin)     echo "$SCORE_XAMARIN" ;;
        outsystems)  echo "$SCORE_OUTSYSTEMS" ;;
        swift)       echo "$SCORE_SWIFT" ;;
        objc)        echo "$SCORE_OBJC" ;;
        *)           echo 0 ;;
    esac
}

# Helper to retrieve the evidence string by key name
get_evidence() {
    case "$1" in
        flutter)     echo "$EVIDENCE_FLUTTER" ;;
        reactnative) echo "$EVIDENCE_REACTNATIVE" ;;
        xamarin)     echo "$EVIDENCE_XAMARIN" ;;
        outsystems)  echo "$EVIDENCE_OUTSYSTEMS" ;;
        swift)       echo "$EVIDENCE_SWIFT" ;;
        objc)        echo "$EVIDENCE_OBJC" ;;
        *)           echo "" ;;
    esac
}

# ── Step 1: File and directory structure detection ────────────────────────────
echo -e "${BOLD}[ 1/4 ] Checking file structure...${RESET}"

# Flutter — look for its embedded framework and asset bundle
if [[ -f "${APP_DIR}/Frameworks/App.framework/App" ]] || \
   [[ -f "${APP_DIR}/Frameworks/Flutter.framework/Flutter" ]]; then
    add_evidence flutter "Flutter.framework / App.framework found" 5
fi
find "$APP_DIR" -name "flutter_assets" -type d 2>/dev/null | grep -q . && \
    add_evidence flutter "flutter_assets directory found" 5
find "$APP_DIR" -name "*.dart" 2>/dev/null | grep -q . && \
    add_evidence flutter ".dart source files found" 4
find "$APP_DIR" -name "kernel_blob.bin" 2>/dev/null | grep -q . && \
    add_evidence flutter "kernel_blob.bin found (Dart kernel snapshot)" 5
find "$APP_DIR" \( -name "isolate_snapshot_data" -o -name "vm_snapshot_data" \) \
    2>/dev/null | grep -q . && \
    add_evidence flutter "Dart VM/isolate snapshot files found" 4

# React Native — look for JavaScript bundles and RCT bridge modules
if [[ -d "${APP_DIR}/assets" ]]; then
    find "${APP_DIR}/assets" -name "*.bundle" 2>/dev/null | grep -q . && \
        add_evidence reactnative "JS bundles found inside assets/" 4
fi
find "$APP_DIR" \( -name "main.jsbundle" -o -name "index.android.bundle" \) \
    2>/dev/null | grep -q . && \
    add_evidence reactnative "Main JS bundle found" 5
find "$APP_DIR" -name "RCTBridgeModule*" 2>/dev/null | grep -q . && \
    add_evidence reactnative "RCTBridgeModule files found" 4
if [[ -d "${APP_DIR}/Frameworks" ]]; then
    ls "${APP_DIR}/Frameworks/" 2>/dev/null | grep -qi "React" && \
        add_evidence reactnative "React framework(s) found in Frameworks/" 5
fi

# Xamarin — look for .NET assemblies and the Mono runtime
find "$APP_DIR" -name "*.dll" 2>/dev/null | grep -q . && \
    add_evidence xamarin ".dll assemblies found (Mono/.NET)" 4
find "$APP_DIR" \( -name "monotouch.dll" -o -name "Xamarin.iOS.dll" \) \
    2>/dev/null | grep -q . && \
    add_evidence xamarin "Xamarin.iOS core libraries found" 6
find "$APP_DIR" -name "*.exe" 2>/dev/null | grep -q . && \
    add_evidence xamarin ".NET executable(s) found" 3
if [[ -d "${APP_DIR}/Frameworks" ]]; then
    ls "${APP_DIR}/Frameworks/" 2>/dev/null | grep -qi "Mono\|Xamarin" && \
        add_evidence xamarin "Mono/Xamarin framework(s) found" 5
fi

# OutSystems — look for platform-specific files and resources
find "$APP_DIR" -name "OutSystems*" 2>/dev/null | grep -q . && \
    add_evidence outsystems "OutSystems files found" 6
find "$APP_DIR" \( -name "*.oss" -o -name "*.ossf" \) 2>/dev/null | grep -q . && \
    add_evidence outsystems "OutSystems resources (.oss/.ossf) found" 5

# ── Step 2: Binary string analysis ───────────────────────────────────────────
echo ""
echo -e "${BOLD}[ 2/4 ] Analysing binary strings...${RESET}"

if [[ -f "$BINARY" ]]; then
    # Dump all printable strings from the Mach-O binary to a temp file.
    # Grepping a file directly avoids the echo→pipe pattern which triggers
    # "Broken pipe" errors under set -e when grep closes the pipe early.
    BIN_STRINGS_FILE="${WORK_DIR}/bin_strings.txt"
    strings "$BINARY" > "$BIN_STRINGS_FILE" 2>/dev/null || true

    # Helper: returns 0 (true) if the pattern is found in the strings file
    bin_has()  { grep -q  "$1" "$BIN_STRINGS_FILE" 2>/dev/null; }
    bin_hasi() { grep -qi "$1" "$BIN_STRINGS_FILE" 2>/dev/null; }

    # Flutter strings
    bin_hasi "flutter" && \
        add_evidence flutter "String 'flutter' found in binary" 3
    bin_has  "dart::" && \
        add_evidence flutter "Dart namespace 'dart::' found in binary" 4
    bin_hasi "FlutterEngine\|FlutterDartProject\|FlutterViewController" && \
        add_evidence flutter "FlutterEngine/FlutterViewController class names found" 5

    # React Native strings
    bin_hasi "ReactNative\|react-native\|com.facebook.react" && \
        add_evidence reactnative "React Native strings found in binary" 4
    bin_hasi "RCTBridge\|RCTRootView\|RCTBundleURLProvider" && \
        add_evidence reactnative "RCT (React Core) class names found in binary" 5
    bin_hasi "JavaScriptCore\|JSContext" && \
        add_evidence reactnative "JavaScriptCore references found in binary" 3

    # Xamarin strings
    bin_hasi "Xamarin" && \
        add_evidence xamarin "String 'Xamarin' found in binary" 4
    bin_hasi "MonoTouch\|mono_\|Mono\.Android" && \
        add_evidence xamarin "Mono runtime symbols found in binary" 5
    bin_has  "mscorlib" && \
        add_evidence xamarin "mscorlib (.NET base library) found in binary" 4

    # OutSystems strings
    bin_hasi "OutSystems\|OutSystemsNow" && \
        add_evidence outsystems "OutSystems strings found in binary" 5
    bin_hasi "MABS\|Mobile Apps Build Service" && \
        add_evidence outsystems "MABS (OutSystems Build Service) reference found" 4

    # Swift — mangled Swift symbols always start with _TtC (class) or _TtP (protocol)
    bin_has  "_TtC\|_TtP\|_swift_" && \
        add_evidence swift "Swift mangled symbols (_TtC/_TtP) found in binary" 5
    bin_hasi "libswift\|SwiftUI" && \
        add_evidence swift "libswift / SwiftUI references found in binary" 4

    # Objective-C — look for ObjC runtime symbols
    bin_hasi "objc_msgSend\|NSObject\|UIKit" && \
        add_evidence objc "Objective-C runtime symbols found in binary" 3
else
    log_warn "Main binary not found. Skipping string analysis."
fi

# ── Step 3: Linked frameworks detection ──────────────────────────────────────
echo ""
echo -e "${BOLD}[ 3/4 ] Checking linked frameworks...${RESET}"

if [[ -d "${APP_DIR}/Frameworks" ]]; then
    FRAMEWORKS_LIST=$(ls "${APP_DIR}/Frameworks/" 2>/dev/null || true)

    echo "$FRAMEWORKS_LIST" | grep -qi "Flutter" && \
        add_evidence flutter "Flutter framework linked" 5
    echo "$FRAMEWORKS_LIST" | grep -qi "React\|RCT" && \
        add_evidence reactnative "React/RCT framework linked" 5
    echo "$FRAMEWORKS_LIST" | grep -qi "Xamarin\|Mono" && \
        add_evidence xamarin "Xamarin/Mono framework linked" 5
    echo "$FRAMEWORKS_LIST" | grep -qi "OutSystems" && \
        add_evidence outsystems "OutSystems framework linked" 5

    # The presence of libswiftCore.dylib confirms the app was compiled with Swift
    find "${APP_DIR}/Frameworks" -name "libswiftCore.dylib" 2>/dev/null | grep -q . && \
        add_evidence swift "libswiftCore.dylib linked (Swift standard library)" 4
    find "${APP_DIR}/Frameworks" -name "libswift*.dylib" 2>/dev/null | grep -q . && \
        add_evidence swift "Swift stdlib dylibs linked" 3
fi

# ── Step 4: Info.plist metadata ───────────────────────────────────────────────
echo ""
echo -e "${BOLD}[ 4/4 ] Reading Info.plist...${RESET}"

PLIST="${APP_DIR}/Info.plist"
if [[ -f "$PLIST" ]]; then
    # Convert binary plist to XML text so we can grep it.
    # Try plutil (available on macOS), then python3, then fall back to strings.
    PLIST_TEXT=""
    if command -v plutil &>/dev/null; then
        PLIST_TEXT=$(plutil -convert xml1 -o - "$PLIST" 2>/dev/null || strings "$PLIST")
    elif command -v python3 &>/dev/null; then
        PLIST_TEXT=$(python3 -c "
import plistlib, sys
try:
    with open('$PLIST','rb') as f:
        data = plistlib.load(f)
    print(str(data))
except Exception:
    sys.exit(1)
" 2>/dev/null || strings "$PLIST")
    else
        PLIST_TEXT=$(strings "$PLIST")
    fi

    echo "$PLIST_TEXT" | grep -qi "flutter" && \
        add_evidence flutter "Flutter reference found in Info.plist" 3
    echo "$PLIST_TEXT" | grep -qi "ReactNative\|react.native" && \
        add_evidence reactnative "React Native reference found in Info.plist" 3
    echo "$PLIST_TEXT" | grep -qi "Xamarin" && \
        add_evidence xamarin "Xamarin reference found in Info.plist" 3
    echo "$PLIST_TEXT" | grep -qi "OutSystems" && \
        add_evidence outsystems "OutSystems reference found in Info.plist" 3
    echo "$PLIST_TEXT" | grep -qi "swift" && \
        add_evidence swift "Swift reference found in Info.plist" 2

    # Extract basic app metadata for the report
    BUNDLE_ID=$(echo "$PLIST_TEXT" | grep -A1 "CFBundleIdentifier" | tail -1 | \
        sed 's/.*<string>\(.*\)<\/string>.*/\1/' 2>/dev/null || echo "N/A")
    MIN_OS=$(echo "$PLIST_TEXT" | \
        grep -A1 "MinimumOSVersion\|LSMinimumSystemVersion" | tail -1 | \
        sed 's/.*<string>\(.*\)<\/string>.*/\1/' 2>/dev/null || echo "N/A")

    log_info "Bundle ID : ${BUNDLE_ID}"
    log_info "Min iOS   : ${MIN_OS}"
fi

# ── Score summary and winner selection ───────────────────────────────────────
echo ""
echo -e "${BOLD}[ Result ] Calculating scores...${RESET}"
echo ""

# Print a simple bar chart of all scores
for key in flutter reactnative xamarin outsystems swift objc; do
    score=$(get_score "$key")
    bar=""
    i=0
    while [[ $i -lt $score && $i -lt 20 ]]; do
        bar="${bar}#"
        i=$((i + 1))
    done
    printf "  %-15s %-20s (%d pts)\n" "${key}" "${bar}" "${score}"
done
echo ""

# Select the framework with the highest accumulated score
WINNER=""
MAX_SCORE=0
for key in flutter reactnative xamarin outsystems swift objc; do
    score=$(get_score "$key")
    if [[ $score -gt $MAX_SCORE ]]; then
        MAX_SCORE=$score
        WINNER=$key
    fi
done

# Map internal key to display name and primary language
case "$WINNER" in
    flutter)
        FRAMEWORK="Flutter"
        LANGUAGE="Dart"
        ;;
    reactnative)
        FRAMEWORK="React Native"
        LANGUAGE="JavaScript / TypeScript"
        ;;
    xamarin)
        FRAMEWORK="Xamarin / .NET MAUI"
        LANGUAGE="C#"
        ;;
    outsystems)
        FRAMEWORK="OutSystems"
        LANGUAGE="OutSystems (Low-Code / JavaScript)"
        ;;
    swift)
        FRAMEWORK="Native iOS"
        LANGUAGE="Swift"
        ;;
    objc)
        FRAMEWORK="Native iOS"
        LANGUAGE="Objective-C"
        ;;
    *)
        FRAMEWORK="Unknown"
        LANGUAGE="Unknown"
        ;;
esac

# Translate score into a human-readable confidence level
if [[ $MAX_SCORE -ge 15 ]]; then
    CONFIDENCE="${GREEN}High (${MAX_SCORE} pts)${RESET}"
elif [[ $MAX_SCORE -ge 7 ]]; then
    CONFIDENCE="${YELLOW}Medium (${MAX_SCORE} pts)${RESET}"
elif [[ $MAX_SCORE -gt 0 ]]; then
    CONFIDENCE="${RED}Low (${MAX_SCORE} pts)${RESET}"
else
    CONFIDENCE="${RED}Inconclusive (0 pts)${RESET}"
fi

# Print the final result box
if [[ -n "$WINNER" && $MAX_SCORE -gt 0 ]]; then
    print_result "$FRAMEWORK" "$LANGUAGE" "$CONFIDENCE" "$(get_evidence "$WINNER")"
else
    echo -e "${RED}Could not identify the framework with confidence.${RESET}"
    echo "The app may be native with too little detectable metadata."
fi

# ── Mixed-language notice (Swift + Objective-C) ───────────────────────────────
# Native iOS apps frequently mix both languages; warn the user when both are detected.
if [[ "$WINNER" == "objc" ]] && [[ $SCORE_SWIFT -gt 0 ]]; then
    echo -e "${YELLOW}Note: Swift indicators were also found. The app may use both languages.${RESET}"
fi
if [[ "$WINNER" == "swift" ]] && [[ $SCORE_OBJC -gt 0 ]]; then
    echo -e "${YELLOW}Note: Objective-C indicators were also found. The app may contain legacy ObjC code.${RESET}"
fi

exit 0
