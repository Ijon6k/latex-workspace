# =====================================================================
#  containers/d2.Containerfile — Image ringan D2 + rsvg-convert (Podman/Docker)
#
#  Build via: ./diagram.sh setup   (atau: make diagrams-setup)
# =====================================================================
FROM docker.io/library/alpine:3.21

ARG D2_VERSION=v0.10.1

RUN apk add --no-cache \
      ca-certificates \
      curl \
      tar \
      rsvg-convert \
      fontconfig \
      ttf-dejavu \
      ttf-liberation \
      font-noto \
    && curl -fsSL "https://github.com/d2lang/d2/releases/download/${D2_VERSION}/d2-${D2_VERSION}-linux-amd64.tar.gz" \
       -o /tmp/d2.tar.gz \
    && tar -xzf /tmp/d2.tar.gz -C /tmp \
    && install -m 0755 "/tmp/d2-${D2_VERSION}/bin/d2" /usr/local/bin/d2 \
    && rm -rf /tmp/d2.tar.gz "/tmp/d2-${D2_VERSION}" \
    && fc-cache -f

WORKDIR /work
ENTRYPOINT ["d2"]

