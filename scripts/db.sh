#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/kubectl.sh"
kubectl create deployment db-blue --image=postgres:16 --dry-run=client -o yaml | kubectl apply -f -
kubectl set env deployment/db-blue POSTGRES_PASSWORD=labpass
kubectl expose deployment db-blue --port=5432 --dry-run=client -o yaml | kubectl apply -f -
kubectl rollout status deployment/db-blue --timeout=180s
kubectl exec deploy/db-blue -- timeout 90 sh -c 'until pg_isready -h 127.0.0.1 -U postgres; do sleep 2; done'
kubectl exec deploy/db-blue -- psql -U postgres -c "CREATE TABLE IF NOT EXISTS items(id int primary key, name text); INSERT INTO items VALUES (1,'demo') ON CONFLICT DO NOTHING;"
kubectl exec deploy/db-blue -- gosu postgres sh -ec '
  rule="host replication all all trust"
  grep -Fxq "$rule" "$PGDATA/pg_hba.conf" || echo "$rule" >> "$PGDATA/pg_hba.conf"
  pg_ctl reload -D "$PGDATA"
'
kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: db-green
spec:
  replicas: 1
  selector:
    matchLabels: {app: db-green}
  template:
    metadata:
      labels: {app: db-green}
    spec:
      containers:
      - name: postgres
        image: postgres:16
        readinessProbe:
          exec:
            command: [pg_isready, -U, postgres]
          periodSeconds: 2
        env:
        - {name: PGPASSWORD, value: labpass}
        command: [bash, -ec]
        args:
        - |
          rm -rf /var/lib/postgresql/data/*
          chown postgres:postgres /var/lib/postgresql/data
          chmod 0700 /var/lib/postgresql/data
          gosu postgres pg_basebackup -h db-blue -U postgres -D /var/lib/postgresql/data -R -X stream
          exec gosu postgres postgres -D /var/lib/postgresql/data
---
apiVersion: v1
kind: Service
metadata:
  name: db-green
spec:
  selector: {app: db-green}
  ports:
  - port: 5432
EOF
kubectl rollout status deployment/db-green --timeout=180s || {
  kubectl logs deploy/db-green --tail=30
  exit 1
}
kubectl exec deploy/db-green -- psql -U postgres -c 'select pg_is_in_recovery(); select * from items;'
