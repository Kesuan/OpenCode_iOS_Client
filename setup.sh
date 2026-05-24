#!/bin/bash
# OpenCode iOS Client - Project Setup Script
# Generates Xcode project using XcodeGen

set -euo pipefail

echo "🔧 OpenCode iOS Setup"

# Check for XcodeGen
if ! command -v xcodegen &>/dev/null; then
    echo "📦 Installing XcodeGen..."
    brew install xcodegen
fi

echo "⚙️  Generating Xcode project..."
xcodegen generate

echo "✅ Done! Open OpenCode.xcodeproj in Xcode to build and run."
echo ""
echo "Quick start:"
echo "  open OpenCode.xcodeproj"
