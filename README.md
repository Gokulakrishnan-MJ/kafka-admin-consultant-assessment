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

- Docker Desktop running Linux containers, with Docker Compose 2.24.4 or later (`docker compose version`), for the `!override` port mappings.
- Java JDK 17 or later with `keytool` on PATH (`keytool -help`).
- Windows PowerShell 5.1 or later. No separate OpenSSL or Kafka installation is needed.
- Available host ports: 8080, 8081, 8083, 8088, 9090, 9093 and 9308. Allow enough Docker memory for all eight services (8 GB recommended).

## Prepare local security files

From a fresh checkout, run in Command Prompt:

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-security.ps1
```

The script generates random service passwords in `.env`, a local self-signed broker certificate with SANs for `kafka`, `localhost` and `127.0.0.1`, matching PKCS12 stores, credential files, `admin.properties` and all three JAAS sections. The same certificate is trusted by the Java clients and Kafka Exporter. It replaces the sample public certificate in a fresh checkout, and refuses to run if existing local credentials are found. Keep all generated private files local; never commit `.env` or the stores. Do not commit the newly generated public certificate either unless intentionally updating the example.

This setup is for local development; it does not establish a production certificate authority.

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

### Verify Kafka authentication

From Command Prompt, list topics using the trusted certificate and admin credentials:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka kafka-topics --bootstrap-server kafka:29093 --command-config /etc/kafka/secrets/admin.properties --list
```

Then use the same truststore and username but replace the password in a temporary container-side configuration. This leaves the original credentials intact:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka bash -c "sed 's/password=[^;]*;/password=\"intentionally-wrong-password\";/' /etc/kafka/secrets/admin.properties > /tmp/assessment-invalid.properties; kafka-topics --bootstrap-server kafka:29093 --command-config /tmp/assessment-invalid.properties --list; result=$?; rm -f /tmp/assessment-invalid.properties; exit $result"
```

The first command should list topics. The second should fail with a SASL authentication error. A DNS, TLS or connection error does not establish that invalid credentials were rejected. This check demonstrates authentication, not Kafka ACL authorization.

Run from Command Prompt:

```cmd
curl http://localhost:8081/subjects
curl http://localhost:8083/
curl http://localhost:8088/info
```

Prometheus targets are available at <http://localhost:9090/targets>. Useful exporter metrics include `kafka_topic_partition_current_offset` and `kafka_consumergroup_lag` where available.

## Demo results (9 December 2026)

I started all eight services, created `assessment-events` with one partition and replication factor 1, registered its Avro schema, and successfully produced and consumed a sample event. After restarting the stack with the corrected port mappings, the topic was still available. Valid admin credentials listed topics; a deliberately incorrect password was rejected with `SaslAuthenticationException`.

| Evidence | Result |
|---|---|
| [Docker startup](ScreenShots/01-docker-services-Terminal.png) | All services started |
| [Docker Desktop](ScreenShots/01-docker-services.png) | Eight containers and corrected port mappings |
| [Topic and schema](ScreenShots/02-Topic%20%26%20Schema%20create%20%26%20Describe.png) | Topic created, schema registered, Connect and ksqlDB APIs responding |
| [Authentication](ScreenShots/03-Valid%26Invalid%20Authentication.png) | Valid login succeeds, invalid password rejected |

See [authentication and restart results](docs/evidence/authentication.md) for the command output and [implementation checklist](IMPLEMENTATION_CHECKLIST.md) for remaining work. Credential generation passed in an isolated copy; full startup with newly generated credentials and live Prometheus metrics validation remain pending.

## Security and limitations

- Kafka client connections use TLS encryption and SASL/PLAIN authentication with separate service credentials.
- The demo does not configure Kafka ACL authorization. Do not treat distinct SASL users as topic-level authorization boundaries.
- The REST endpoints and monitoring UI are local demo endpoints and are not configured for TLS or authentication. All published ports bind to loopback in the secured configuration. The base file's plaintext port 9092 is replaced by 9093, and internal Kafka traffic uses 29093. ZooKeeper is not published; its SASL configuration is not a claim of enforced ZooKeeper ACLs or TLS.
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
