# Authentication and restart validation

Validated on 9 December 2026 using the existing local credentials and updated secured Compose configuration.

## Restart

After `docker compose -f docker-compose.yml -f docker-compose.security.yml down` and `up -d`, Kafka and ZooKeeper reported healthy during startup. Kafka Connect also reported healthy in the subsequent status output. The remaining services started. All seven published ports were bound to 127.0.0.1; port 9092 was absent.

## Valid credentials

The admin topic-list command against `kafka:29093` returned:

```text
__consumer_offsets
_confluent-command
_confluent-ksql-assessment_ksql__command_topic
_connect-configs
_connect-offsets
_connect-status
_schemas
assessment-events
```

The existing assessment topic remained available after the restart.

## Incorrect password

The same topic-list command with a deliberately incorrect password and the same truststore returned:

```text
org.apache.kafka.common.errors.SaslAuthenticationException: Authentication failed: Invalid username or password
Error while executing topic command : Authentication failed: Invalid username or password
```

Expected rejection observed. This demonstrates SASL authentication over TLS, not topic-level ACL authorization. No actual credentials are included in this evidence.
