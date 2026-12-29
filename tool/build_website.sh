#!/usr/bin/env bash
# Builds the website on Vercel, whose computers do not have Flutter yet.
#   install   downloads Flutter
#   build     builds the website into build/web
# The two settings come from the Vercel project: Settings, Environment Variables.
set -euo pipefail

version=3.50.4 # the same as in .github/workflows/app.yml
folder="${FLUTTER_FOLDER:-$HOME/flutter}"
export PATH="$folder/bin:$PATH" CI=true

case "${1:-}" in
  install)
    [ -d "$folder" ] ||
      git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$folder"
    flutter config --no-analytics --enable-web > /dev/null
    flutter pub get --enforce-lockfile
    ;;
  build)
    : "${SUPABASE_URL:?is missing. Add it in Vercel under Settings, Environment Variables}"
    : "${SUPABASE_PUBLISHABLE_KEY:?is missing. Add it in Vercel under Settings, Environment Variables}"
    # Without the CDN, everything the page loads comes from our own address.
    flutter build web --no-web-resources-cdn \
      --dart-define="SUPABASE_URL=$SUPABASE_URL" \
      --dart-define="SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY"
    ;;
  *)
    echo "Use: $0 install or $0 build" >&2
    exit 2
    ;;
esac
