ui            = true
log_level     = "info"
disable_mlock = true        

storage "raft" {
  path    = "/vault/file"
  node_id = "vault-1"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  tls_cert_file   = "/vault/tls/tls.crt"
  tls_key_file    = "/vault/tls/tls.key"
  tls_min_version = "tls12"
}

api_addr     = "https://vault.int.devhomelab.site:8200"
cluster_addr = "https://vault.int.devhomelab.site:8201"