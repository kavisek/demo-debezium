// Every service that the portal shows. To add a tile, add an entry here and its
// health check in api/status/route.ts.

export type Frontend = {
  id: string;
  name: string;
  category: string;
  description: string;
  port: number;
  signIn: string;
};

export type Backend = {
  id: string;
  name: string;
  description: string;
  // A localhost URL, or the address inside the cluster.
  address: string;
  external: boolean;
};

export const frontends: Frontend[] = [
  {
    id: "argocd",
    name: "Argo CD",
    category: "Delivery",
    description:
      "Deploys every service on this cluster from the manifests in this repository. Check what is synced, and why something is not.",
    port: 9001,
    signIn: "None, or argo / argo",
  },
  {
    id: "kafka-ui",
    name: "Kafka UI",
    category: "Streaming",
    description:
      "Browse topics and change events, inspect Avro schemas, and manage the Debezium connectors.",
    port: 9009,
    signIn: "None",
  },
  {
    id: "grafana",
    name: "Grafana",
    category: "Observability",
    description:
      "Dashboards for the cluster, with data sources for Prometheus and the shipments database.",
    port: 9004,
    signIn: "None",
  },
  {
    id: "prometheus",
    name: "Prometheus",
    category: "Observability",
    description:
      "Collects metrics from the nodes, containers, and Kubernetes objects. Run PromQL queries and check scrape targets.",
    port: 9005,
    signIn: "None",
  },
  {
    id: "harbor",
    name: "Harbor",
    category: "Registry",
    description: "Stores container images. Push to localhost:9002 from Docker on this computer.",
    port: 9002,
    signIn: "admin / harbor",
  },
];

export const backends: Backend[] = [
  {
    id: "debezium",
    name: "Debezium",
    description: "Kafka Connect REST API. Streams PostgreSQL changes to Kafka.",
    address: "http://localhost:9010",
    external: true,
  },
  {
    id: "schema-registry",
    name: "Schema Registry",
    description: "Avro schemas for the change events.",
    address: "http://localhost:9011",
    external: true,
  },
  {
    id: "kafka",
    name: "Kafka",
    description: "Single-node broker that holds the change events.",
    address: "kafka.debezium:9092",
    external: false,
  },
  {
    id: "postgres",
    name: "PostgreSQL",
    description: "Source database with the shipments table.",
    address: "postgres.debezium:5432",
    external: false,
  },
];
