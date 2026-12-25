
#!/bin/bash
set -e

echo "Installing Flutter SDK..."

git clone --depth 1 -b stable https://github.com/flutter/flutter.git /tmp/flutter

export PATH="/tmp/flutter/bin:$PATH"

echo "Checking Flutter version..."
flutter --version

echo "Getting project dependencies..."
flutter pub get

echo "Building SmartSplit for Web..."
flutter build web --release

echo "SmartSplit Web Build Completed!"
