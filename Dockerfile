# PG_MAJOR is a build arg so other projects that still need 15 can keep it:
#   docker build --build-arg PG_MAJOR=15 -t imdb-postgres:15 .
# The Athena pilot config (configs/experiment_job.yaml) expects major 16.
ARG PG_MAJOR=16
FROM postgres:${PG_MAJOR}
ARG PG_MAJOR

# HypoPG (index advisor) + pg_hint_plan (physical hints for the Athena pilot).
# Both come from the PGDG apt repo that the official postgres image already configures,
# so the extension is built against exactly this server's major version.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      postgresql-${PG_MAJOR}-hypopg \
      postgresql-${PG_MAJOR}-pg-hint-plan \
 && rm -rf /var/lib/apt/lists/*

# Database settings
ENV POSTGRES_DB=imdb
ENV POSTGRES_PASSWORD=postgres

# 1. The CSVs are NOT copied into the image. The import below runs at the container's
# first start (docker-entrypoint-initdb.d), not at build time, so a COPY here would leave
# ~4.8GB of dead data in an image layer forever. Bind-mount them read-only instead:
#   docker run ... -v "$PWD/data:/data:ro" ...
# If /data is not mounted, 02_import.sql fails on the first COPY and the init aborts
# loudly, instead of producing an empty database. (Dockerfile.dockerignore keeps data/
# out of this build context; Dockerfile.mysql still COPYs it and is unaffected.)

# 2. Initialization scripts (numbered to guarantee logical order)
# Step 00: Enable extensions. pg_hint_plan's CREATE EXTENSION only adds the optional hint
# table; the hints themselves work only because the library is preloaded (see CMD below).
RUN printf 'CREATE EXTENSION IF NOT EXISTS hypopg;\nCREATE EXTENSION IF NOT EXISTS pg_trgm;\nCREATE EXTENSION IF NOT EXISTS pg_hint_plan;\n' > /docker-entrypoint-initdb.d/00_extensions.sql

# Step 01: Create the table structure (from the subfolder)
COPY join-order-benchmark/schema.sql /docker-entrypoint-initdb.d/01_schema.sql

# Step 02: Populate the tables (from the root)
COPY import_data.sql /docker-entrypoint-initdb.d/02_import.sql

# Step 03: Create foreign keys and indexes (from the subfolder)
COPY join-order-benchmark/fkindexes.sql /docker-entrypoint-initdb.d/03_indexes.sql

# Step 04: Collect planner statistics right after the load. Without this, pg_stats stays
# empty until autovacuum happens to run, and the planner works from defaults in the
# meantime: the measured plans would depend on when the first query arrived.
RUN printf 'ANALYZE;\n' > /docker-entrypoint-initdb.d/04_analyze.sql

# Preload pg_hint_plan. Without it hint comments are silently ignored, even with the
# extension created. The entrypoint also passes these flags to the temporary server it
# runs for the init scripts, so CREATE EXTENSION above sees the library too.
CMD ["postgres", "-c", "shared_preload_libraries=pg_hint_plan"]
