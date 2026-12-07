#!/bin/bash
# Saves the Stripe keys safely in Secret Manager so the app can take card
# payments. Run in Cloud Shell: bash setup-stripe.sh
# Keys are typed hidden and never shown or stored in this file.
cd "$(dirname "$0")"
SA=802979394302-compute@developer.gserviceaccount.com

save() { # name value
  if gcloud secrets describe "$1" >/dev/null 2>&1; then
    printf '%s' "$2" | gcloud secrets versions add "$1" --data-file=- >/dev/null && echo "$1 updated."
  else
    printf '%s' "$2" | gcloud secrets create "$1" --replication-policy=automatic --data-file=- >/dev/null && echo "$1 saved."
  fi
  gcloud secrets add-iam-policy-binding "$1" --member="serviceAccount:$SA" \
    --role=roles/secretmanager.secretAccessor >/dev/null && echo "$1 readable by the server."
}

echo "Step 1: paste the Stripe SECRET key (starts sk_live_ or sk_test_ or rk_), then press Enter. Nothing will show."
read -rs K; K=$(printf '%s' "$K" | tr -d '[:space:]')
if [[ ! $K =~ ^(sk|rk)_(live|test)_[A-Za-z0-9]{20,}$ ]]; then
  echo "That doesn't look like a Stripe secret key (${#K} characters). Run this again."; unset K; exit 1
fi
save stripe-secret "$K"; unset K

echo "Step 2: paste the webhook SIGNING secret (starts whsec_), then press Enter. Nothing will show."
read -rs W; W=$(printf '%s' "$W" | tr -d '[:space:]')
if [[ ! $W =~ ^whsec_[A-Za-z0-9]{20,}$ ]]; then
  echo "That doesn't look like a webhook signing secret (${#W} characters). Run this again."; unset W; exit 1
fi
save stripe-webhook-secret "$W"; unset W
echo "STRIPE-DONE"
