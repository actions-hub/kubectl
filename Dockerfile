FROM alpine:3.25
LABEL maintainer="Serhiy Mitrovtsiy <mitrovtsiy@ukr.net>"

ARG TARGETPLATFORM
ARG KUBE_VERSION="v1.38.0"

COPY entrypoint.sh /entrypoint.sh

RUN case "$TARGETPLATFORM" in \
        linux/arm/v7) ARCHITECTURE=arm ;; \
        linux/arm64) ARCHITECTURE=arm64 ;; \
        *) ARCHITECTURE=amd64 ;; \
    esac && \
    chmod +x /entrypoint.sh && \
    apk add --no-cache openssl curl ca-certificates && \
    URL="https://dl.k8s.io/release/$KUBE_VERSION/bin/linux/$ARCHITECTURE/kubectl" && \
    curl -fsSL --retry 3 "$URL" -o /usr/local/bin/kubectl && \
    CHECKSUM=$(curl -fsSL --retry 3 "$URL.sha256") && \
    echo "$CHECKSUM  /usr/local/bin/kubectl" | sha256sum -c - && \
    chmod +x /usr/local/bin/kubectl

ENTRYPOINT ["/entrypoint.sh"]
CMD ["cluster-info"]
