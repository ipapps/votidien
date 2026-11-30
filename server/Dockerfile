FROM rust:1.99.1-slim-bookworm AS build
WORKDIR /app
COPY Cargo.toml Cargo.lock ./
COPY crates crates
COPY migrations migrations
COPY .sqlx .sqlx
ENV SQLX_OFFLINE=true
RUN cargo build --release --locked --package api
RUN mkdir -p /srv/public

# No shell and no root user in the final image.
FROM gcr.io/distroless/cc-debian12:nonroot
COPY --from=build /app/target/release/api /api
# Docker gives a new named volume the owner of this folder, here the nonroot user.
COPY --from=build --chown=65532:65532 /srv/public /srv/public
EXPOSE 3000
ENTRYPOINT ["/api"]
