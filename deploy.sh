#!/bin/bash
# Deploys all Meghna Marketing server functions (run from Cloud Shell).
cd "$(dirname "$0")"
SA=802979394302-compute@developer.gserviceaccount.com
F="--gen2 --runtime=nodejs22 --region=europe-west2 --source=functions --trigger-http --memory=512Mi --quiet"

# 1. The per-client worker first (scheduled jobs send it one task per client).
gcloud functions deploy clientTask $F --entry-point=clientTask --no-allow-unauthenticated \
  --timeout=1800s --max-instances=20 --concurrency=1 >/tmp/clientTask.log 2>&1 && echo "clientTask OK" || echo "clientTask FAIL"
WORKER_URL=$(gcloud functions describe clientTask --region=europe-west2 --format='value(serviceConfig.uri)')
gcloud functions add-invoker-policy-binding clientTask --region=europe-west2 \
  --member="serviceAccount:$SA" >/dev/null 2>&1 || true
F="$F --update-env-vars=WORKER_URL=$WORKER_URL,TASK_SA=$SA"

# 2. Public endpoints used by the app and web pages.
for f in localSeo healthCheck aiPlan aiWrite aiVisibility aiProfile joinList actionPlanNow reviewsWidget survey proposal searchConsoleNow googleConnectStart googleConnect searchWinsAi ga4Now syncGithubSchedule startWork metaConnectStart metaConnect metaDeauth aiKeywords prFind prPitch listingsScan siteAudit payStart payQuote stripeHook aiKeySave aiEngineSet publicPlans publicSite agentStats assistant menuRead posterText siteLead blogWrite findLeads publicCases trackLink go aiSearchFix toolKeySave demoStart; do
  (gcloud functions deploy $f $F --entry-point=$f --allow-unauthenticated --timeout=300s >/tmp/$f.log 2>&1 && echo "$f OK" || echo "$f FAIL") &
done

# 3. Scheduled starters (they only queue tasks, so they finish in seconds).
for f in weeklyLocalSeo dailyDigest weeklyActionPlan monthlyReport; do
  (gcloud functions deploy $f $F --entry-point=$f --no-allow-unauthenticated --timeout=540s --max-instances=1 >/tmp/$f.log 2>&1 && echo "$f OK" || echo "$f FAIL") &
done
(gcloud functions deploy publishPosts $F --entry-point=publishPosts --no-allow-unauthenticated --timeout=900s --max-instances=1 >/tmp/publish.log 2>&1 && echo "publishPosts OK" || echo "publishPosts FAIL") &
wait
echo ALL-DEPLOYED
