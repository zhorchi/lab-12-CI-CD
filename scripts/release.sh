#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/kubectl.sh"
# Git is the source of truth; Flux applies changes automatically.
mode=${1:-normal}
old=$(kubectl get svc myapp -o jsonpath='{.spec.selector.color}')
new=green; [[ $old == green ]] && new=blue
probe() { kubectl exec deploy/app-$1 -- python -c "import urllib.request,json; assert json.load(urllib.request.urlopen('http://app-$1/health'))['status']=='ok'; assert json.load(urllib.request.urlopen('http://app-$1/data'))['rows']"; }
probe "$new"
change() {
  python - "$1" <<'PYCODE'
import sys,yaml
p='k8s/apps.yaml'
a=list(yaml.safe_load_all(open(p)))
for x in a:
    if x['metadata']['name']=='myapp': x['spec']['selector']['color']=sys.argv[1]
with open(p,'w') as f: yaml.safe_dump_all(a,f,sort_keys=False)
PYCODE
  git add k8s/apps.yaml
  git commit -m "Switch traffic to $1"
  git push
  for i in $(seq 1 90); do
    [[ $(kubectl get svc myapp -o jsonpath='{.spec.selector.color}') == "$1" ]] && return 0
    sleep 2
  done
  return 1
}
start=$(date +%s)
change "$new"
echo "Switch convergence: $(($(date +%s)-start)) seconds"
if [[ $mode == fail ]]; then kubectl set env deployment/app-$new ERROR_RATIO=1; kubectl rollout status deployment/app-$new; fi
if ! kubectl exec deploy/app-$new -- python -c "import urllib.request,json; assert json.load(urllib.request.urlopen('http://myapp/health'))['status']=='ok'; assert json.load(urllib.request.urlopen('http://myapp/'))['color']=='$new'; assert float(urllib.request.urlopen('http://myapp/metrics').read().split()[1]) < 0.05"; then
  echo 'Smoke/metric gate failed; rollback'
  change "$old"
  kubectl set env deployment/app-$new ERROR_RATIO=0
  exit 1
fi
echo "Active: $new; smoke and metric gate passed"
