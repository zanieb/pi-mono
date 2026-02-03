#!/bin/bash
set -e

# Build pi binaries for all platforms and install to ~/share/<platform>/
# Structure:
#   install/pi/     - binary and all assets
#   bin/pi          - symlink to ../install/pi/pi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$(dirname "$SCRIPT_DIR")"
SHARE_DIR="$HOME/share"
BINARY_NAME="pi"

cd "$PKG_DIR"

# Get commit hash for version suffix
COMMIT_HASH=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")

echo "Building TypeScript..."
npm run build

echo ""
echo "Building binaries for all platforms..."

# Platform targets: bun-<os>-<arch>
declare -A TARGETS=(
    ["linux-amd64"]="bun-linux-x64"
    ["linux-arm64"]="bun-linux-arm64"
    ["darwin-amd64"]="bun-darwin-x64"
    ["darwin-arm64"]="bun-darwin-arm64"
)

for platform in "${!TARGETS[@]}"; do
    target="${TARGETS[$platform]}"
    install_dir="$SHARE_DIR/$platform/install/$BINARY_NAME"
    bin_dir="$SHARE_DIR/$platform/bin"
    
    echo ""
    echo "Building for $platform ($target)..."
    
    # Clean up old install and recreate
    rm -rf "$install_dir"
    rm -f "$bin_dir/$BINARY_NAME"
    mkdir -p "$install_dir"
    mkdir -p "$bin_dir"
    
    # Build binary
    bun build --compile --target="$target" ./dist/cli.js --outfile "$install_dir/$BINARY_NAME"
    
    # Copy assets next to binary (required for Bun binary asset resolution)
    # The binary uses dirname(process.execPath) to find assets
    
    # Package info (with commit hash in version)
    sed "s/\"version\": \"\([^\"]*\)\"/\"version\": \"\1+$COMMIT_HASH\"/" package.json > "$install_dir/package.json"
    cp README.md "$install_dir/"
    cp CHANGELOG.md "$install_dir/"
    
    # Theme files
    mkdir -p "$install_dir/theme"
    cp src/modes/interactive/theme/*.json "$install_dir/theme/"
    
    # Export HTML templates
    mkdir -p "$install_dir/export-html/vendor"
    cp src/core/export-html/template.html "$install_dir/export-html/"
    cp src/core/export-html/template.css "$install_dir/export-html/"
    cp src/core/export-html/template.js "$install_dir/export-html/"
    cp src/core/export-html/vendor/*.js "$install_dir/export-html/vendor/"
    
    # WASM file for image processing
    cp ../../node_modules/@silvia-odwyer/photon-node/photon_rs_bg.wasm "$install_dir/"
    
    # Docs and examples
    cp -r docs "$install_dir/"
    cp -r examples "$install_dir/"
    
    # Create symlink: bin/pi -> ../install/pi/pi
    ln -sf "../install/$BINARY_NAME/$BINARY_NAME" "$bin_dir/$BINARY_NAME"
    
    echo "  -> $install_dir/$BINARY_NAME"
    echo "  -> $bin_dir/$BINARY_NAME (symlink)"
done

echo ""
echo "Done! Binaries installed to:"
for platform in "${!TARGETS[@]}"; do
    ls -lh "$SHARE_DIR/$platform/install/$BINARY_NAME/$BINARY_NAME" 2>/dev/null | awk '{print "  " $NF " (" $5 ")"}'
done

# Detect current platform and create ~/bin symlink
OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
ARCH="$(uname -m)"

case "$ARCH" in
    x86_64)  ARCH="amd64" ;;
    aarch64) ARCH="arm64" ;;
    arm64)   ARCH="arm64" ;;
esac

CURRENT_PLATFORM="${OS}-${ARCH}"

if [[ -v TARGETS[$CURRENT_PLATFORM] ]]; then
    mkdir -p "$HOME/bin"
    ln -sf "$SHARE_DIR/$CURRENT_PLATFORM/bin/$BINARY_NAME" "$HOME/bin/$BINARY_NAME"
    echo ""
    echo "Created symlink for current platform ($CURRENT_PLATFORM):"
    echo "  ~/bin/$BINARY_NAME -> $SHARE_DIR/$CURRENT_PLATFORM/bin/$BINARY_NAME"
else
    echo ""
    echo "Warning: Current platform '$CURRENT_PLATFORM' not in build targets"
fi
