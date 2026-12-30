# Local kind cluster that runs Debezium and its supporting services with Argo CD.
#
#   make start          # create the cluster, install Argo CD, deploy the apps, list ports
#   make stop           # delete the cluster and all data in it
#   make deploy         # after a change: rebuild the images and sync every app
#   make status         # nodes, pods, and Argo CD applications
#   make ports          # services and the localhost ports they are running on
#   make connector      # register the shipments connector with Debezium
#   make dashboards     # render the Grafana dashboards from Python
#   make psql           # open a SQL shell in the source database
#   make compose_start  # run the original Docker Compose stack instead
#   make compose_stop   # stop the Docker Compose stack

CLUSTER := demo-debezium
KCTX    := kind-$(CLUSTER)

.DEFAULT_GOAL := help
.PHONY: help start stop deploy status ports connector dashboards dashboards-check psql

help:
	@sed -n 's/^#   //p' Makefile

# Sequential on purpose: each step needs the one before it.
start:
	@$(MAKE) --no-print-directory kind_create
	@$(MAKE) --no-print-directory argo_start
	@$(MAKE) --no-print-directory images
	@$(MAKE) --no-print-directory harbor_secrets
	@$(MAKE) --no-print-directory argo_deploy
	@$(MAKE) --no-print-directory ports

stop: kind_delete

deploy:
	@$(MAKE) --no-print-directory images
	@$(MAKE) --no-print-directory argo_deploy
	@# The image tags don't change, so restart the pods to pick up new builds.
	@kubectl --context $(KCTX) -n portal rollout restart deploy/portal
	@kubectl --context $(KCTX) -n debezium rollout restart deploy/debezium
	@kubectl --context $(KCTX) -n portal rollout status deploy/portal --timeout=300s
	@kubectl --context $(KCTX) -n debezium rollout status deploy/debezium --timeout=300s

status:
	@kubectl --context $(KCTX) get nodes
	@kubectl --context $(KCTX) get pods -A
	@$(ARGO) get applications

ports:
	@./scripts/ports.sh $(CLUSTER)

# Creates the connector, or updates it if it exists.
connector:
	@curl -fsS -X PUT -H 'Content-Type: application/json' \
	  --data @connectors/shipments-connector.json \
	  http://localhost:9010/connectors/shipments-connector/config
	@echo

# Then run `make argo_deploy` to show them in Grafana.
dashboards:
	@cd services/grafana/dashboards-as-code && uv run python build.py

# Fails if the JSON is out of date with the Python source.
dashboards-check:
	@cd services/grafana/dashboards-as-code && uv run python build.py --check

psql:
	@kubectl --context $(KCTX) -n debezium exec -it deploy/postgres -- psql -U postgresuser -d shipment_db

# --- kind cluster -------------------------------------------------------------

.PHONY: kind_create kind_delete

kind_create:
	@docker info >/dev/null 2>&1 || { echo "Docker isn't running. Start Docker and try again."; exit 1; }
	@kind get clusters 2>/dev/null | grep -qx $(CLUSTER) || kind create cluster --config kind-config.yaml --wait 120s

kind_delete:
	kind delete cluster --name $(CLUSTER)

# --- Images -------------------------------------------------------------------

# Must match the image names in services/debezium and services/portal.
CONNECT_IMAGE := demo-debezium/connect:3.8.0
PORTAL_IMAGE  := demo-debezium/portal:dev

.PHONY: images connect_image portal_image

# The two builds don't depend on each other, so they run at the same time.
images:
	@$(MAKE) --no-print-directory -j2 connect_image portal_image
	kind load docker-image $(CONNECT_IMAGE) $(PORTAL_IMAGE) --name $(CLUSTER)

connect_image:
	docker build -t $(CONNECT_IMAGE) services/debezium

portal_image:
	docker build -t $(PORTAL_IMAGE) portal

# --- Argo CD ------------------------------------------------------------------

ARGOCD_VERSION ?= v3.4.4
ARGOCD_INSTALL := https://raw.githubusercontent.com/argoproj/argo-cd/$(ARGOCD_VERSION)/manifests/install.yaml
ARGO_PASSWORD  ?= argo
ARGO           := kubectl --context $(KCTX) -n argocd
APP_TIMEOUT    ?= 900s

.PHONY: argo_start argo_deploy

argo_start:
	@kubectl --context $(KCTX) create namespace argocd --dry-run=client -o yaml | kubectl --context $(KCTX) apply --server-side -f -
	@# Server-side apply: the CRDs are too big for the client-side apply annotation.
	@$(ARGO) apply --server-side --force-conflicts -f $(ARGOCD_INSTALL) >/dev/null
	@$(ARGO) apply -f argo/argocd-server-nodeport.yaml -f argo/gitserver.yaml
	@# Local use only: plain HTTP, anonymous admin, and an argo/argo admin account.
	@$(ARGO) patch configmap argocd-cmd-params-cm --type merge -p '{"data":{"server.insecure":"true"}}'
	@$(ARGO) patch configmap argocd-cm --type merge -p '{"data":{"accounts.argo":"apiKey,login","users.anonymous.enabled":"true"}}'
	@$(ARGO) patch configmap argocd-rbac-cm --type merge -p '{"data":{"policy.default":"role:admin","policy.csv":"g, argo, role:admin"}}'
	@HASH=$$(docker run --rm httpd:2.4-alpine htpasswd -bnBC 10 "" $(ARGO_PASSWORD) | tr -d ':\n\r'); \
	  test -n "$$HASH" || { echo "Couldn't hash the Argo CD password."; exit 1; }; \
	  $(ARGO) patch secret argocd-secret --type merge \
	    -p "{\"stringData\":{\"admin.password\":\"$$HASH\",\"accounts.argo.password\":\"$$HASH\"}}"
	@$(ARGO) rollout restart deploy argocd-server
	@$(ARGO) rollout status deploy argocd-server --timeout=300s
	@$(ARGO) rollout status deploy argocd-repo-server --timeout=300s
	@$(ARGO) rollout status statefulset argocd-application-controller --timeout=300s

# Takes a new snapshot of the working tree, then waits until every app is synced
# and healthy.
argo_deploy:
	@# kubectl refuses a second restart within one second, which happens when two runs
	@# overlap. The other run's restart is enough, and the next line catches real errors.
	@$(ARGO) rollout restart deploy argocd-gitserver || true
	@$(ARGO) rollout status deploy argocd-gitserver --timeout=300s
	@$(ARGO) apply -f argo/root-app.yaml
	@CLUSTER=$(CLUSTER) APP_TIMEOUT=$(APP_TIMEOUT) ./scripts/argo-sync.sh

# --- Harbor -------------------------------------------------------------------

# Harbor reads this only the first time that it starts in a new cluster.
HARBOR_PASSWORD ?= harbor

.PHONY: harbor_secrets

# The Harbor chart generates new random secrets on each render, which Argo CD
# shows as permanent drift. This creates them once per cluster instead.
harbor_secrets:
	@kubectl --context $(KCTX) create namespace harbor --dry-run=client -o yaml | kubectl --context $(KCTX) apply --server-side -f -
	@KCTX=$(KCTX) HARBOR_PASSWORD='$(HARBOR_PASSWORD)' ./scripts/harbor-secrets.sh

# --- Docker Compose -----------------------------------------------------------

.PHONY: compose_start compose_stop compose_stop_volumes compose_status

compose_start: compose_stop
	docker compose up

compose_stop:
	docker compose down

compose_stop_volumes:
	docker compose down -v

compose_status:
	docker compose ls
	docker container ls
	docker volume ls
	docker network ls
