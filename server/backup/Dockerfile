# The same PostgreSQL as the database: pg_dump must not be older than its server.
FROM postgres:17-alpine
RUN apk add --no-cache age rclone
# Holds encrypted files only, for the time of an upload. Docker gives a new
# named volume the owner of this folder.
RUN install -d -o postgres -g postgres /work
COPY backup.sh restore.sh /usr/local/bin/
USER postgres
ENTRYPOINT ["/usr/local/bin/backup.sh"]
