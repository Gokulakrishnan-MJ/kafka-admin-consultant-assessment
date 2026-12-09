# Assessment improvement checklist

Work through the phases in order. Mark a task complete only after its expected result has been demonstrated. Save sanitized evidence under `docs/evidence/`.

## 1. Reproducible local setup
- [x] Extend `.gitignore` to exclude generated private keys and credentials.
- [x] Add a PowerShell setup script that creates local credentials, certificate, stores and JAAS/client configuration.
- [x] Document prerequisites and the setup command.
- [x] Verify credential generation in an isolated copy without existing secrets (all nine files generated successfully).
- [ ] Verify complete startup from a fresh checkout with generated credentials.

## 2. Security configuration
- [x] Remove the unused host port 9092 from the secured Compose configuration (verified via merged Compose config).
- [x] Review published endpoints and document security boundaries (all seven published ports bind to loopback).
- [x] Confirm broker and dependent services start with the revised configuration (user confirmed restart; Kafka and Connect healthy, services started; 9092 absent).

## 3. Authentication checks
- [x] Confirm topic listing succeeds with trusted certificate and valid credentials.
- [x] Confirm an incorrect password is rejected with SaslAuthenticationException.
- [x] Capture sanitized output of both checks in `docs/evidence/authentication.md`.

## 4. Monitoring
- [ ] Verify Prometheus and Kafka Exporter targets are UP.
- [ ] Demonstrate partition offset movement and consumer lag.
- [ ] Add and demonstrate useful alert rules.

## 5. Avro and ksqlDB
- [ ] Create `assessment-events` and register the Avro schema.
- [ ] Produce and consume a matching event.
- [ ] Create a ksqlDB stream and query the same event.

## 6. Kafka Connect
- [ ] Configure a small demo connector.
- [ ] Demonstrate a RUNNING connector/task and its output.

## 7. Operational walkthrough
- [ ] Add an architecture diagram and explain listener, storage and replication settings.
- [ ] Document the actual port binding incident and recovery, without claiming an unverified root cause.
- [ ] Demonstrate data persistence through a restart and document production limitations.

## 8. Submission
- [ ] Record actual demo results and sanitized screenshots.
- [ ] Update the README with the complete end-to-end walkthrough and expected outputs.
- [ ] Review the public repository for secrets and synchronize the completed changes.

## 9. Bonus: KRaft
- [ ] If time permits, add a separate KRaft deployment and validate its startup and message flow.
