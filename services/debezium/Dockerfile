# Debezium Connect plus two things that its image doesn't include: the Confluent
# Avro converter, and the agent that turns JMX metrics into Prometheus metrics. `make images` builds this and loads it into the kind cluster.
FROM alpine:3.22 AS downloads
ARG AVRO_CONVERTER_VERSION=8.3.4
RUN wget -qO /tmp/avro.zip "https://hub-downloads.confluent.io/api/plugins/confluentinc/kafka-connect-avro-converter/versions/${AVRO_CONVERTER_VERSION}/confluentinc-kafka-connect-avro-converter-${AVRO_CONVERTER_VERSION}.zip" \
    && mkdir /avro && unzip -q /tmp/avro.zip -d /avro

ARG JMX_AGENT_VERSION=1.6.0
ARG JMX_AGENT_SHA256=a95983fd96e865d2bcdf911cc500e7c82808c27ab9fd226bf96732b6c3d8c46e
RUN wget -qO /jmx-agent.jar "https://github.com/prometheus/jmx_exporter/releases/download/${JMX_AGENT_VERSION}/jmx_prometheus_javaagent-${JMX_AGENT_VERSION}.jar" \
    && echo "${JMX_AGENT_SHA256}  /jmx-agent.jar" | sha256sum -c - && chmod 644 /jmx-agent.jar

FROM quay.io/debezium/connect:3.8.0.Final
COPY --from=downloads /avro/ /kafka/connect/avro-converter/
COPY --from=downloads /jmx-agent.jar /opt/jmx-agent.jar
