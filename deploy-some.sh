#!/bin/bash
# Deploys only the named public functions, then the website.
# Use: bash deploy-some.sh payQuote payStart   (add "worker" to include clientTask)
cd "$(dirname "$0")"
git pull -q
F="--gen2 --runtime=nodejs22 --region=europe-west2 --source=functions --trigger-http --memory=512Mi --quiet"
for f in "$@"; do
  if [ "$f" = "worker" ]; then
    gcloud functions deploy clientTask $F --entry-point=clientTask --no-allow-unauthenticated \
      --timeout=1800s --max-instances=20 --concurrency=1 >/tmp/clientTask.log 2>&1 && echo "clientTask OK" || echo "clientTask FAIL"
  else
    gcloud functions deploy "$f" $F --entry-point="$f" --allow-unauthenticated --timeout=300s >/tmp/$f.log 2>&1 && echo "$f OK" || echo "$f FAIL"
  fi
done
bash deploy-web.sh 2>&1 | tail -2
echo "SOME-DONE"
