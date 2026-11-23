#!/bin/bash
# JARVIS iOS Build Script
# Run this on a Mac with Xcode installed

set -e

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

echo "🚀 Building JARVIS iOS App..."

# Configuration
SCHEME="JARVISiOS"
CONFIGURATION="Release"
ARCHIVE_PATH="build/JARVISiOS.xcarchive"
EXPORT_PATH="build/ipa"
EXPORT_OPTIONS_PLIST="JARVISApp/ExportOptions.plist"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    if ! command -v xcodebuild &> /dev/null; then
        log_error "Xcode not found. Install Xcode from App Store."
        exit 1
    fi
    
    if ! command -v swift &> /dev/null; then
        log_error "Swift not found. Install Xcode Command Line Tools."
        exit 1
    fi
    
    log_success "Prerequisites OK"
}

# Resolve Swift packages
resolve_packages() {
    log_info "Resolving Swift packages..."
    swift package resolve
    log_success "Packages resolved"
}

# Generate Xcode project
generate_xcodeproj() {
    log_info "Generating Xcode project..."
    swift package generate-xcodeproj
    log_success "Xcode project generated"
}

# Build and archive
build_archive() {
    local export_method="${1:-app-store}"
    
    log_info "Building and archiving ($export_method)..."
    
    # Clean previous builds
    rm -rf build
    mkdir -p build
    
    # Archive
    xcodebuild \
        -project JARVISiOS.xcodeproj \
        -scheme JARVISiOS \
        -configuration Release \
        -archivePath "build/JARVISiOS.xcarchive" \
        -destination 'generic/platform=iOS' \
        -allowProvisioningUpdates \
        CODE_SIGN_STYLE=Manual \
        CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY:-iPhone Distribution}" \
        PROVISIONING_PROFILE_SPECIFIER="${PROVISIONING_PROFILE_SPECIFIER}" \
        DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM}" \
        archive
    
    if [ $? -ne 0 ]; then
        log_error "Archive failed"
        exit 1
    fi
    
    log_success "Archive created"
    
    # Export IPA
    local export_plist="JARVISApp/ExportOptions.plist"
    if [[ "$1" == "ad-hoc" ]]; then
        export_plist="JARVISApp/ExportOptions-AdHoc.plist"
    fi
    
    xcodebuild \
        -exportArchive \
        -archivePath "build/JARVISiOS.xcarchive" \
        -exportPath "build/ipa" \
        -exportOptionsPlist "$export_plist" \
        -allowProvisioningUpdates
    
    if [ $? -ne 0 ]; then
        log_error "IPA export failed"
        exit 1
    fi
    
    log_success "IPA exported to build/ipa/"
}

# Verify IPA
verify_ipa() {
    log_info "Verifying IPA..."
    
    IPA_PATH="build/ipa/JARVISiOS.ipa"
    
    if [ ! -f "$IPA_PATH" ]; then
        log_error "IPA not found at $IPA_PATH"
        exit 1
    fi
    
    # Check IPA contents
    unzip -l "$IPA_PATH" | head -20
    
    # Verify code signature
    codesign -dv --verbose=4 "$IPA_PATH" 2>&1 | head -20
    
    log_success "IPA verified"
}

# Deploy to TestFlight
deploy_testflight() {
    log_info "Deploying to TestFlight..."
    
    if [ -z "$APP_STORE_CONNECT_API_KEY" ] || [ -z "$APP_STORE_CONNECT_ISSUER" ] || [ -z "$APP_STORE_CONNECT_API_KEY_ID" ]; then
        log_error "TestFlight credentials not set. Set environment variables:"
        echo "  APP_STORE_CONNECT_API_KEY"
        echo "  APP_STORE_CONNECT_ISSUER"
        echo "  APP_STORE_CONNECT_API_KEY_ID"
        exit 1
    fi
    
    xcrun altool --upload-app \
        -f build/ipa/JARVISiOS.ipa \
        -t ios \
        --apiKey "$APP_STORE_CONNECT_API_KEY_ID" \
        --apiIssuer "$APP_STORE_CONNECT_ISSUER" \
        --apiKey "$APP_STORE_CONNECT_API_KEY" \
        --verbose
}

# Upload to Diawi/Ad-Hoc
deploy_adhoc() {
    log_info "Uploading to Diawi (or similar)..."
    
    if [ -z "$DIAWI_TOKEN" ]; then
        log_warning "DIAWI_TOKEN not set. Upload manually to diawi.com"
        echo "IPA location: build/ipa/JARVISiOS.ipa"
        return
    fi
    
    curl -F "file=@build/ipa/JARVISiOS.ipa" \
         -F "token=$DIAWI_TOKEN" \
         "https://upload.diawi.com/" | jq -r '.job'
}

# Show usage
usage() {
    echo "Usage: $0 [command] [options]"
    echo ""
    echo "Commands:"
    echo "  build [app-store|ad-hoc]  Build and export IPA"
    echo "  testflight                Deploy to TestFlight"
    echo "  diawi                     Upload to Diawi"
    echo "  all                       Full pipeline (resolve, build, deploy)"
    echo ""
    echo "Environment Variables:"
    echo "  DEVELOPMENT_TEAM          Apple Developer Team ID"
    echo "  CODE_SIGN_IDENTITY        Code signing identity (e.g., 'iPhone Distribution: Name (TEAMID)')"
    echo "  PROVISIONING_PROFILE_SPECIFIER  Provisioning profile name"
    echo "  DEVELOPMENT_TEAM          Apple Developer Team ID"
    echo "  APP_STORE_CONNECT_API_KEY     TestFlight API key (base64)"
    echo "  APP_STORE_CONNECT_ISSUER      App Store Connect issuer ID"
    echo "  APP_STORE_CONNECT_API_KEY_ID  TestFlight API key ID"
    echo "  DIAWI_TOKEN               Diawi upload token (optional)"
    echo ""
    echo "Examples:"
    echo "  $0 build app-store"
    echo "  $0 testflight"
    echo "  $0 diawi"
}

# Main
main() {
    case "${1:-build}" in
        build)
            check_prerequisites
            resolve_packages
            generate_xcodeproj
            build_archive "${2:-app-store}"
            verify_ipa
            ;;
        testflight)
            deploy_testflight
            ;;
        diawi)
            deploy_adhoc
            ;;
        all)
            check_prerequisites
            resolve_packages
            generate_xcodeproj
            build_archive "${2:-app-store}"
            verify_ipa
            deploy_testflight
            ;;
        *)
            usage
            exit 1
            ;;
    esac
}

main "$@"