"""Shared building blocks for dashboards."""

from grafanalib.core import SqlTarget, Target

# Match the provisioned data sources in services/grafana/datasources.yaml.
# Referenced by uid, not name, so renaming a data source can't break panels.
POSTGRES = {"type": "grafana-postgresql-datasource", "uid": "postgres_ds"}
PROMETHEUS = {"type": "prometheus", "uid": "prometheus_ds"}


def sql(query: str, ref_id: str = "A", fmt: str = "table") -> SqlTarget:
    return SqlTarget(rawSql=query, refId=ref_id, format=fmt, datasource=POSTGRES)


def promql(expr: str, legend: str = "", ref_id: str = "A", instant: bool = False):
    return Target(
        expr=expr,
        legendFormat=legend,
        refId=ref_id,
        instant=instant,
        format="table" if instant else "time_series",
        datasource=PROMETHEUS,
    )
