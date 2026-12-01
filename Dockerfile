FROM caddy:2.11.9-builder AS builder

RUN xcaddy build v2.11.9 \
    --with github.com/greenpau/caddy-security@v1.8.1 \
    --with github.com/greenpau/caddy-security-aws-dyndb@v1.2.1 \
    --with github.com/greenpau/caddy-security-consul@v1.1.1 \
    --with github.com/greenpau/caddy-security-sqlite@v1.1.1 \
    --with github.com/greenpau/caddy-security/plugins/claims-enrichment-static@v1.8.1 \
    --with github.com/greenpau/caddy-security/plugins/cryptographic-signing-rsapss@v1.8.1 \
    --with github.com/greenpau/caddy-security/plugins/external-authorization-httpjson@v1.8.1 \
    --with github.com/greenpau/caddy-security-secrets-aws-secrets-manager@v1.0.1 \
    --with github.com/greenpau/caddy-trace@v1.1.13 \
    --with github.com/pteich/caddy-tlsconsul@v1.5.0 \
    --with github.com/caddy-dns/cloudflare@v0.2.4

RUN go install github.com/greenpau/go-authcrunch/cmd/authdbctl@latest

FROM caddy:2.11.9

LABEL org.opencontainers.image.title=authcrunch
LABEL org.opencontainers.image.description="Authentication Portal"
LABEL org.opencontainers.image.url=https://github.com/greenpau/caddy-security
LABEL org.opencontainers.image.source=https://github.com/greenpau/caddy-security
LABEL org.opencontainers.image.version=1.8.1
LABEL maintainer="greenpau"

COPY --from=builder /usr/bin/caddy /usr/bin/caddy

COPY --from=builder /go/bin/authdbctl /usr/bin/authdbctl

RUN authdbctl --version
