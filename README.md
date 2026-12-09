# Kafka Admin / Consultant Engineer Assessment

This repository contains a local single-broker Kafka environment with ZooKeeper, Schema Registry, Kafka Connect, ksqlDB, Kafka UI, Kafka Exporter, and Prometheus. The secured setup uses SASL/PLAIN authentication over TLS for Kafka client connections.

## Architecture

- Kafka broker: one broker backed by ZooKeeper.
- Kafka listeners: `localhost:9093` for host clients and `kafka:29093` for other Compose services. Both use SASL_SSL.
- Schema Registry: HTTP API on host port `8081`; its Kafka connection uses SASL_SSL.
- Kafka Connect: REST API on host port `8083`; worker, producer, and consumer Kafka connections use SASL_SSL.
- ksqlDB: REST API on host port `8088`; Kafka and Streams connections use SASL_SSL.
- Kafka UI: host port `8080`.
- Prometheus: host port `9090`; scrapes Kafka Exporter on port `9308`.

## Prerequisites

- Docker Desktop running Linux containers.
- Docker Compose v2.
- A `.env` file in the project root with the variables listed below.
- Security files in `security/` as listed below.

The `.env` and security credentials are intentionally excluded from source control. Create your own local values; do not commit or email real passwords, JAAS configuration, keystores, or truststores.

Required `.env` variable names:

```text
KAFKA_ADMIN_PASSWORD
SCHEMA_REGISTRY_PASSWORD
CONNECT_PASSWORD
KSQL_PASSWORD
KAFKA_UI_PASSWORD
KAFKA_EXPORTER_PASSWORD
KAFKA_KEYSTORE_PASSWORD
KAFKA_TRUSTSTORE_PASSWORD
ZOOKEEPER_SASL_PASSWORD
```

Required files under `security/`:

```text
admin.properties
jaas.conf
kafka.crt
kafka.keystore.p12
kafka.truststore.p12
key_creds
keystore_creds
truststore_creds
```

## Start the secured stack

Run these commands from the project directory in Command Prompt or PowerShell:

```shell
docker compose -f docker-compose.yml -f docker-compose.security.yml up -d
docker compose -f docker-compose.yml -f docker-compose.security.yml ps
```

Wait until ZooKeeper and Kafka report `healthy`. Kafka Connect may take a little longer to become healthy.

## Host endpoints

| Service | URL / host port |
|---|---|
| Kafka (SASL_SSL) | `localhost:9093` |
| Kafka UI | <http://localhost:8080> |
| Schema Registry | <http://localhost:8081> |
| Kafka Connect REST | <http://localhost:8083> |
| ksqlDB REST | <http://localhost:8088> |
| Prometheus | <http://localhost:9090> |
| Kafka Exporter metrics | <http://localhost:9308/metrics> |

Inside the Compose network, services use Kafka at `kafka:29093` and Schema Registry at `http://schema-registry:8081`.

## Assessment smoke test (Command Prompt)

### 1. Create the topic

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka kafka-topics --bootstrap-server kafka:29093 --command-config /etc/kafka/secrets/admin.properties --create --topic assessment-events --partitions 1 --replication-factor 1
```

Describe it:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka kafka-topics --bootstrap-server kafka:29093 --command-config /etc/kafka/secrets/admin.properties --describe --topic assessment-events
```

### 2. Register the Avro schema

The file `assessment-event-schema.json` contains the Schema Registry request body.

```cmd
curl -X POST -H "Content-Type: application/vnd.schemaregistry.v1+json" --data-binary "@assessment-event-schema.json" http://localhost:8081/subjects/assessment-events-value/versions
curl http://localhost:8081/subjects
```

### 3. Produce and consume an Avro event

Open two terminals in the project directory. Start the consumer in the first terminal:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka-connect kafka-avro-console-consumer --bootstrap-server kafka:29093 --topic assessment-events --from-beginning --consumer.config /etc/kafka/secrets/admin.properties --property schema.registry.url=http://schema-registry:8081
```

Start the producer in the second terminal:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka-connect kafka-avro-console-producer --bootstrap-server kafka:29093 --topic assessment-events --producer.config /etc/kafka/secrets/admin.properties --property schema.registry.url=http://schema-registry:8081 --property "value.schema={\"type\":\"record\",\"name\":\"AssessmentEvent\",\"namespace\":\"com.talentforge.kafka\",\"fields\":[{\"name\":\"eventId\",\"type\":\"string\"},{\"name\":\"type\",\"type\":\"string\"},{\"name\":\"message\",\"type\":\"string\"}]}"
```

At the producer prompt, enter one JSON record on a single line:

```json
{"eventId":"evt-001","type":"TEST","message":"Hello from the secured Kafka assessment"}
```

The consumer should display the same event. Press `Ctrl+C` in each terminal to stop the console tools.

## API and monitoring checks

Run from Command Prompt:

```cmd
curl http://localhost:8081/subjects
curl http://localhost:8083/
curl http://localhost:8088/info
```

Prometheus targets are available at <http://localhost:9090/targets>. Useful exporter metrics include `kafka_topic_partition_current_offset` and `kafka_consumergroup_lag` where available.

## Security and limitations

- Kafka client connections use TLS encryption and SASL/PLAIN authentication with separate service credentials.
- The demo does not configure Kafka ACL authorization. Do not treat distinct SASL users as topic-level authorization boundaries.
- The Kafka REST endpoints and monitoring UI are local demo endpoints and are not configured for TLS or authentication. Their host ports are bound to loopback in the security override, except Prometheus, which the base Compose file publishes on all interfaces.
- This is a single-broker, single-node assessment environment with replication factor 1; it does not provide high availability. ZooKeeper is used; a KRaft deployment was not implemented.
- For production, use a multi-node deployment, least-privilege ACLs, managed secrets, restricted network access, authenticated service endpoints, backup and recovery procedures, and a planned KRaft architecture.

## Stop the stack

Stop and remove containers and the Compose network while keeping named data volumes:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml down
```

Remove stored Kafka and ZooKeeper data only when you intentionally want a clean reset:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml down -v
```
