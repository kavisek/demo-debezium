"use client";

import { useEffect, useState } from "react";
import { backends, frontends } from "./services";

const REFRESH_MS = 15000;

type Status = "checking" | "up" | "down";

const labels: Record<Status, string> = {
  checking: "Checking",
  up: "Running",
  down: "Not responding",
};

function StatusLabel({ status }: { status: Status }) {
  return <span className={`status ${status}`}>{labels[status]}</span>;
}

export default function Home() {
  const [results, setResults] = useState<Record<string, boolean> | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    const load = async () => {
      try {
        const response = await fetch("/api/status");
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        const body = await response.json();
        if (active) {
          setResults(body);
          setFailed(false);
        }
      } catch {
        if (active) {
          setResults(null);
          setFailed(true);
        }
      }
    };
    load();
    const timer = setInterval(load, REFRESH_MS);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, []);

  const statusOf = (id: string): Status =>
    results === null ? "checking" : results[id] ? "up" : "down";

  const total = frontends.length + backends.length;
  const running = results ? Object.values(results).filter(Boolean).length : 0;
  const summary = failed
    ? "Can't check the services. Trying again."
    : results
      ? `${running} of ${total} services running`
      : "Checking services";

  return (
    <main>
      <header>
        <h1>demo-debezium</h1>
        <p>
          A local kind cluster that streams PostgreSQL changes to Kafka with Debezium.
        </p>
        <p className="summary" aria-live="polite">{summary}</p>
      </header>

      <section aria-labelledby="applications">
        <h2 id="applications">Applications</h2>
        <ul className="tiles">
          {frontends.map((service) => (
            <li key={service.id}>
              <a className="tile" href={`http://localhost:${service.port}`} target="_blank" rel="noreferrer">
                <span className="tile-top">
                  <span>{service.category}</span>
                  <StatusLabel status={statusOf(service.id)} />
                </span>
                <h3>{service.name}</h3>
                <p>{service.description}</p>
                <dl>
                  <div>
                    <dt>Address</dt>
                    <dd>localhost:{service.port}</dd>
                  </div>
                  <div>
                    <dt>Sign-in</dt>
                    <dd>{service.signIn}</dd>
                  </div>
                </dl>
              </a>
            </li>
          ))}
        </ul>
      </section>

      <section aria-labelledby="backends">
        <h2 id="backends">APIs and data stores</h2>
        <ul className="rows">
          {backends.map((service) => (
            <li key={service.id}>
              <h3>{service.name}</h3>
              <p>{service.description}</p>
              {service.external ? (
                <a href={service.address} target="_blank" rel="noreferrer">
                  {service.address.replace("http://", "")}
                </a>
              ) : (
                <span className="internal">{service.address} (in cluster)</span>
              )}
              <StatusLabel status={statusOf(service.id)} />
            </li>
          ))}
        </ul>
      </section>
    </main>
  );
}
