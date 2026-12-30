# syntax=docker/dockerfile:1

# The web bundle is the same for every platform, so it is built once, natively,
# with the Flutter version CI uses.
FROM --platform=$BUILDPLATFORM debian:bookworm-slim AS web-builder
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch 3.50.2 https://github.com/flutter/flutter.git /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH
WORKDIR /src/flutter_app
COPY flutter_app/pubspec.yaml flutter_app/pubspec.lock* ./
COPY flutter_app/third_party/ ./third_party/
RUN flutter pub get
COPY flutter_app/ ./
RUN flutter build web --release --base-href /app/

FROM golang:1.27 AS go-builder
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY cmd/ ./cmd/
COPY internal/ ./internal/
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/neoaccess ./cmd/neoaccess

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=go-builder /out/neoaccess /usr/local/bin/neoaccess
COPY --from=web-builder /src/flutter_app/build/web /app/web
COPY landing/ /app/landing

ENV NEOACCESS_ADDR=0.0.0.0:8090
ENV NEOACCESS_DATA_DIR=/data
ENV NEOACCESS_APP_DIR=/app/web
ENV NEOACCESS_LANDING_DIR=/app/landing
ENV NEOACCESS_CONTAINER=true

VOLUME ["/data"]
EXPOSE 8090
ENTRYPOINT ["/usr/local/bin/neoaccess"]
