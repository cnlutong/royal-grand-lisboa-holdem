# Multi-stage build for Royal Grand Lisboa Hold'em Rust Authoritative Server
FROM rust:1.100-slim-bookworm AS builder
WORKDIR /app
COPY Cargo.toml Cargo.lock ./
COPY crates ./crates
RUN cargo build --release --bin poker-server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=builder /app/target/release/poker-server /usr/local/bin/poker-server

ENV BIND_ADDR=0.0.0.0
ENV PORT=3000
ENV LAN_BEACON=0
ENV RUST_LOG=info
EXPOSE 3000

CMD ["poker-server"]
