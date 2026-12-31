# `demo-debezium`

## Purpose

`demo-debezium` is a local environment for change data capture. Debezium reads every change to a PostgreSQL table and streams it to Kafka as an Avro event. Use it to learn how Debezium works, or to test a connector before you deploy it. It is for developers who want the full pipeline, with monitoring, on one computer.

## QuickStart

Before you begin, install the following tools:

- [Docker Desktop](https://docs.docker.com/desktop/), with at least 12 GB of memory
- [kind](https://kind.sigs.k8s.io/) 0.32.0 or later
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- Make, curl, and OpenSSL, which macOS and most Linux distributions include or package

To start the cluster and stream your first change, do the following:

1. Clone the repository and go to its directory:

   ```sh
   git clone https://github.com/kavisek/demo-debezium.git
   cd demo-debezium
   ```

2. Start the cluster:

   ```sh
   make start
   ```

   The first run downloads several gigabytes of images. When the command finishes, it lists each service, its URL, and whether it responds.

3. Register the connector:

   ```sh
   make connector
   ```

   Debezium takes a snapshot of the `shipments` table, and then streams each new change.

4. Open the service portal at [localhost:9000](http://localhost:9000), and then select a tile:

   | Service | URL | Sign-in |
   |---|---|---|
   | Service portal | [localhost:9000](http://localhost:9000) | None |
   | Argo CD | [localhost:9001](http://localhost:9001) | None, or `argo` / `argo` |
   | Harbor | [localhost:9002](http://localhost:9002) | `admin` / `harbor` |
   | Grafana | [localhost:9004](http://localhost:9004) | None |
   | Prometheus | [localhost:9005](http://localhost:9005) | None |
   | Kafka UI | [localhost:9009](http://localhost:9009) | None |
   | Debezium REST API | [localhost:9010](http://localhost:9010) | None |
   | Schema Registry API | [localhost:9011](http://localhost:9011) | None |

   To see the change events, open Kafka UI and go to the `postgres.public.shipments` topic.

> **Caution:** The credentials in this repository are public defaults for local use only. The cluster binds every port to `127.0.0.1`, but the Docker Compose stack doesn't. Don't use these settings on a shared cluster.

The following image shows the service portal with every service running:

![Service portal with a tile for each application and a list of the APIs and data stores](images/service-portal.png)

## Use Cases

### Stream a Change

To see Debezium capture a change, do the following:

1. Open a SQL shell in the source database:

   ```sh
   make psql
   ```

2. Update a row:

   ```sql
   UPDATE shipments SET status = 'delivered' WHERE order_id = 1003;
   ```

3. In Kafka UI, open the `postgres.public.shipments` topic, and search for `1003`. The message has the row before and after the update.

### Watch the Stream in Grafana

The [Debezium and Kafka Streaming](http://localhost:9004/d/streaming) dashboard shows the events that Debezium captures, how far it lags behind PostgreSQL, and the messages in Kafka. Grafana also opens it as the home page.

The following image shows the dashboard while the sample data runs:

![Grafana dashboard with the connector status, event counts, and lag, and charts of change events and Kafka messages per minute](images/streaming-dashboard.png)

A CronJob, `sample-data`, writes random inserts, updates, and deletes to the `shipments` table every minute, so that there's always something to see. It changes only rows with an order ID from 900000, and keeps at most 200 of them. To stop it, set `suspend: true` in `services/sample-data/cronjob.yaml`, and then run `make argo_deploy`.

To change the dashboard, do the following:

1. Edit `services/grafana/dashboards-as-code/dashboards/streaming.py`.
2. Render it to JSON. This step needs [uv](https://docs.astral.sh/uv/):

   ```sh
   make dashboards
   ```

3. Deploy it:

   ```sh
   make argo_deploy
   ```

### Deploy a Change

After you edit a manifest, the portal, or the Debezium image, run the following command:

```sh
make deploy
```

The command rebuilds the images, and Argo CD syncs every app from a new snapshot of your working tree. You don't need to commit first.

> **Note:** Don't change an app with `kubectl apply`. Argo CD reverts the change.

### Add a Service

To add a service to the cluster, do the following:

1. Create a folder for the service in `services`, and put its manifests there.
2. Copy a file in `argo/apps`, and then change its name, path, and namespace.
3. If the service has a UI, add a port to `kind-config.yaml`, and then add a tile in `portal/app/services.ts` and a health check in `portal/app/api/status/route.ts`.
4. Run `make deploy`. If you added a port, run `make stop` and `make start` instead, because port mappings are fixed when the cluster is created.

## Architecture

The following diagram shows how a change moves from PostgreSQL to Kafka, and how you see it.

```mermaid
%%{init: {"flowchart": {"nodeSpacing": 40, "rankSpacing": 60}}}%%
flowchart TD
    subgraph cluster [kind cluster]
        job[Sample data]:::service -->|writes| pg[(PostgreSQL)]:::data
        pg -->|changes| dbz[Debezium]:::service
        dbz -->|schemas| sr[Schema Registry]:::service
        dbz -->|Avro events| kafka[[Kafka]]:::data
        dbz -->|metrics| prom[(Prometheus)]:::data
        kafka -->|metrics| prom
        kafka -->|events| ui[Kafka UI]:::service
        prom -->|queries| grafana[Grafana]:::service
    end
    ui --> user([Browser]):::entry
    grafana --> user

    classDef entry fill:#e8f0fe,stroke:#1a73e8,color:#174ea6,stroke-width:2px
    classDef service fill:#e6f4ea,stroke:#188038,color:#0d652d,stroke-width:2px
    classDef data fill:#fef7e0,stroke:#b06000,color:#6b3a00,stroke-width:2px
    style cluster fill:none,stroke:#80868b,stroke-dasharray:4 4
```

A CronJob writes sample changes to PostgreSQL. Debezium reads them, registers their schemas in Schema Registry, and writes an event for each change to Kafka. You read the events in Kafka UI. Prometheus collects metrics from Debezium and Kafka, and Grafana charts them.

Argo CD deploys every service in the diagram, and also Harbor and the service portal. Each service is an Argo CD `Application` in `argo/apps`. A git server in the cluster serves a snapshot of your working tree to Argo CD, so no remote git host is involved.

## Commands

| Command | Description |
|---|---|
| `make start` | Creates the cluster, installs Argo CD, deploys the apps, and lists the ports |
| `make stop` | Deletes the cluster and all data in it |
| `make deploy` | Rebuilds the images and syncs every app |
| `make argo_deploy` | Syncs every app without rebuilding the images |
| `make status` | Lists the nodes, pods, and Argo CD applications |
| `make ports` | Lists the services and their localhost ports |
| `make connector` | Registers or updates the `shipments` connector |
| `make dashboards` | Renders the Grafana dashboards from Python |
| `make dashboards-check` | Fails if the rendered dashboards are out of date |
| `make psql` | Opens a SQL shell in the source database |
| `make compose_start` | Runs the original Docker Compose stack instead of the cluster. Its images are for Intel processors only |
| `make compose_stop` | Stops the Docker Compose stack |

## Configuration

To change a setting, pass it to `make`, for example `make start HARBOR_PASSWORD=NEW_PASSWORD`.

| Variable | Default | Description |
|---|---|---|
| `HARBOR_PASSWORD` | `harbor` | Password of the Harbor `admin` user. Harbor reads it only when you create the cluster. |
| `ARGO_PASSWORD` | `argo` | Password of the Argo CD `argo` and `admin` users |
| `ARGOCD_VERSION` | `v3.4.4` | Argo CD release to install |
| `APP_TIMEOUT` | `900s` | How long to wait for the apps to be synced and healthy |

## Clean Up

> **Caution:** This command deletes the database, the Kafka topics, and every image that you pushed to Harbor.

To delete the cluster, run the following command:

```sh
make stop
```

## Troubleshoot

| Symptom | Fix |
|---|---|
| `port is already allocated` from `make start` | Another cluster or container uses a port from 9000 to 9011. Run `docker ps` to find it, stop it, and then run `make start` again. |
| A service is `not responding` in the port list | Run `make status`, and check the pods in that namespace. |
| `make connector` can't connect | Debezium is still starting. Run `make ports`, and try again when `debezium` is active. |
| The streaming dashboard has no events | Run `make connector`. Creating a new cluster removes the connector. |
| `Address already in use` from a Kafka command in the `kafka` pod | The command inherits the metrics agent's port. Put `KAFKA_OPTS=` before the command. |

## Related Links

- [Contributing guide](CONTRIBUTING.md)
- [Security policy](SECURITY.md)
- [Code of Conduct](CODE_OF_CONDUCT.md)

## License

This project is licensed under the [MIT License](LICENSE).

## References

- [Debezium connector for PostgreSQL](https://debezium.io/documentation/reference/stable/connectors/postgresql.html): how the connector takes snapshots and streams changes
- [Monitoring Debezium](https://debezium.io/documentation/reference/stable/operations/monitoring.html): the metrics behind the streaming dashboard
- [Cluster bootstrapping](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/): the app-of-apps pattern that deploys the services
- [Configuring Debezium to capture PostgreSQL changes with Docker Compose](https://medium.com/event-driven-utopia/configuring-debezium-to-capture-postgresql-changes-with-docker-compose-224742ca5372): the article that the Docker Compose stack is based on
- [Multiple PostgreSQL database creation in a Docker Compose file](https://stackoverflow.com/questions/59466243/multiple-postgresql-database-creation-in-a-docker-compose-file): how initialization scripts create databases
