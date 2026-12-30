"""Kubernetes cluster dashboard over the Prometheus data source.

Prometheus runs on every kind cluster (see the prometheus skill). Panels use
kube-state-metrics for object state and cAdvisor for container usage.
"""

from grafanalib.core import Dashboard, GridPos, RowPanel, Stat, Table, Threshold, Time
from grafanalib.core import TimeSeries

from .common import PROMETHEUS, promql

GREEN = [Threshold("green", 0, 0.0)]
ZERO_IS_GOOD = [Threshold("green", 0, 0.0), Threshold("red", 1, 1.0)]
USAGE = [
    Threshold("green", 0, 0.0),
    Threshold("orange", 1, 70.0),
    Threshold("red", 2, 90.0),
]

# Every kind node reports the capacity of the whole Docker VM, so use max(), not
# sum(), for the capacity.
CPU_USAGE = """
100 * sum(rate(container_cpu_usage_seconds_total{container!=""}[$__rate_interval]))
/ max(machine_cpu_cores)
"""
MEMORY_USAGE = """
100 * sum(container_memory_working_set_bytes{container!=""}) / max(machine_memory_bytes)
"""
PODS_NOT_RUNNING = """
sum(kube_pod_status_phase{phase=~"Pending|Failed|Unknown"}) or vector(0)
"""


def stat(title, expr, x, unit="none", thresholds=GREEN):
    return Stat(
        title=title,
        dataSource=PROMETHEUS,
        targets=[promql(expr)],
        format=unit,
        reduceCalc="lastNotNull",
        graphMode="none",
        thresholds=thresholds,
        gridPos=GridPos(h=4, w=4, x=x, y=1),
    )


def series(title, expr, legend, x, y, unit="short", no_value=None):
    return TimeSeries(
        title=title,
        dataSource=PROMETHEUS,
        targets=[promql(expr, legend)],
        unit=unit,
        extraJson=(
            {"fieldConfig": {"defaults": {"noValue": no_value}}} if no_value else None
        ),
        gridPos=GridPos(h=8, w=12, x=x, y=y),
    )


def by_namespace(metric):
    return f'sum by (namespace) ({metric}{{container!=""}})'


dashboard = Dashboard(
    title="Kubernetes Cluster",
    uid="kubernetes_cluster",
    description="State and resource usage of the kind cluster, from Prometheus.",
    tags=["kubernetes", "prometheus"],
    refresh="30s",
    time=Time("now-1h", "now"),
    panels=[
        RowPanel(title="Overview", gridPos=GridPos(h=1, w=24, x=0, y=0)),
        stat(
            "Ready Nodes",
            'sum(kube_node_status_condition{condition="Ready",status="true"})',
            x=0,
        ),
        stat("Running Pods", 'sum(kube_pod_status_phase{phase="Running"})', x=4),
        stat("Pods Not Running", PODS_NOT_RUNNING, x=8, thresholds=ZERO_IS_GOOD),
        stat("CPU Usage", CPU_USAGE, x=12, unit="percent", thresholds=USAGE),
        stat("Memory Usage", MEMORY_USAGE, x=16, unit="percent", thresholds=USAGE),
        stat(
            "Scrape Targets Down",
            "count(up == 0) or vector(0)",
            x=20,
            thresholds=ZERO_IS_GOOD,
        ),
        RowPanel(title="Usage by Namespace", gridPos=GridPos(h=1, w=24, x=0, y=5)),
        series(
            "CPU Cores",
            "sum by (namespace) "
            '(rate(container_cpu_usage_seconds_total{container!=""}[$__rate_interval]))',
            "{{namespace}}",
            x=0,
            y=6,
        ),
        series(
            "Memory",
            by_namespace("container_memory_working_set_bytes"),
            "{{namespace}}",
            x=12,
            y=6,
            unit="bytes",
        ),
        RowPanel(title="Pods", gridPos=GridPos(h=1, w=24, x=0, y=14)),
        series(
            "Top 10 Pods by Memory",
            'topk(10, sum by (namespace, pod) (container_memory_working_set_bytes{container!=""}))',
            "{{namespace}}/{{pod}}",
            x=0,
            y=15,
            unit="bytes",
        ),
        series(
            "Container Restarts in the Last Hour",
            "sum by (namespace, pod) "
            "(increase(kube_pod_container_status_restarts_total[1h])) > 0",
            "{{namespace}}/{{pod}}",
            x=12,
            y=15,
            no_value="No restarts",
        ),
        RowPanel(title="Prometheus", gridPos=GridPos(h=1, w=24, x=0, y=23)),
        Table(
            title="Scrape Targets (1 Is Up)",
            dataSource=PROMETHEUS,
            targets=[
                promql("sum by (job, instance, namespace, pod) (up)", instant=True)
            ],
            gridPos=GridPos(h=8, w=24, x=0, y=24),
        ),
    ],
).auto_panel_ids()
