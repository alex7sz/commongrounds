# Migration image for the Cloud Run Job "migrate": Flyway plus the Cloud SQL Auth Proxy,
# with db/migrations baked in. The job sets INSTANCE_CONNECTION_NAME, FLYWAY_URL,
# FLYWAY_USER and FLYWAY_PASSWORD; see scripts/deploy.sh.
FROM flyway/flyway:10
COPY --from=gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.28.1 /cloud-sql-proxy /usr/local/bin/cloud-sql-proxy
COPY migrations /flyway/sql
COPY migrate.sh /usr/local/bin/migrate.sh
ENTRYPOINT ["/usr/local/bin/migrate.sh"]
CMD ["migrate"]
