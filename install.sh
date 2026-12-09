#!/usr/bin/env bash
set -Eeuo pipefail

readonly PRODUCT_NAME="XDL SDK"
# shellcheck source=release-assets.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/release-assets.sh"
readonly MIN_EXTRA_BYTES=$((512 * 1024 * 1024))
readonly SDK_RECORD_FILE="${XDL_SDK_RECORD_FILE:-/usr/local/rpp/doc/creation_timestamp.txt}"
readonly SDK_UNINSTALL_SCRIPT="${XDL_SDK_UNINSTALL_SCRIPT:-/usr/local/rpp/doc/uninstall.sh}"

DOWNLOAD_DIR="${DOWNLOAD_DIR:-$(pwd)/downloads}"
SELECTED_ARCH=""
SDK_ENVIRONMENT="development"
ASSUME_YES=0
CHECK_ONLY=0
DOWNLOAD_ONLY=0
USE_COLOR=1
FAILED_CHECKS=0
ADVISORY_CHECKS=0
PACKAGE_DB_BROKEN=0
DISK_SPACE_FAILED=0
ARTIFACT_BLOCKED=0
CURL_UNAVAILABLE=0
INSTALLED_SDK_VERSION=""
INSTALLED_SDK_STATE="none"
RESIDUAL_SDK_PACKAGES=()
LOCAL_PACKAGE_STATE="missing"

if [[ ! -t 1 || -n "${NO_COLOR:-}" ]]; then
  USE_COLOR=0
fi

if [[ "$USE_COLOR" -eq 1 ]]; then
  C_BLUE=$'\033[1;34m'
  C_GREEN=$'\033[1;32m'
  C_YELLOW=$'\033[1;33m'
  C_RED=$'\033[1;31m'
  C_BOLD=$'\033[1m'
  C_RESET=$'\033[0m'
else
  C_BLUE="" C_GREEN="" C_YELLOW="" C_RED="" C_BOLD="" C_RESET=""
fi

usage() {
  cat <<EOF
${PRODUCT_NAME} ${SDK_VERSION} Installer

Usage:
  bash install.sh [options]

Options:
  --arch x86_64|aarch64  Select SDK architecture (default: detect host)
  --environment development|deployment
                          Development is the default; deployment runs exported GraphIR
  --check-only            Print the complete readiness report; change nothing
  --download-only         Check, verify, and download without installing
  --download-dir DIR      Store the installer in DIR (default: ./downloads)
  -y, --yes               Approve dependency and SDK installation prompts
  --no-color              Disable ANSI colors
  -h, --help              Show this help

Examples:
  bash install.sh --check-only
  bash install.sh
  bash install.sh --arch aarch64
  bash install.sh --download-only
  bash install.sh --yes
EOF
}

banner() {
  printf '\n%s' "$C_BLUE"
  printf '%s\n' '============================================================'
  printf '  %s %s\n' "$PRODUCT_NAME" "$SDK_VERSION"
  printf '  Easy setup for Ubuntu / Debian\n'
  printf '%s%s\n\n' '============================================================' "$C_RESET"
}

section() {
  printf '\n%s[%s]%s %s\n' "$C_BLUE" "$1" "$C_RESET" "$2"
}

info() { printf '%sINFO%s  %s\n' "$C_BLUE" "$C_RESET" "$*"; }
warn() { printf '%sWARN%s  %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
success() { printf '%sOK%s    %s\n' "$C_GREEN" "$C_RESET" "$*"; }

install_phase() {
  local number="$1" title="$2" description="$3"
  printf '\n%s%s%s\n' "$C_BLUE" "$C_BOLD" '------------------------------------------------------------'
  printf '  STEP %s/5  %s\n' "$number" "$title"
  printf '%s%s\n' '------------------------------------------------------------' "$C_RESET"
  printf '  %s\n' "$description"
}

fail() {
  printf '%sERROR%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
  exit 1
}

status_row() {
  local item="$1" status="$2" details="$3" color="$C_GREEN"
  case "$status" in
    MISSING|FAILED|BLOCKED) color="$C_RED" ;;
    WARNING|SKIPPED|WAITING|NOT\ FOUND) color="$C_YELLOW" ;;
  esac
  printf '  %-42s %s%-10s%s %s\n' "$item" "$color" "$status" "$C_RESET" "$details"
}

normalize_arch() {
  case "$1" in
    amd64|x86_64) printf 'x86_64' ;;
    arm64|aarch64) printf 'aarch64' ;;
    *) printf '%s' "$1" ;;
  esac
}

human_bytes() {
  awk -v bytes="$1" 'BEGIN {printf "%.1f GiB", bytes / 1073741824}'
}

run_as_root() {
  if [[ "$EUID" -eq 0 ]]; then
    "$@"
  else
    command -v sudo >/dev/null || fail "sudo is required for this operation"
    sudo "$@"
  fi
}

package_status() {
  dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null || true
}

package_installed() {
  package_status "$1" | grep -q '^ii '
}

artifact_reachable() {
  curl --fail --location --silent --head --connect-timeout 10 --max-time 30 \
    "$1" >/dev/null 2>&1 && return 0
  curl --fail --location --silent --connect-timeout 10 --max-time 30 \
    --range 0-0 --max-filesize 1048576 --output /dev/null "$1" 2>/dev/null
}

installed_sdk_packages() {
  { dpkg-query -W -f='${db:Status-Abbrev} ${binary:Package}\n' 2>/dev/null || true; } |
    awk '
      ($1 == "ii" || $1 == "rc") {
        package=$2
        sub(/:.*/, "", package)
        if (package ~ /^(azurengine-|xdl-|rpp-)/) print package
      }
    ' | sort -u
}

detect_installed_sdk() {
  INSTALLED_SDK_VERSION=""
  INSTALLED_SDK_STATE="none"
  RESIDUAL_SDK_PACKAGES=()
  mapfile -t RESIDUAL_SDK_PACKAGES < <(installed_sdk_packages)

  if [[ -r "$SDK_RECORD_FILE" ]]; then
    INSTALLED_SDK_VERSION="$(awk -F ':[[:space:]]*' '
      tolower($1) == "version" {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}
    ' "$SDK_RECORD_FILE")"
  fi

  if [[ "$SDK_ENVIRONMENT" == "deployment" ]]; then
    if [[ -e "$SDK_RECORD_FILE" || -e "$SDK_UNINSTALL_SCRIPT" ]] || (( ${#RESIDUAL_SDK_PACKAGES[@]} > 0 )); then
      INSTALLED_SDK_STATE="deployment_conflict"
    fi
    return
  fi

  if [[ -z "$INSTALLED_SDK_VERSION" ]]; then
    if [[ -e "$SDK_RECORD_FILE" || -e "$SDK_UNINSTALL_SCRIPT" ]]; then
      INSTALLED_SDK_STATE="unknown"
    elif (( ${#RESIDUAL_SDK_PACKAGES[@]} > 0 )); then
      INSTALLED_SDK_STATE="residual"
    fi
    return
  fi

  if dpkg --compare-versions "$INSTALLED_SDK_VERSION" eq "$SDK_PACKAGE_VERSION"; then
    INSTALLED_SDK_STATE="same"
  elif dpkg --compare-versions "$INSTALLED_SDK_VERSION" lt "$SDK_PACKAGE_VERSION"; then
    INSTALLED_SDK_STATE="older"
  else
    INSTALLED_SDK_STATE="newer"
  fi
}

inspect_installed_sdk() {
  detect_installed_sdk
  section "CURRENT" "Current XDL SDK"
  printf '  %-42s %-10s %s\n' "CHECK" "STATUS" "DETAILS"
  case "$INSTALLED_SDK_STATE" in
    none)
      status_row "Installed SDK" "OK" "none detected"
      ;;
    same)
      status_row "Installed SDK" "OK" "version $INSTALLED_SDK_VERSION is already installed"
      ;;
    older)
      if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
        status_row "Installed SDK" "WARNING" "version $INSTALLED_SDK_VERSION detected; download-only mode will not change it"
      else
        status_row "Installed SDK" "WARNING" "version $INSTALLED_SDK_VERSION will be uninstalled before $SDK_VERSION"
      fi
      ;;
    newer)
      if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
        status_row "Installed SDK" "WARNING" "newer version $INSTALLED_SDK_VERSION detected; download-only mode will not change it"
      else
        status_row "Installed SDK" "BLOCKED" "installed $INSTALLED_SDK_VERSION is newer than requested $SDK_VERSION"
        FAILED_CHECKS=$((FAILED_CHECKS + 1))
      fi
      ;;
    unknown)
      if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
        status_row "Installed SDK" "WARNING" "installation detected, but its version could not be determined"
      else
        status_row "Installed SDK" "BLOCKED" "installation detected, but its version could not be determined"
        FAILED_CHECKS=$((FAILED_CHECKS + 1))
      fi
      ;;
    deployment_conflict)
      if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
        status_row "Installed SDK" "WARNING" "existing installation will be kept"
      else
        status_row "Installed SDK" "BLOCKED" "use a clean deployment host or remove the existing SDK first"
        FAILED_CHECKS=$((FAILED_CHECKS + 1))
      fi
      ;;
    residual)
      if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
        status_row "Previous SDK remnants" "WARNING" "${#RESIDUAL_SDK_PACKAGES[@]} package(s) detected; download-only mode will not change them"
      elif [[ "$CHECK_ONLY" -eq 1 ]]; then
        status_row "Previous SDK remnants" "BLOCKED" "${#RESIDUAL_SDK_PACKAGES[@]} package(s) must be cleaned before installation"
        FAILED_CHECKS=$((FAILED_CHECKS + 1))
      else
        status_row "Previous SDK remnants" "WARNING" "${#RESIDUAL_SDK_PACKAGES[@]} package(s) will be cleaned before installation"
      fi
      printf '      Detected package(s): %s\n' "${RESIDUAL_SDK_PACKAGES[*]}"
      ;;
  esac
}

cleanup_residual_sdk_packages() {
  local approval_already_given="${1:-0}"
  [[ "$INSTALLED_SDK_STATE" == "residual" && "$DOWNLOAD_ONLY" -eq 0 && "$CHECK_ONLY" -eq 0 ]] || return 0

  section "CLEANUP" "Removing remnants from the previous SDK"
  printf '  The following package(s) must be removed before a clean installation:\n'
  printf '    - %s\n' "${RESIDUAL_SDK_PACKAGES[@]}"

  if [[ "$ASSUME_YES" -eq 0 && "$approval_already_given" -eq 0 ]]; then
    read -r -p "Clean these previous SDK remnants and continue? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || fail "cleanup was not approved; the system was not changed"
  fi

  info "Cleaning previous SDK packages and waiting for APT to finish"
  run_as_root apt-get purge -y "${RESIDUAL_SDK_PACKAGES[@]}"
  detect_installed_sdk
  [[ "$INSTALLED_SDK_STATE" == "none" ]] || fail "previous SDK remnants are still present; review the package-manager output before retrying"
  success "Previous SDK remnants were removed successfully"
}

print_same_version_result() {
  section "RESULT" "XDL SDK is ready to use"
  printf '  %-24s %s\n' "Installed version" "$INSTALLED_SDK_VERSION"
  printf '  %-24s %s\n' "Version" "$SDK_VERSION"
  printf '  %-24s %s\n' "Selected package" "${SDK_FILES[0]}"
  printf '  %-24s %s%s%s\n' "Required action" "$C_GREEN" "None — the requested SDK is already installed" "$C_RESET"

  printf '\n%sOPTIONAL: REINSTALL THIS VERSION%s\n' "$C_BOLD" "$C_RESET"
  printf 'Use these steps only when you intentionally need a clean reinstall.\n\n'
  printf '  %sStep 1 — Uninstall the current SDK%s\n' "$C_BOLD" "$C_RESET"
  printf '    bash uninstall.sh\n\n'
  printf '  %sIMPORTANT:%s Wait until the uninstall command finishes successfully.\n' "$C_YELLOW" "$C_RESET"
  printf '  Do not start installation while uninstall is still running.\n\n'
  printf '  %sStep 2 — Run the installer again%s\n' "$C_BOLD" "$C_RESET"
  print_install_command
}

parse_options() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --arch)
        [[ $# -ge 2 ]] || fail "--arch requires a value"
        SELECTED_ARCH="$(normalize_arch "$2")"
        shift 2
        ;;
      --environment)
        [[ $# -ge 2 ]] || fail "--environment requires development or deployment"
        SDK_ENVIRONMENT="$2"
        shift 2
        ;;
      --check-only) CHECK_ONLY=1; shift ;;
      --download-only) DOWNLOAD_ONLY=1; shift ;;
      --download-dir)
        [[ $# -ge 2 ]] || fail "--download-dir requires a value"
        DOWNLOAD_DIR="$2"
        shift 2
        ;;
      -y|--yes) ASSUME_YES=1; shift ;;
      --no-color)
        USE_COLOR=0
        C_BLUE="" C_GREEN="" C_YELLOW="" C_RED="" C_BOLD="" C_RESET=""
        shift
        ;;
      -h|--help) usage; exit 0 ;;
      *) fail "unknown option: $1 (use --help)" ;;
    esac
  done
  if [[ "$CHECK_ONLY" -eq 1 && "$DOWNLOAD_ONLY" -eq 1 ]]; then
    fail "--check-only and --download-only cannot be used together"
  fi
}

select_artifact() {
  [[ -n "$SELECTED_ARCH" ]] || SELECTED_ARCH="$(normalize_arch "$(uname -m)")"
  case "$SELECTED_ARCH" in
    x86_64|aarch64) ;;
    *) fail "unsupported architecture '$SELECTED_ARCH'; choose x86_64 or aarch64" ;;
  esac
  case "$SDK_ENVIRONMENT" in
    development|deployment) ;;
    *) fail "unsupported environment '$SDK_ENVIRONMENT'; choose development or deployment" ;;
  esac

  SDK_FILES=() SDK_URLS=() SDK_HASHES=() SDK_SIZES=() SDK_DEB_IDS=() SDK_DEB_VERSIONS=()
  local arch environment filename size hash version package
  while IFS=' ' read -r arch environment filename size hash version package; do
    [[ "$arch" == "$SELECTED_ARCH" && "$environment" == "$SDK_ENVIRONMENT" ]] || continue
    SDK_FILES+=("$filename")
    SDK_URLS+=("https://github.com/xdltek/xdl-sdk/releases/download/${SDK_RELEASE_TAG}/${filename}")
    SDK_HASHES+=("$hash")
    SDK_SIZES+=("$size")
    SDK_DEB_IDS+=("$package")
    SDK_DEB_VERSIONS+=("$version")
  done <<< "$SDK_ARTIFACTS"
  if [[ "$SDK_ENVIRONMENT" == "deployment" ]]; then
    (( ${#SDK_FILES[@]} >= 3 )) || fail "deployment package list is incomplete"
    # Release-scoped storage avoids collisions between Debian packages whose versions are reused.
    DOWNLOAD_DIR="$DOWNLOAD_DIR/$SDK_VERSION/$SELECTED_ARCH/deployment"
  else
    (( ${#SDK_FILES[@]} == 1 )) || fail "development package list is incomplete"
  fi
  DOWNLOAD_DIR="$(realpath -m -- "$DOWNLOAD_DIR")"
  SDK_PACKAGE_VERSION="${SDK_DEB_VERSIONS[0]}"
}

inspect_system() {
  section "SYSTEM" "Your computer"
  printf '  %-42s %-10s %s\n' "CHECK" "STATUS" "DETAILS"

  if [[ ! -r /etc/os-release ]]; then
    status_row "Operating system" "FAILED" "/etc/os-release is unavailable"
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
    return
  fi

  # shellcheck disable=SC1091
  . /etc/os-release
  OS_NAME="${PRETTY_NAME:-${ID:-unknown}}"
  case "${ID:-}" in
    ubuntu|debian) status_row "Operating system" "OK" "$OS_NAME" ;;
    *)
      status_row "Operating system" "FAILED" "$OS_NAME (Ubuntu/Debian required)"
      FAILED_CHECKS=$((FAILED_CHECKS + 1))
      ;;
  esac

  HOST_ARCH="$(normalize_arch "$(uname -m)")"
  if [[ "$HOST_ARCH" == "$SELECTED_ARCH" ]]; then
    status_row "Computer type" "OK" "64-bit ${HOST_ARCH}"
  elif [[ "$DOWNLOAD_ONLY" -eq 1 || "$CHECK_ONLY" -eq 1 ]]; then
    status_row "Computer type" "WARNING" "computer=$HOST_ARCH, package=$SELECTED_ARCH"
  else
    status_row "Computer type" "FAILED" "computer=$HOST_ARCH, package=$SELECTED_ARCH"
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
  fi

  if command -v dpkg >/dev/null && command -v dpkg-query >/dev/null && command -v apt-get >/dev/null; then
    :
  else
    status_row "Software installation service" "FAILED" "required system service is unavailable"
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
  fi

  local audit_output=""
  if command -v dpkg >/dev/null; then
    audit_output="$(dpkg --audit 2>/dev/null || true)"
  fi
  if [[ -z "$audit_output" ]]; then
    if command -v dpkg >/dev/null && command -v dpkg-query >/dev/null && command -v apt-get >/dev/null; then
      status_row "System services" "OK" "ready"
    fi
  else
    status_row "System software status" "BLOCKED" "repair is required before installation"
    printf '%s\n' "$audit_output" | sed 's/^/      /'
    PACKAGE_DB_BROKEN=1
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
  fi

  if [[ "$DOWNLOAD_ONLY" -eq 1 || "$CHECK_ONLY" -eq 1 ]]; then
    :
  elif [[ "$EUID" -eq 0 ]]; then
    status_row "Installation permission" "OK" "available"
  elif command -v sudo >/dev/null; then
    status_row "Installation permission" "OK" "available"
  else
    status_row "Installation permission" "FAILED" "administrator access is required"
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
  fi
}

build_dependency_list() {
  # Only list packages used directly by this wrapper. The SDK .run installer and
  # its Debian packages resolve runtime, compiler, DKMS, and kernel dependencies.
  DEP_NAMES=(coreutils)
  DEP_PURPOSES=("file size and SHA-256 verification tools")
  if [[ "$LOCAL_PACKAGE_STATE" != "verified" ]]; then
    DEP_NAMES=(curl ca-certificates "${DEP_NAMES[@]}")
    DEP_PURPOSES=("secure SDK download" "TLS certificate validation" "${DEP_PURPOSES[@]}")
  fi
}

inspect_dependencies() {
  MISSING_PACKAGES=()
  local index package
  for index in "${!DEP_NAMES[@]}"; do
    package="${DEP_NAMES[$index]}"
    if ! package_installed "$package"; then
      MISSING_PACKAGES+=("$package")
      ADVISORY_CHECKS=$((ADVISORY_CHECKS + 1))
    fi
  done

  section "REQUIREMENTS" "Installation requirements"
  if (( ${#MISSING_PACKAGES[@]} == 0 )); then
    status_row "Required setup tools" "OK" "available"
    return
  fi

  printf '  %-42s %-10s %s\n' "MISSING ITEM" "STATUS" "WHY IT IS NEEDED"
  for index in "${!MISSING_PACKAGES[@]}"; do
    package="${MISSING_PACKAGES[$index]}"
    local purpose="required by this installer"
    local dep_index
    for dep_index in "${!DEP_NAMES[@]}"; do
      if [[ "${DEP_NAMES[$dep_index]}" == "$package" ]]; then
        purpose="${DEP_PURPOSES[$dep_index]}"
        break
      fi
    done
    status_row "$package" "WARNING" "$purpose"
  done
}

install_missing_dependencies() {
  if (( ${#MISSING_PACKAGES[@]} == 0 )); then
    return 0
  fi

  if [[ "$CHECK_ONLY" -eq 1 ]]; then
    return
  fi

  if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
    print_remediation
    fail "Install the listed tools, then retry the download"
  fi

  warn "Missing required packages: ${MISSING_PACKAGES[*]}"
  if [[ "$ASSUME_YES" -eq 0 ]]; then
    read -r -p "Install the missing packages with APT now? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || fail "dependencies are not ready; installation cancelled"
  fi

  section "ACTION" "Installing prerequisites"
  run_as_root apt-get update
  run_as_root apt-get install -y "${MISSING_PACKAGES[@]}"

  local package
  for package in "${MISSING_PACKAGES[@]}"; do
    package_installed "$package" || fail "package '$package' is still not correctly installed"
  done
  success "All required packages are installed"
  inspect_dependencies
}

inspect_download_readiness() {
  section "PACKAGE" "SDK installation files"
  printf '  %-42s %-10s %s\n' "CHECK" "STATUS" "DETAILS"

  if [[ "$LOCAL_PACKAGE_STATE" == "verified" ]]; then
    status_row "Installation files" "OK" "${#SDK_FILES[@]} local file(s) verified by SHA-256"
  elif [[ "$LOCAL_PACKAGE_STATE" == "invalid" ]]; then
    status_row "Local SDK files" "WARNING" "a file failed integrity verification and needs replacement"
  else
    status_row "Local SDK files" "NOT FOUND" "download required for ${#SDK_PENDING[@]} file(s)"
  fi

  local available required disk_path index url_failed=0
  disk_path="$DOWNLOAD_DIR"
  if [[ "$CHECK_ONLY" -eq 0 ]]; then
    mkdir -p "$DOWNLOAD_DIR"
  else
    while [[ ! -e "$disk_path" && "$disk_path" != "/" ]]; do
      disk_path="$(dirname "$disk_path")"
    done
  fi
  available="$(df -PB1 "$disk_path" | awk 'NR==2 {print $4}')"
  required=$MIN_EXTRA_BYTES
  for index in "${SDK_PENDING[@]}"; do
    required=$((required + SDK_SIZES[index]))
  done
  if [[ "$available" =~ ^[0-9]+$ ]] && (( available >= required )); then
    status_row "Free disk space" "OK" "$(human_bytes "$available") available"
  else
    status_row "Free disk space" "FAILED" "$(human_bytes "${available:-0}") available; $(human_bytes "$required") required"
    DISK_SPACE_FAILED=1
    FAILED_CHECKS=$((FAILED_CHECKS + 1))
  fi

  if [[ "$LOCAL_PACKAGE_STATE" != "verified" ]]; then
    if [[ -n "${https_proxy:-${HTTPS_PROXY:-}}" ]]; then
      status_row "HTTPS proxy" "OK" "configured"
    else
      status_row "HTTPS proxy" "SKIPPED" "direct connection"
    fi

    if ! package_installed curl || ! command -v curl >/dev/null; then
      status_row "Artifact server" "WAITING" "install curl, then check the SDK URL"
      CURL_UNAVAILABLE=1
    else
      for index in "${SDK_PENDING[@]}"; do
        if ! artifact_reachable "${SDK_URLS[index]}"; then
          status_row "Release download" "BLOCKED" "${SDK_FILES[index]} is unavailable"
          url_failed=1
        fi
      done
      if (( url_failed )); then
        ARTIFACT_BLOCKED=1
        FAILED_CHECKS=$((FAILED_CHECKS + 1))
      else
        status_row "Release downloads" "OK" "required files are reachable"
      fi
    fi
  fi

}

print_plan() {
  local operation_mode="download and install"
  [[ "$LOCAL_PACKAGE_STATE" == "verified" ]] && operation_mode="install verified local package"
  [[ "$DOWNLOAD_ONLY" -eq 1 ]] && operation_mode="download only"
  [[ "$CHECK_ONLY" -eq 1 ]] && operation_mode="readiness check only"
  if [[ "$CHECK_ONLY" -eq 1 ]]; then
    section "SUMMARY" "What will be installed"
  else
    section "SUMMARY" "Installation plan"
  fi
  printf '  %-24s %s\n' "Product" "$PRODUCT_NAME"
  printf '  %-24s %s\n' "Version" "$SDK_VERSION"
  printf '  %-24s %s\n' "Environment" "$SDK_ENVIRONMENT"
  printf '  %-24s %s\n' "Operating system" "$OS_NAME"
  printf '  %-24s %s\n' "Architecture" "$SELECTED_ARCH"
  printf '  %-24s %s\n' "Package" "${SDK_FILES[*]}"
  if [[ "$LOCAL_PACKAGE_STATE" == "verified" ]]; then
    printf '  %-24s %s\n' "Package source" "verified local package"
  else
    printf '  %-24s %s\n' "Package source" "online download"
  fi
  if [[ "$CHECK_ONLY" -eq 0 ]]; then
    printf '  %-24s %s\n' "Download directory" "$DOWNLOAD_DIR"
  fi
  printf '  %-24s %s\n' "Device driver" "included"
  case "$INSTALLED_SDK_STATE" in
    none) printf '  %-24s %s\n' "Existing SDK" "none" ;;
    same) printf '  %-24s %s\n' "Existing SDK" "$INSTALLED_SDK_VERSION (already installed)" ;;
    older)
      printf '  %-24s %s\n' "Existing SDK" "$INSTALLED_SDK_VERSION"
      if [[ "$DOWNLOAD_ONLY" -eq 0 ]]; then
        printf '  %-24s %s\n' "Upgrade action" "finish uninstalling $INSTALLED_SDK_VERSION, then install $SDK_VERSION"
      fi
      ;;
    newer) printf '  %-24s %s\n' "Existing SDK" "$INSTALLED_SDK_VERSION (newer than requested)" ;;
    unknown) printf '  %-24s %s\n' "Existing SDK" "detected; version unknown" ;;
    residual) printf '  %-24s %s\n' "Existing SDK" "previous package remnants detected" ;;
    deployment_conflict) printf '  %-24s %s\n' "Existing SDK" "use a clean host or remove the existing SDK first" ;;
  esac
  printf '  %-24s %s\n' "Operation" "$operation_mode"
}

print_remediation() {
  section "ACTION REQUIRED" "What you need to do"

  if [[ "$PACKAGE_DB_BROKEN" -eq 1 ]]; then
    printf '\n  Repair the Debian package database:\n\n'
    printf '    sudo apt --fix-broken install -y\n'
    printf '    sudo dpkg --configure -a\n'
  fi

  if (( ${#MISSING_PACKAGES[@]} > 0 )); then
    printf '\n  Install all missing packages:\n\n'
    printf '    sudo apt update\n'
    printf '    sudo apt install -y'
    printf ' %q' "${MISSING_PACKAGES[@]}"
    printf '\n'

  elif [[ "$CURL_UNAVAILABLE" -eq 1 ]]; then
    printf '\n  Restore the required download command:\n\n'
    printf '    sudo apt update\n'
    printf '    sudo apt install --reinstall -y curl\n'
  fi

  if [[ "$DISK_SPACE_FAILED" -eq 1 ]]; then
    printf '\n  Free disk space in or move the download directory: %s\n' "$DOWNLOAD_DIR"
    printf '  You can select another location with --download-dir.\n'
  fi

  if [[ "$ARTIFACT_BLOCKED" -eq 1 ]]; then
    printf '\n  Check the release assets at https://github.com/xdltek/xdl-sdk/releases/tag/%s\n' "$SDK_RELEASE_TAG"
    printf '  If your network requires a proxy, configure https_proxy before running the check again.\n'
  fi

  if [[ "$INSTALLED_SDK_STATE" == "newer" ]]; then
    printf '\n  A newer SDK is installed. To switch versions, uninstall it first:\n\n'
    printf '    bash uninstall.sh\n'
    printf '\n  Wait for uninstall to finish, then run this installer again.\n'
  elif [[ "$INSTALLED_SDK_STATE" == "unknown" ]]; then
    printf '\n  An existing SDK installation was detected, but its version is unknown.\n'
    printf '  Contact XDL Technical Support or uninstall it before continuing:\n\n'
    printf '    bash uninstall.sh\n'
  elif [[ "$INSTALLED_SDK_STATE" == "residual" ]]; then
    printf '\n  Clean all detected remnants with one command:\n\n'
    printf '    bash uninstall.sh\n'
    printf '\n  A normal installation can also perform this cleanup after confirmation.\n'
  elif [[ "$INSTALLED_SDK_STATE" == "deployment_conflict" ]]; then
    printf '\n  Use a clean deployment host, or run bash uninstall.sh on the target and then retry.\n'
  fi

  printf '\n  Re-run the read-only assessment after completing the actions above:\n\n'
  print_install_command --check-only
}

print_install_command() {
  printf '    bash install.sh --environment %q --arch %q --download-dir %q' \
    "$SDK_ENVIRONMENT" "$SELECTED_ARCH" "$ORIGINAL_DOWNLOAD_DIR"
  if (( $# )); then printf ' %q' "$@"; fi
  printf '\n\n'
}

print_ready_result() {
  printf '\n%s%s' "$C_GREEN" "$C_BOLD"
  printf '%s\n' '============================================================'
  if [[ "$SELECTED_ARCH" == "$HOST_ARCH" ]]; then
    printf '  READY TO INSTALL XDL SDK %s\n' "$SDK_VERSION"
  else
    printf '  SDK FILES CHECKED FOR %s\n' "$SELECTED_ARCH"
  fi
  printf '%s%s\n' '============================================================' "$C_RESET"
  if [[ "$SELECTED_ARCH" != "$HOST_ARCH" ]]; then
    printf '  Run the installation command on a %s computer.\n' "$SELECTED_ARCH"
  elif [[ "$LOCAL_PACKAGE_STATE" == "verified" ]]; then
    printf '  The required local files passed integrity verification.\n'
  else
    printf '  The installer will download and verify the required files during setup.\n'
  fi
  printf '  No changes were made during this check.\n\n'
  printf '  %sNext step:%s\n' "$C_BOLD" "$C_RESET"
  print_install_command
}

confirm_plan() {
  [[ "$ASSUME_YES" -eq 1 ]] && return
  printf '\n%sAll prerequisite checks passed.%s\n' "$C_GREEN" "$C_RESET"
  read -r -p "Continue with this plan? [y/N] " answer
  [[ "$answer" =~ ^[Yy]$ ]] || fail "installation cancelled by user"
}

uninstall_older_sdk() {
  [[ "$INSTALLED_SDK_STATE" == "older" && "$DOWNLOAD_ONLY" -eq 0 ]] || return 0

  warn "Installed SDK $INSTALLED_SDK_VERSION is older than requested $SDK_VERSION."
  warn "The old SDK must finish uninstalling before the new SDK installation starts."
  [[ -f "$SDK_UNINSTALL_SCRIPT" ]] || fail "uninstall script is missing: $SDK_UNINSTALL_SCRIPT"

  if [[ "$ASSUME_YES" -eq 0 ]]; then
    read -r -p "Uninstall SDK $INSTALLED_SDK_VERSION and continue with $SDK_VERSION? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || fail "upgrade cancelled; the installed SDK was not changed"
  fi

  section "UNINSTALL" "Removing XDL SDK $INSTALLED_SDK_VERSION"
  info "Running the SDK uninstall script and waiting for it to finish"
  run_as_root bash "$SDK_UNINSTALL_SCRIPT" || fail "SDK uninstall failed; the new SDK was not installed"
  success "SDK $INSTALLED_SDK_VERSION uninstall process completed"

  [[ ! -e "$SDK_RECORD_FILE" ]] || fail "the previous SDK installation record still exists; finish uninstalling it, then run install.sh again"
  detect_installed_sdk
  if [[ "$INSTALLED_SDK_STATE" == "residual" ]]; then
    warn "The SDK uninstaller left package remnants; completing cleanup before installation"
    cleanup_residual_sdk_packages 1
  fi
  [[ "$INSTALLED_SDK_STATE" == "none" ]] || fail "the previous SDK was not fully removed; the new SDK was not installed"
  success "Previous SDK removal verified; starting the new installation workflow"
}

verify_installer() {
  local path="$1" index="$2" actual_size actual_sha256
  [[ -f "$path" && -s "$path" ]] || return 1
  actual_size="$(stat -c %s -- "$path")" || return 1
  [[ "$actual_size" == "${SDK_SIZES[index]}" ]] || return 1
  actual_sha256="$(sha256sum < "$path")" || return 1
  [[ "${actual_sha256%% *}" == "${SDK_HASHES[index]}" ]]
}

inspect_local_package() {
  local index path
  SDK_PENDING=()
  LOCAL_PACKAGE_STATE="verified"
  for index in "${!SDK_FILES[@]}"; do
    path="$DOWNLOAD_DIR/${SDK_FILES[index]}"
    if ! verify_installer "$path" "$index"; then
      SDK_PENDING+=("$index")
      if [[ -e "$path" ]]; then
        LOCAL_PACKAGE_STATE="invalid"
      elif [[ "$LOCAL_PACKAGE_STATE" == "verified" ]]; then
        LOCAL_PACKAGE_STATE="missing"
      fi
    fi
  done
}

download_sdk() {
  local index path
  SDK_PATHS=()
  section "PREPARE" "Preparing the SDK files"
  trap 'if [[ -n "${TEMP_PATH:-}" ]]; then rm -f -- "$TEMP_PATH"; fi' EXIT
  for index in "${!SDK_FILES[@]}"; do
    path="$DOWNLOAD_DIR/${SDK_FILES[index]}"
    if ! verify_installer "$path" "$index"; then
      TEMP_PATH="$(mktemp -- "$DOWNLOAD_DIR/.sdk-download.XXXXXX")"
      info "Downloading ${SDK_FILES[index]}"
      curl --fail --location --show-error --progress-bar --retry 3 --retry-delay 2 \
        --output "$TEMP_PATH" "${SDK_URLS[index]}" || fail "could not download ${SDK_FILES[index]}"
      verify_installer "$TEMP_PATH" "$index" || fail "integrity check failed for ${SDK_FILES[index]}"
      chmod 644 -- "$TEMP_PATH"
      mv -fT -- "$TEMP_PATH" "$path"
      TEMP_PATH=""
    fi
    SDK_PATHS+=("$path")
    success "Verified ${SDK_FILES[index]}"
  done
}

install_deployment() {
  local index installed
  section "INSTALL" "Installing the GraphIR deployment environment"
  INSTALL_LOG="$(mktemp -- "$DOWNLOAD_DIR/install-XXXXXXXX.log")"
  info "Installing the device driver, runtime, and device monitor."
  if ! run_as_root apt-get install -y --no-remove "${SDK_PATHS[@]}" 2>&1 | tee -a "$INSTALL_LOG"; then
    fail "Deployment installation did not complete. Review $INSTALL_LOG"
  fi
  for index in "${!SDK_DEB_IDS[@]}"; do
    installed="$(dpkg-query -W -f='${db:Status-Abbrev} ${Version}' "${SDK_DEB_IDS[index]}")" ||
      fail "Could not verify ${SDK_DEB_IDS[index]}. Review $INSTALL_LOG"
    [[ "$installed" == "ii  ${SDK_DEB_VERSIONS[index]}" ]] ||
      fail "${SDK_DEB_IDS[index]} is not installed at the expected version. Review $INSTALL_LOG"
  done
  success "Deployment packages installed. Restart when convenient, then verify device access:"
  printf '%s\n' '    LD_LIBRARY_PATH="/usr/local/rpp/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ae-smi'
  info "Run your exported GraphIR with the same library path."
  info "Installation log: $INSTALL_LOG"
}

install_sdk() {
  local args=() install_status log_status
  [[ "$ASSUME_YES" -eq 1 ]] && args+=(-i -y)

  section "INSTALL" "Installing ${PRODUCT_NAME} ${SDK_VERSION}"
  INSTALL_LOG="$DOWNLOAD_DIR/install-$(date '+%Y%m%d-%H%M%S').log"
  info "A complete installation log will be saved to: $INSTALL_LOG"

  set +e
  run_as_root bash "${SDK_PATHS[0]}" "${args[@]}" 2>&1 | tee "$INSTALL_LOG" | format_sdk_output
  local pipeline_status=("${PIPESTATUS[@]}")
  set -e
  install_status="${pipeline_status[0]}"
  log_status="${pipeline_status[1]}"

  [[ "$log_status" -eq 0 ]] || warn "The SDK installation ran, but the support log could not be saved completely."
  [[ "$install_status" -eq 0 ]] || fail "SDK installation did not complete. Review the highlighted error above or share this log with XDL Support: $INSTALL_LOG"
  success "SDK installer completed"
}

format_sdk_output() {
  local line phase=0 driver_completed=0 previous_blank=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$line" ]]; then
      if [[ "$previous_blank" -eq 0 ]]; then printf '\n'; fi
      previous_blank=1
      continue
    fi
    previous_blank=0
    case "$line" in
      "Starting installation..."|"extracting package...")
        if [[ "$phase" -lt 1 ]]; then
          install_phase 1 "Preparing installation files" "Unpacking the verified SDK package. This may take a few minutes."
          phase=1
        fi
        ;;
      *"step 1/2: copying payload"*)
        info "Reading the SDK package..."
        ;;
      *"this can take several minutes"*|*"progress below if the system supports it"*|*"records in"|*"records out")
        ;;
      *"bytes"*" copied,"*)
        ;;
      *"payload copied"*)
        success "SDK package read successfully"
        ;;
      *"step 2/2: decompressing archive"*)
        info "Unpacking installation files..."
        ;;
      *"progress updates every"*)
        ;;
      *"extraction completed"*)
        success "Installation files are ready"
        ;;
      "current version:"*|"Current Azurengine SDK version:"*|"auto-confirmation?"*|"packaging system name:"*|"Directory /var/cache/azurengine/ already exists.")
        ;;
      *"apt does not have a stable CLI interface"*)
        ;;
      "installing prerequisites...")
        install_phase 2 "Checking system components" "Confirming the software components required by XDL SDK."
        phase=2
        ;;
      "installing prerequisites for video engine and deepsort...")
        info "Checking multimedia components..."
        ;;
      "installed all prerequisites.")
        success "Required system components are ready"
        ;;
      正在选中未选择的软件包*|Selecting\ previously\ unselected\ package*)
        if [[ "$driver_completed" -eq 1 && "$phase" -lt 5 ]]; then
          install_phase 5 "Finalizing the SDK" "Installing the remaining SDK components and system configuration."
          phase=5
        elif [[ "$phase" -lt 3 ]]; then
          install_phase 3 "Installing SDK components" "Installing XDL runtime, tools, and supporting components."
          phase=3
        fi
        printf '%s\n' "$line"
        ;;
      "Building module:")
        install_phase 4 "Installing the device driver" "Building the driver for the current Linux system. This can take several minutes."
        phase=4
        ;;
      "DKMS: build completed.")
        success "Device driver built successfully"
        ;;
      "DKMS: install completed.")
        success "Device driver installed successfully"
        driver_completed=1
        ;;
      "Installation completed.")
        printf '\n%s%s%s\n' "$C_GREEN" "$C_BOLD" '============================================================'
        printf '  SDK FILE INSTALLATION COMPLETED\n'
        printf '%s%s\n' '============================================================' "$C_RESET"
        ;;
      *[Ee][Rr][Rr][Oo][Rr]*|*失败*|*错误*)
        printf '%s%s%s\n' "$C_RED" "$line" "$C_RESET"
        ;;
      *[Ww][Aa][Rr][Nn][Ii][Nn][Gg]*|*"not a symbolic link"*|*不是符号链接*|*警告*)
        printf '%s%s%s\n' "$C_YELLOW" "$line" "$C_RESET"
        ;;
      *)
        printf '%s\n' "$line"
        ;;
    esac
  done
}

post_install_guidance() {
  section "COMPLETE" "Installation result"
  if [[ -r /usr/local/rpp/doc/creation_timestamp.txt ]]; then
    status_row "XDL SDK" "OK" "version $SDK_VERSION installed"
  else
    status_row "XDL SDK" "WARNING" "installation finished; version record was not found"
  fi

  local package_count
  package_count="$(dpkg-query -W -f='${db:Status-Abbrev} ${binary:Package}\n' 2>/dev/null | awk '$1 == "ii" && $2 ~ /(rpp|azurengine|xdl)/ {count++} END {print count+0}')"
  if (( package_count > 0 )); then
    status_row "Installed SDK packages" "OK" "$package_count package(s) detected"
  else
    status_row "Installed SDK packages" "WARNING" "no matching dpkg package was detected"
  fi

  printf '\n%s%s' "$C_GREEN" "$C_BOLD"
  printf '%s\n' '============================================================'
  printf '  INSTALLATION SUCCESSFUL — XDL SDK %s\n' "$SDK_VERSION"
  printf '%s%s\n' '============================================================' "$C_RESET"
  printf '\n%s%sIMPORTANT: RESTART REQUIRED%s\n' "$C_YELLOW" "$C_BOLD" "$C_RESET"
  printf '  Restart the computer to activate the XDL device driver:\n\n'
  printf '    sudo reboot\n\n'
  printf '  After restart, confirm that the device is available:\n\n'
  printf '    ae-smi\n\n'
  printf '  Installation log: %s\n' "$INSTALL_LOG"
  printf '  To remove XDL SDK later: bash uninstall.sh\n\n'
}

main() {
  parse_options "$@"
  ORIGINAL_DOWNLOAD_DIR="$DOWNLOAD_DIR"
  select_artifact
  banner
  if [[ "$CHECK_ONLY" -eq 1 ]]; then
    printf '%s%sCHECK ONLY%s  No software will be installed and no system settings will change.\n' \
      "$C_BLUE" "$C_BOLD" "$C_RESET"
  else
    info "The installer will check your computer before making any changes."
  fi

  inspect_installed_sdk

  if [[ "$INSTALLED_SDK_STATE" == "same" && "$DOWNLOAD_ONLY" -eq 0 ]]; then
    print_same_version_result
    exit 0
  fi

  inspect_local_package
  inspect_system
  build_dependency_list
  inspect_dependencies

  if (( FAILED_CHECKS > 0 )); then
    print_remediation
    fail "$FAILED_CHECKS system compatibility check(s) failed; resolve them before installation"
  fi

  install_missing_dependencies
  inspect_download_readiness
  print_plan

  if (( FAILED_CHECKS > 0 )); then
    print_remediation
    fail "$FAILED_CHECKS readiness check(s) failed; no SDK installation was started"
  fi

  if [[ "$CHECK_ONLY" -eq 1 ]]; then
    if (( ADVISORY_CHECKS > 0 )); then
      print_remediation
      warn "Assessment completed with $ADVISORY_CHECKS missing package(s); use the commands above, or run the normal installer to add them automatically."
    else
      print_ready_result
    fi
    exit 0
  fi

  confirm_plan
  download_sdk
  if [[ "$DOWNLOAD_ONLY" -eq 1 ]]; then
    success "Download-only operation completed: $DOWNLOAD_DIR"
    exit 0
  fi

  cleanup_residual_sdk_packages
  uninstall_older_sdk
  if [[ "$SDK_ENVIRONMENT" == "deployment" ]]; then
    install_deployment
  else
    install_sdk
    post_install_guidance
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
