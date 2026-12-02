log:
  level: INFO

ping: {}

api:
  dashboard: true

entryPoints:
  web:
    address: ":80"
    http:
      redirections:
        entryPoint:
          to: websecure
          scheme: https
          permanent: true
  websecure:
    address: ":443"
  metrics:
    address: ":8082"

providers:
  docker:
    exposedByDefault: false
    network: proxy

certificatesResolvers:
  homelab:
    acme:
      caServer: ${STEPCA_URL}:9000/acme/acme/directory
      caCertificates:
        - /etc/traefik/root_ca.crt
      certificatesDuration: 720
      storage: /acme/acme.json
      dnsChallenge:
        provider: rfc2136
        resolvers: ["${NAMESERVER_ADDRESS}:53"]

metrics:
  prometheus:
    entryPoint: metrics