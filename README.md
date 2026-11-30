# IMDB Join Order Benchmark — PostgreSQL

Containerized IMDB database for running the [Join Order Benchmark (JOB)](https://github.com/gregrahn/join-order-benchmark).

## Data sources

### Queries and schema (`join-order-benchmark/`)
Obtained from the repository: https://github.com/gregrahn/join-order-benchmark

Contains the 113 benchmark queries from the paper *"How Good Are Query Optimizers, Really?"* (Leis et al., VLDB 2015), as well as the `schema.sql` and `fkindexes.sql` scripts.

### CSVs (`data/`)
IMDB snapshot from May 2013, made available by CWI:
http://event.cwi.nl/da/job/imdb.tgz

These are the same data used in the original paper (*"A Resource-Aware Deep Cost Model for Big Data Query Processing"* — Yan Li, Liwei Wang, Sheng Wang, Yuan Sun, Zhiyong Peng, IEEE 2022).

## How to run

### Prerequisites
- [Docker](https://www.docker.com/) installed
- ~15GB of free disk space (~4.8GB for the CSVs + ~9.5GB for the populated PostgreSQL volume)

### 0. Download the data

The CSVs are not included in the repository because they are too large (~4.8GB). Download the file before building:

```bash
mkdir -p data
cd data
wget http://event.cwi.nl/da/job/imdb.tgz
tar -xzf imdb.tgz
cd ..
```

### 1. Build the image

PostgreSQL 16 with the `pg_hint_plan` and `hypopg` extensions:

```bash
docker build -t imdb-postgres .
```

The CSVs are **not** copied into the image; they are bind-mounted at run time (next step).
For PostgreSQL 15 instead, add `--build-arg PG_MAJOR=15`.

### 2. Start the container

Run this from the repository root (the `data/` bind mount uses `$PWD`):

```bash
docker run -d \
  --name imdb \
  -p 5436:5432 \
  -v imdb-pgdata:/var/lib/postgresql/data \
  -v "$PWD/data:/data:ro" \
  imdb-postgres \
  postgres -c shared_preload_libraries=pg_hint_plan
```

On the **first** start, PostgreSQL creates the schema, imports all CSVs, builds the indexes
and runs `ANALYZE`. This takes several minutes; follow it with `docker logs -f imdb` and wait
for `PostgreSQL init process complete; ready for start up.`

- `shared_preload_libraries=pg_hint_plan` is required: without it, hint comments are
  silently ignored even though the extension exists. (The image's default `CMD` sets it
  too; it is spelled out here so the requirement is visible.)
- The data lives in the named volume `imdb-pgdata`. Init scripts only run when it is empty,
  so to re-import from scratch: `docker rm -f imdb && docker volume rm imdb-pgdata`.

Check that the hints are active:

```bash
docker exec imdb psql -U postgres -d imdb -c "SHOW pg_hint_plan.enable_hint;"   # -> on
```

### 3. Connect to the database

```bash
docker exec -it imdb psql -U postgres -d imdb
```

Or via any PostgreSQL client (DBeaver, psql, etc.) with:

| Parameter | Value     |
|-----------|-----------|
| Host      | localhost |
| Port      | 5436      |
| Database  | imdb      |
| User      | postgres  |
| Password  | postgres  |

Connection string:

```
DB_URI=postgresql://postgres:postgres@localhost:5436/imdb
```

### 4. Run a benchmark query

```bash
docker exec -i imdb psql -U postgres -d imdb < join-order-benchmark/1a.sql
```

---

## MySQL

### 1. Build the image

```bash
docker build -f Dockerfile.mysql -t imdb-mysql .
```

### 2. Start the container

```bash
docker run -d \
  --name imdb-mysql \
  -p 3306:3306 \
  imdb-mysql
```

> If port 3306 is already in use, change the host port: `-p 3307:3306`

### 3. Connect to the database

```bash
docker exec -it imdb-mysql mysql -u root -pmysql imdb
```

Or via any MySQL client (DBeaver, MySQL Workbench, etc.) with:

| Parameter | Value     |
|-----------|-----------|
| Host      | localhost |
| Port      | 3306      |
| Database  | imdb      |
| User      | root      |
| Password  | mysql     |

### 4. Run a benchmark query

```bash
docker exec -i imdb-mysql mysql -u root -pmysql imdb < join-order-benchmark/1a.sql
```
