import net from "node:net";

export const dynamic = "force-dynamic";

const TIMEOUT_MS = 4000;

// Addresses inside the cluster. An http URL must return 2xx; a tcp URL must accept
// a connection.
const checks: Record<string, string> = {
  argocd: "http://argocd-server.argocd.svc.cluster.local/healthz",
  harbor: "http://harbor.harbor.svc.cluster.local/api/v2.0/ping",
  grafana: "http://grafana.grafana.svc.cluster.local:3000/api/health",
  prometheus: "http://prometheus.monitoring.svc.cluster.local:9090/-/ready",
  "kafka-ui": "http://kafka-ui.debezium.svc.cluster.local:8080/actuator/health",
  debezium: "http://debezium.debezium.svc.cluster.local:8083/connectors",
  "schema-registry": "http://schema-registry.debezium.svc.cluster.local:8081/subjects",
  kafka: "tcp://kafka.debezium.svc.cluster.local:9092",
  postgres: "tcp://postgres.debezium.svc.cluster.local:5432",
};

function acceptsConnection(url: URL): Promise<boolean> {
  return new Promise((resolve) => {
    const socket = net.connect({ host: url.hostname, port: Number(url.port) });
    const finish = (ok: boolean) => {
      socket.destroy();
      resolve(ok);
    };
    socket.setTimeout(TIMEOUT_MS, () => finish(false));
    socket.once("connect", () => finish(true));
    socket.once("error", () => finish(false));
  });
}

async function isUp(address: string): Promise<boolean> {
  const url = new URL(address);
  if (url.protocol === "tcp:") return acceptsConnection(url);
  try {
    const response = await fetch(url, {
      cache: "no-store",
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    await response.body?.cancel();
    return response.ok;
  } catch {
    return false;
  }
}

export async function GET() {
  const results = await Promise.all(
    Object.entries(checks).map(async ([id, address]) => [id, await isUp(address)] as const),
  );
  return Response.json(Object.fromEntries(results), { headers: { "Cache-Control": "no-store" } });
}
