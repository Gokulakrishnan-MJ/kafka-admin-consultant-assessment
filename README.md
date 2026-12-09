# Kafka Admin / Consultant Engineer Assessment

I built this project to practise running a secured Kafka environment locally and to demonstrate the main parts of the assessment: broker setup, TLS and SASL/PLAIN, Schema Registry, Kafka Connect, ksqlDB, and basic monitoring.

The Compose setup runs a single Kafka broker with ZooKeeper. Prometheus and Kafka Exporter provide a small monitoring example. This is a local assessment environment, not a production cluster.

## What you need

Use Windows with Docker Desktop set to Linux containers. OpenSSL and Java's `keytool` are also needed to create the local certificates and keystores.

Install and check:

- Docker Desktop, with its engine running.
- Docker Compose v2 (included with Docker Desktop). Check with `docker compose version`.
- OpenSSL. Check with `openssl version`. Git for Windows includes OpenSSL; you can run the commands below from Git Bash if OpenSSL is not on your Command Prompt PATH.
- Java 17 or later, including `keytool`. Check with `java -version` and `keytool -help`.

You do not need a local Kafka installation. The Kafka command-line tools and Avro console producer/consumer are available inside the Kafka Connect container.

Make sure these host ports are free: `8080`, `8081`, `8083`, `8088`, `9090`, `9092`, `9093`, and `9308`. The security override binds the service web ports to localhost; Prometheus is published by the base Compose file.

## Create local config and security files

The files containing passwords and private keys are intentionally ignored by Git. Create them on your machine before starting Compose. Run the following in **Command Prompt** from the project folder. The commands use OpenSSL to generate a development CA and a broker certificate. They are suitable for this local demo only.

### 1. Create a `.env` file with local passwords

Run this PowerShell command from Command Prompt to create random passwords in `.env`:

```cmd
powershell -NoProfile -Command "$names='KAFKA_ADMIN_PASSWORD','SCHEMA_REGISTRY_PASSWORD','CONNECT_PASSWORD','KSQL_PASSWORD','KAFKA_UI_PASSWORD','KAFKA_EXPORTER_PASSWORD','KAFKA_KEYSTORE_PASSWORD','KAFKA_TRUSTSTORE_PASSWORD','ZOOKEEPER_SASL_PASSWORD'; $lines=$names | ForEach-Object { $bytes=New-Object byte[] 24; [Security.Cryptography.RandomNumberGenerator]::Fill($bytes); $_+'='+[Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','A').Replace('/','B') }; [IO.File]::WriteAllLines('.env',$lines,[Text.Encoding]::ASCII)"
```

Keep this file private. Compose reads it automatically.

### 2. Create the certificate, keystore, and truststore

Create the directory and a short-lived local certificate authority:

```cmd
mkdir security
openssl req -x509 -newkey rsa:2048 -sha256 -days 365 -nodes -keyout security/ca.key -out security/ca.crt -subj "/CN=Kafka Assessment Local CA"
```

Create a broker certificate with `kafka` and `localhost` names so internal Compose clients and local host clients can validate it:

```cmd
openssl req -newkey rsa:2048 -nodes -keyout security/kafka.key -out security/kafka.csr -subj "/CN=kafka"
echo subjectAltName=DNS:kafka,DNS:localhost,IP:127.0.0.1>security/kafka.ext
openssl x509 -req -in security/kafka.csr -CA security/ca.crt -CAkey security/ca.key -CAcreateserial -out security/kafka.crt -days 365 -sha256 -extfile security/kafka.ext
```

Create the PKCS12 stores. When prompted, use the keystore/truststore passwords from `.env`. For the private key password, use the same value as `KAFKA_KEYSTORE_PASSWORD`:

```cmd
openssl pkcs12 -export -in security/kafka.crt -inkey security/kafka.key -certfile security/ca.crt -name kafka -out security/kafka.keystore.p12
keytool -importcert -noprompt -alias assessment-ca -file security/ca.crt -keystore security/kafka.truststore.p12 -storetype PKCS12
```

For less typing, you can temporarily set the environment variables in PowerShell from the values you chose for `.env`, then append `-passout env:KAFKA_KEYSTORE_PASSWORD` to the OpenSSL export and `-storepass $env:KAFKA_TRUSTSTORE_PASSWORD` to the keytool command. Do not put real passwords in screenshots, terminal history, or Git.

### 3. Create the Docker credential files

The credential files contain the store passwords as plain text because the Confluent images read them that way. Create them from PowerShell, replacing the example text with the matching values from your private `.env`:

```powershell
Set-Content -NoNewline security/keystore_creds '<KAFKA_KEYSTORE_PASSWORD>'
Set-Content -NoNewline security/key_creds '<KAFKA_KEYSTORE_PASSWORD>'
Set-Content -NoNewline security/truststore_creds '<KAFKA_TRUSTSTORE_PASSWORD>'
```

### 4. Create the Kafka CLI client config

Create `security/admin.properties` in a text editor and replace the placeholders with the values from your local `.env`:

```properties
security.protocol=SASL_SSL
sasl.mechanism=PLAIN
sasl.jaas.config=org.apache.kafka.common.security.plain.PlainLoginModule required username="admin" password="<KAFKA_ADMIN_PASSWORD>";
ssl.truststore.location=/etc/kafka/secrets/kafka.truststore.p12
ssl.truststore.password=<KAFKA_TRUSTSTORE_PASSWORD>
ssl.truststore.type=PKCS12
```

This path is the path inside containers. Do not use Windows backslashes here.

### 5. Create ZooKeeper's JAAS config

Create `security/jaas.conf` and replace the placeholder with the same ZooKeeper password used for `ZOOKEEPER_SASL_PASSWORD`:

```text
Server {
  org.apache.zookeeper.server.auth.DigestLoginModule required
  user_admin="<ZOOKEEPER_SASL_PASSWORD>";
};
```

The `security/kafka.crt` file is public and can be shared. Keep `.env`, `security/ca.key`, `security/kafka.key`, `security/kafka.csr`, `security/kafka.ext`, `security/ca.crt`, all `.p12` files, credential files, `admin.properties`, and `jaas.conf` local. The `.gitignore` covers the sensitive runtime files.

## Start the stack

From the project folder, run:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml up -d
docker compose -f docker-compose.yml -f docker-compose.security.yml ps
```

Wait for ZooKeeper and Kafka to report healthy. Kafka Connect may need an extra minute. If Compose reports that a host port is already in use, stop the other app/container using it, or change the host side of that service's `ports` mapping in the Compose files.

## Services and ports

| Service | Address |
|---|---|
| Kafka, TLS + SASL/PLAIN | `localhost:9093` |
| Kafka UI | <http://localhost:8080> |
| Schema Registry | <http://localhost:8081> |
| Kafka Connect REST | <http://localhost:8083> |
| ksqlDB REST | <http://localhost:8088> |
| Prometheus | <http://localhost:9090> |
| Kafka Exporter metrics | <http://localhost:9308/metrics> |

Containers connect to Kafka at `kafka:29093` and Schema Registry at `http://schema-registry:8081`.

## Run the assessment smoke test

Commands below are for **Command Prompt** in the project folder.

### Create and inspect the topic

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka kafka-topics --bootstrap-server kafka:29093 --command-config /etc/kafka/secrets/admin.properties --create --topic assessment-events --partitions 1 --replication-factor 1
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka kafka-topics --bootstrap-server kafka:29093 --command-config /etc/kafka/secrets/admin.properties --describe --topic assessment-events
```

### Register the Avro schema

The request body is in `assessment-event-schema.json`:

```cmd
curl -X POST -H "Content-Type: application/vnd.schemaregistry.v1+json" --data-binary "@assessment-event-schema.json" http://localhost:8081/subjects/assessment-events-value/versions
curl http://localhost:8081/subjects
```

### Produce and consume an Avro event

Open two Command Prompt windows in the project directory. In the first, start the consumer:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka-connect kafka-avro-console-consumer --bootstrap-server kafka:29093 --topic assessment-events --from-beginning --consumer.config /etc/kafka/secrets/admin.properties --property schema.registry.url=http://schema-registry:8081
```

In the second, start the producer:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml exec kafka-connect kafka-avro-console-producer --bootstrap-server kafka:29093 --topic assessment-events --producer.config /etc/kafka/secrets/admin.properties --property schema.registry.url=http://schema-registry:8081 --property "value.schema={\"type\":\"record\",\"name\":\"AssessmentEvent\",\"namespace\":\"com.talentforge.kafka\",\"fields\":[{\"name\":\"eventId\",\"type\":\"string\"},{\"name\":\"type\",\"type\":\"string\"},{\"name\":\"message\",\"type\":\"string\"}]}"
```

At the producer prompt, enter this JSON on one line. The consumer should show the same event:

```json
{"eventId":"evt-001","type":"TEST","message":"Hello from the secured Kafka assessment"}
```

Press `Ctrl+C` in both windows when finished.

## Check the APIs and monitoring

```cmd
curl http://localhost:8081/subjects
curl http://localhost:8083/
curl http://localhost:8088/info
```

Prometheus targets are at <http://localhost:9090/targets>. Kafka Exporter metrics include `kafka_topic_partition_current_offset` and, when available, `kafka_consumergroup_lag`.

## Security notes

Kafka client traffic is encrypted with TLS and authenticated with SASL/PLAIN. This demo does not configure Kafka ACLs, so the separate service usernames are not topic-level authorization boundaries. The local REST and monitoring endpoints are not authenticated. The Compose setup uses one broker with replication factor 1, so it is not highly available. ZooKeeper is used rather than KRaft.

For production, use multiple brokers, ACLs, managed secrets, network restrictions, authenticated service endpoints, backup and recovery, and a planned KRaft deployment.

## Stop the stack

Stop containers and the Compose network while retaining named data volumes:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml down
```

Remove Kafka and ZooKeeper data only if you want a clean reset:

```cmd
docker compose -f docker-compose.yml -f docker-compose.security.yml down -v
```
