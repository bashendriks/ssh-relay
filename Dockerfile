# SSH relay: wstunnel server that forwards only to allowed host:port targets
FROM alpine:3

ARG WSTUNNEL_VERSION=11.1.0
RUN wget -qO /tmp/wstunnel.tgz \
      "https://github.com/erebe/wstunnel/releases/download/v${WSTUNNEL_VERSION}/wstunnel_${WSTUNNEL_VERSION}_linux_amd64.tar.gz" \
 && tar xzf /tmp/wstunnel.tgz -C /usr/local/bin wstunnel \
 && chmod 755 /usr/local/bin/wstunnel \
 && rm /tmp/wstunnel.tgz \
 && adduser -D relay

COPY start.sh /usr/local/bin/start.sh
RUN sed -i 's/\r$//' /usr/local/bin/start.sh && chmod 755 /usr/local/bin/start.sh

USER relay
# Lyngbak derives the public port from EXPOSE; its ingress only reaches 5000
EXPOSE 5000
ENTRYPOINT ["/usr/local/bin/start.sh"]
