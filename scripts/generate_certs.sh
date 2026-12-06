#!/usr/bin/env bash
# Generate a self-signed TLS certificate and RSA private key for the Battle Royale of the Bands server.
# Outputs certs/cert.crt and certs/key.key (compatible with Godot 4 X509Certificate / CryptoKey).

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

COMMON_NAME="localhost"
DAYS=365
KEY_BITS=2048
OUT_DIR="${SCRIPT_DIR}/certs"
FORCE=0

DNS_NAMES=("localhost" "ca.johnwesthoff.com")
IP_ADDRESSES=("127.0.0.1" "::1")

usage() {
	cat <<EOF
Usage: $(basename "$0") [OPTIONS] [EXTRA_HOST_OR_IP...]

Generates a self-signed X.509 v3 TLS certificate (cert.crt) and unencrypted
RSA private key (key.key) in PEM format for the dedicated server.

Options:
  --cn NAME        Common Name (default: localhost)
  --host HOST      Add a DNS Subject Alternative Name (repeatable)
  --ip IP          Add an IP Subject Alternative Name (repeatable)
  --days N         Certificate validity in days (default: 365)
  --bits N         RSA key size in bits (default: 2048)
  --out-dir DIR    Output directory (default: ./certs next to this script)
  -f, --force      Overwrite existing cert.crt / key.key without prompting
  -h, --help       Show this help message

Any extra positional arguments are automatically added as DNS or IP SANs.

Examples:
  ./$(basename "$0")
  ./$(basename "$0") --cn play.example.com --host play.example.com --ip 203.0.113.10
  ./$(basename "$0") --force 192.168.1.50 myserver.local
EOF
}

is_ip() {
	local val="$1"
	# IPv4 (4 dot-separated octets) or IPv6 (contains colon)
	if [[ "$val" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || [[ "$val" == *:* ]]; then
		return 0
	fi
	return 1
}

array_contains() {
	local needle="$1"
	shift
	local item
	for item in "$@"; do
		if [[ "$item" == "$needle" ]]; then
			return 0
		fi
	done
	return 1
}

add_dns() {
	local host="$1"
	if [[ -n "$host" ]] && ! array_contains "$host" "${DNS_NAMES[@]}"; then
		DNS_NAMES+=("$host")
	fi
}

add_ip() {
	local ip="$1"
	if [[ -n "$ip" ]] && ! array_contains "$ip" "${IP_ADDRESSES[@]}"; then
		IP_ADDRESSES+=("$ip")
	fi
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--cn)
			[[ $# -ge 2 ]] || { echo "Error: --cn requires a value." >&2; exit 1; }
			COMMON_NAME="$2"
			shift 2
			;;
		--host)
			[[ $# -ge 2 ]] || { echo "Error: --host requires a value." >&2; exit 1; }
			add_dns "$2"
			shift 2
			;;
		--ip)
			[[ $# -ge 2 ]] || { echo "Error: --ip requires a value." >&2; exit 1; }
			add_ip "$2"
			shift 2
			;;
		--days)
			[[ $# -ge 2 ]] || { echo "Error: --days requires a value." >&2; exit 1; }
			DAYS="$2"
			shift 2
			;;
		--bits)
			[[ $# -ge 2 ]] || { echo "Error: --bits requires a value." >&2; exit 1; }
			KEY_BITS="$2"
			shift 2
			;;
		--out-dir)
			[[ $# -ge 2 ]] || { echo "Error: --out-dir requires a value." >&2; exit 1; }
			OUT_DIR="$2"
			shift 2
			;;
		-f|--force)
			FORCE=1
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		--)
			shift
			while [[ $# -gt 0 ]]; do
				if is_ip "$1"; then
					add_ip "$1"
				else
					add_dns "$1"
				fi
				shift
			done
			;;
		-*)
			echo "Error: Unknown option: $1" >&2
			echo "Run '$(basename "$0") --help' for usage." >&2
			exit 1
			;;
		*)
			if is_ip "$1"; then
				add_ip "$1"
			else
				add_dns "$1"
			fi
			shift
			;;
	esac
done

if ! command -v openssl >/dev/null 2>&1; then
	echo "Error: 'openssl' is required but was not found in PATH." >&2
	echo "Install it via your package manager (e.g. 'sudo apt install openssl', 'sudo dnf install openssl', or 'sudo pacman -S openssl')." >&2
	exit 1
fi

if ! [[ "$DAYS" =~ ^[0-9]+$ ]] || (( DAYS < 1 )); then
	echo "Error: --days must be a positive integer." >&2
	exit 1
fi

if ! [[ "$KEY_BITS" =~ ^[0-9]+$ ]] || (( KEY_BITS < 2048 )); then
	echo "Error: --bits must be an integer >= 2048." >&2
	exit 1
fi

# Ensure Common Name is also included in SANs
if is_ip "$COMMON_NAME"; then
	add_ip "$COMMON_NAME"
else
	add_dns "$COMMON_NAME"
fi

CERT_FILE="${OUT_DIR}/cert.crt"
KEY_FILE="${OUT_DIR}/key.key"

if [[ -e "$CERT_FILE" || -e "$KEY_FILE" ]] && [[ "$FORCE" -ne 1 ]]; then
	if [[ -t 0 ]]; then
		read -r -p "Existing certificate files found in '${OUT_DIR}'. Overwrite? [y/N] " reply
		if [[ ! "$reply" =~ ^[Yy]$ ]]; then
			echo "Aborted."
			exit 0
		fi
	else
		echo "Error: Certificate files already exist in '${OUT_DIR}'. Pass --force to overwrite." >&2
		exit 1
	fi
fi

mkdir -p "$OUT_DIR"

TMP_CFG="$(mktemp)"
trap 'rm -f "$TMP_CFG"' EXIT

{
	cat <<EOF
[req]
default_bits       = ${KEY_BITS}
prompt             = no
default_md         = sha256
distinguished_name = dn
x509_extensions    = v3_ext

[dn]
CN = ${COMMON_NAME}

[v3_ext]
basicConstraints = critical, CA:FALSE
keyUsage         = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName   = @alt_names

[alt_names]
EOF
	idx=1
	for host in "${DNS_NAMES[@]}"; do
		printf 'DNS.%d = %s\n' "$idx" "$host"
		idx=$((idx + 1))
	done
	idx=1
	for ip in "${IP_ADDRESSES[@]}"; do
		printf 'IP.%d = %s\n' "$idx" "$ip"
		idx=$((idx + 1))
	done
} > "$TMP_CFG"

# Generate private key and self-signed X.509 v3 certificate
openssl req -x509 \
	-newkey "rsa:${KEY_BITS}" \
	-nodes \
	-sha256 \
	-days "$DAYS" \
	-keyout "$KEY_FILE" \
	-out "$CERT_FILE" \
	-config "$TMP_CFG" \
	-extensions v3_ext \
	2>/dev/null

chmod 600 "$KEY_FILE"
chmod 644 "$CERT_FILE"

echo "Generated self-signed TLS certificate for the dedicated server:"
echo "  Certificate : ${CERT_FILE}"
echo "  Private Key : ${KEY_FILE}"
echo "  Common Name : ${COMMON_NAME}"
echo "  DNS SANs    : ${DNS_NAMES[*]}"
echo "  IP SANs     : ${IP_ADDRESSES[*]}"
echo "  Valid For   : ${DAYS} days"
echo ""
echo "Note: Keep key.key private and never commit certs/ to version control."
echo "      Web browser clients connecting over wss:// must accept or trust cert.crt."
