environment "development"
workers 0
ssl_bind "0.0.0.0", 9443, {
  key: "/certs/localhost-key.pem",
  cert: "/certs/localhost.pem"
}
