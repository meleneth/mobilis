# frozen_string_literal: true

module Mobilis
  module ContainerVersions
    GRAFBASE_GATEWAY = "ghcr.io/grafbase/gateway:0.53.5"
    GRAFBASE_CLI = "0.105.1"
    # ─── Language Runtimes ─────────────────────────────────────
    CRYSTAL     = "crystallang/crystal:1.22.3-alpine"
    GOLANG      = "golang:1.27.4-trixie"
    JAVA        = "eclipse-temurin:25.0.5.1_2-jdk-jammy"
    NODE        = "node:26.14.0-trixie"
    PYTHON      = "python:3.15.2-trixie"
    RUBY        = "ruby:4.0.10-trixie"
    BUNDLER     = "4.1.1"
    RUST        = "rust:1.100.1-trixie"

    # ─── Databases ─────────────────────────────────────────────
    CASSANDRA   = "cassandra:5.0.9-trixie"
    COUCHDB     = "couchdb:3.5.3"
    MARIADB     = "mariadb:13.1.2-ubi"
    MEMCACHED   = "memcached:1.6.46-alpine"
    MONGODB     = "mongo:9.0.8-resolute"
    MYSQL       = "mysql:26.10.0.1"
    POSTGRES    = "postgres:19.0-trixie"
    REDIS       = "redis:8.12.1-trixie"
    VALKEY      = "valkey/valkey:9.2.1-trixie"

    # ─── Framework Stacks ──────────────────────────────────────
    AIRFLOW_VERSION = "3.4.0"
    AIRFLOW_PYTHON = "3.12"
    AIRFLOW     = "apache/airflow:#{AIRFLOW_VERSION}-python#{AIRFLOW_PYTHON}"
    FASTAPI     = "tiangolo/uvicorn-gunicorn-fastapi:python3.11-2026-12-07"
    JEKYLL      = "jekyll/jekyll:4.4.1"
    RAILS_BUILDER = "ghcr.io/your-org/rails-builder:latest"

    # ─── Observability / Telemetry ─────────────────────────────
    GRAFANA     = "grafana/grafana:13.3.2"
    JAEGER      = "jaegertracing/jaeger:2.23.0"
    LOKI        = "grafana/loki:3.7.11"
    OTEL_COLLECTOR = "otel/opentelemetry-collector-contrib:0.166.0"
    PROMETHEUS  = "prom/prometheus:v3.16.0"
    ALLOY       = "grafana/alloy:v1.22.0"

    # ─── Messaging / Queues ────────────────────────────────────
    NATS        = "nats:2.15.3-alpine"
    RABBITMQ    = "rabbitmq:4.4.1-management"
    LOCALSTACK  = "localstack/localstack:2026.11.2"
    KAFKA       = "apache/kafka:4.4.0"
    GOAWS       = "admiralpiett/goaws:v0.5.4"
    GOOGLE_CLOUD_EMULATORS = "gcr.io/google.com/cloudsdktool/google-cloud-cli:594.0.1-emulators"

    # ─── Search / Indexing ─────────────────────────────────────
    ELASTICSEARCH = "docker.elastic.co/elasticsearch/elasticsearch:9.6.0"
    OPENSEARCH    = "opensearchproject/opensearch:3.10.1"

    # ─── Proxies / HTTP ────────────────────────────────────────
    ENVOY       = "envoyproxy/envoy:v1.40.2"
    CADDY       = "caddy:2.11.9-alpine"
    NGINX       = "nginx:1.30.8-trixie"
    TRAEFIK     = "traefik:v3.8.1"

    # ─── Dev / Infra Tools ─────────────────────────────────────
    DEBIAN = "debian:13.8-slim"
    ALPINE      = "alpine:3.25.0"
    BUSYBOX     = "busybox:1.36.1"
    CURL        = "curlimages/curl:8.23.0"
    DIND        = "docker:29.10.1-dind"
    DIND_ROOTLESS = "docker:29.10.1-dind-rootless"
    GITLAB_RUNNER = "gitlab/gitlab-runner:alpine-v19.5.5"
    PGADMIN     = "dpage/pgadmin4:9.19.0"

    # ─── Misc ──────────────────────────────────────────────────
    HUGO        = "ghcr.io/gohugoio/hugo:v0.171.2"
    SEAWEEDFS   = "chrislusf/seaweedfs:4.57_full"
    POSTGREST   = "postgrest/postgrest:v16.7"
  end
end
