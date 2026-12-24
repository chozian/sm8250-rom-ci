# shellcheck shell=bash
# File names that must never be in the repo: state files, private keys and keystores.
# check-policy.sh and scan-secrets.sh source this file, so both use the same list.

# is_forbidden_file PATH
is_forbidden_file() {
  local name=${1##*/}
  case ${name,,} in
    *.tfstate | *.tfstate.* | *.tfplan | *.pem | *.key | *.pk8 | *.p12 | *.pfx | *.jks | *.keystore | \
      id_rsa | id_ecdsa | id_ed25519) return 0 ;;
  esac
  return 1
}
