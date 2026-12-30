"""Change events from PostgreSQL through Debezium to Kafka.

The metrics come from the JMX agent in the Debezium and Kafka pods. Their names are
set in services/debezium/metrics.yaml and services/kafka/metrics.yaml.
"""

from grafanalib.core import Dashboard, GridPos, RowPanel, Stat, Threshold, Time
from grafanalib.core import TimeSeries

from .common import PROMETHEUS, promql

# Checked for color vision deficiency on Grafana's dark background. A color always
# means the same thing, whichever series are visible.
BLUE, ORANGE, AQUA = "#338ced", "#e76624", "#00a888"

NEUTRAL = [Threshold("text", 0, 0.0)]
ZERO_IS_GOOD = [Threshold("green", 0, 0.0), Threshold("red", 1, 1.0)]
ONE_IS_GOOD = [Threshold("red", 0, 0.0), Threshold("green", 1, 1.0)]
LAG = [Threshold("green", 0, 0.0), Threshold("orange", 1, 1000.0), Threshold("red", 2, 10000.0)]

STREAMING = 'context="streaming"'
# The topics that Debezium writes. The prefix is topic.prefix in the connector.
CHANGE_TOPICS = 'topic=~"postgres[.].+"'


def stat(title, expr, x, unit="none", thresholds=NEUTRAL, no_value="No connector", mappings=None, description=None):
    defaults = {"noValue": no_value}
    if mappings:
        defaults["mappings"] = mappings
    return Stat(
        title=title,
        description=description,
        dataSource=PROMETHEUS,
        targets=[promql(expr)],
        format=unit,
        reduceCalc="lastNotNull",
        graphMode="none",
        colorMode="value",
        thresholds=thresholds,
        extraJson={"fieldConfig": {"defaults": defaults}},
        gridPos=GridPos(h=4, w=4, x=x, y=1),
    )


def series(title, targets, x, y, unit="short", colors=None, description=None):
    """One time series panel. targets is a list of (expr, legend) pairs."""
    overrides = [
        {
            "matcher": {"id": "byName", "options": name},
            "properties": [{"id": "color", "value": {"mode": "fixed", "fixedColor": color}}],
        }
        for name, color in (colors or {}).items()
    ]
    return TimeSeries(
        title=title,
        description=description,
        dataSource=PROMETHEUS,
        targets=[
            promql(expr, legend, ref_id=chr(ord("A") + i))
            for i, (expr, legend) in enumerate(targets)
        ],
        unit=unit,
        lineWidth=2,
        fillOpacity=0,
        showPoints="never",
        tooltipMode="multi",
        legendDisplayMode="list" if len(targets) > 1 or "{{" in targets[0][1] else "hidden",
        overrides=overrides,
        extraJson={"fieldConfig": {"defaults": {"min": 0, "noValue": "No events yet"}}},
        gridPos=GridPos(h=8, w=12, x=x, y=y),
    )


def per_minute(metric, by):
    return f"60 * sum by ({by}) (rate({metric}[$__rate_interval]))"


dashboard = Dashboard(
    title="Debezium and Kafka Streaming",
    uid="streaming",
    description="Change events from PostgreSQL, through Debezium, to Kafka.",
    tags=["debezium", "kafka", "prometheus"],
    refresh="10s",
    time=Time("now-15m", "now"),
    links=[
        {
            "type": "link",
            "title": "Read the events in Kafka UI",
            "url": "http://localhost:9009",
            "icon": "external link",
            "targetBlank": True,
        }
    ],
    panels=[
        RowPanel(title="Now", gridPos=GridPos(h=1, w=24, x=0, y=0)),
        stat(
            "Connector",
            f"min(debezium_connected{{{STREAMING}}})",
            x=0,
            thresholds=ONE_IS_GOOD,
            mappings=[
                {
                    "type": "value",
                    "options": {
                        "0": {"text": "Disconnected", "index": 0},
                        "1": {"text": "Connected", "index": 1},
                    },
                }
            ],
        ),
        stat(
            "Events",
            f"sum(debezium_events_total{{{STREAMING}}})",
            x=4,
            description="Creates, updates, and deletes since the connector started. The initial snapshot isn't included.",
        ),
        stat(
            "Lag",
            f"max(debezium_millisecondsbehindsource{{{STREAMING}}} >= 0)",
            x=8,
            unit="ms",
            thresholds=LAG,
            no_value="No events yet",
            description="Time between the last change in PostgreSQL and when Debezium processed it.",
        ),
        stat(
            "Last Event Age",
            f"min(debezium_millisecondssincelastevent{{{STREAMING}}} >= 0)",
            x=12,
            unit="ms",
            no_value="No events yet",
        ),
        stat(
            "Messages",
            f"sum(kafka_partition_logendoffset{{{CHANGE_TOPICS}}} - kafka_partition_logstartoffset{{{CHANGE_TOPICS}}})",
            x=16,
            no_value="No topics yet",
            description="Messages in the change topics. Includes the snapshot, and one tombstone message for each delete.",
        ),
        stat(
            "Failed Events",
            "sum(debezium_erroneous_events_total)",
            x=20,
            thresholds=ZERO_IS_GOOD,
        ),
        RowPanel(title="Debezium", gridPos=GridPos(h=1, w=24, x=0, y=5)),
        series(
            "Change Events per Minute",
            [
                (
                    f'60 * sum(rate(debezium_events_total{{{STREAMING},operation="{operation}"}}[$__rate_interval]))',
                    f"{operation}s",
                )
                for operation in ("Create", "Update", "Delete")
            ],
            x=0,
            y=6,
            colors={"Creates": BLUE, "Updates": ORANGE, "Deletes": AQUA},
        ),
        series(
            "Lag Behind PostgreSQL",
            [(f"max(debezium_millisecondsbehindsource{{{STREAMING}}} >= 0)", "Lag")],
            x=12,
            y=6,
            unit="ms",
            colors={"Lag": BLUE},
        ),
        RowPanel(title="Kafka", gridPos=GridPos(h=1, w=24, x=0, y=14)),
        series(
            "Messages per Minute by Change Topic",
            [(per_minute(f"kafka_topic_messagesin_total{{{CHANGE_TOPICS}}}", "topic"), "{{topic}}")],
            x=0,
            y=15,
        ),
        series(
            "Data Written to Change Topics",
            [
                (f"sum(rate(kafka_topic_bytesin_total{{{CHANGE_TOPICS}}}[$__rate_interval]))", "Written"),
            ],
            x=12,
            y=15,
            unit="Bps",
            colors={"Written": BLUE},
        ),
    ],
).auto_panel_ids()
