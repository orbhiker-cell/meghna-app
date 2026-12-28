#!/bin/bash
# Publishes the latest app build to Firebase Hosting (https://meghna-marketing.web.app).
# GitHub builds it into the web-build branch; this copies it to Firebase.
# Run in Cloud Shell: bash deploy-web.sh
set -e
cd "$(dirname "$0")"
rm -rf webbuild
git clone -q --depth 1 --branch web-build https://github.com/orbhiker-cell/meghna-app webbuild
rm -rf webbuild/.git
cat > fbhosting.json <<'EOF'
{
  "hosting": {
    "public": "webbuild",
    "ignore": ["**/.*"],
    "rewrites": [{ "source": "**", "destination": "/index.html" }],
    "headers": [
      { "source": "**", "headers": [
        { "key": "Strict-Transport-Security", "value": "max-age=31536000; includeSubDomains" },
        { "key": "X-Content-Type-Options", "value": "nosniff" },
        { "key": "X-Frame-Options", "value": "SAMEORIGIN" },
        { "key": "Referrer-Policy", "value": "strict-origin-when-cross-origin" },
        { "key": "Permissions-Policy", "value": "camera=(self), microphone=(), geolocation=(self), payment=(self), usb=(), interest-cohort=()" }
      ] },
      { "source": "**/*.@(js|wasm|json|png|jpg|svg|otf|ttf|woff2)", "headers": [{ "key": "Cache-Control", "value": "public, max-age=3600" }] },
      { "source": "/@(index.html|flutter_bootstrap.js|flutter_service_worker.js|version.json)", "headers": [{ "key": "Cache-Control", "value": "no-cache" }] }
    ]
  }
}
EOF
firebase deploy --config fbhosting.json --only hosting --project meghna-marketing 2>&1 | grep -iE "complete|error|Hosting URL" || true
rm -rf fbhosting.json webbuild
echo WEB-DONE
