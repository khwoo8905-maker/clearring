#!/usr/bin/env bash
set -euo pipefail

# ClearRing — Idempotent onyx-1 Deployment & Live Demo Seeding Script
#
# Usage:
#   NAMESPACE=g1youraddress KEY_NAME=mykey ./scripts/deploy_onyx.sh
#
# Optional overrides:
#   CHAIN_ID       (default: onyx-1)
#   REMOTE         (default: https://rpc.onyx.testnets.gno.land:443)
#   GNOWEB_BASE    (default: https://onyx.testnets.gno.land)
#   GAS_FEE        (default: 1000000ugnot)
#   GAS_WANTED     (default: 10000000)
#   MAX_DEPOSIT    (default: 5000000ugnot)
#   SEED_DEMO      (default: 1; set 0 to deploy packages only)
#   KEY_A..KEY_D   (distinct gnokey names for 4-node cycle seeding; if omitted,
#                   package deploy still completes and seeding runs only if 4 distinct keys exist)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAMESPACE="${NAMESPACE:?Set NAMESPACE to your onyx-1 user namespace or g1... address}"
KEY_NAME="${KEY_NAME:?Set KEY_NAME to your local gnokey key name}"
CHAIN_ID="${CHAIN_ID:-onyx-1}"
REMOTE="${REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
GNOWEB_BASE="${GNOWEB_BASE:-https://onyx.testnets.gno.land}"
GAS_FEE="${GAS_FEE:-1000000ugnot}"
GAS_WANTED="${GAS_WANTED:-10000000}"
MAX_DEPOSIT="${MAX_DEPOSIT:-5000000ugnot}"
SEED_DEMO="${SEED_DEMO:-1}"
KEY_A="${KEY_A:-$KEY_NAME}"
KEY_B="${KEY_B:-}"
KEY_C="${KEY_C:-}"
KEY_D="${KEY_D:-}"
GNOKEY_BIN="${GNOKEY_BIN:-gnokey}"
GNOKEY_HOME="${GNOKEY_HOME:-}"
EMPTY_PASS="${EMPTY_PASS:-0}"

GNOKEY_BASE_FLAGS=()
if [[ -n "$GNOKEY_HOME" ]]; then
  GNOKEY_BASE_FLAGS+=(-home "$GNOKEY_HOME")
fi

command -v "$GNOKEY_BIN" >/dev/null 2>&1 || [[ -x "$GNOKEY_BIN" ]] || { echo "ERROR: gnokey not found" >&2; exit 1; }

resolve_addr() {
  local key="$1"
  if [[ -z "$key" ]]; then
    return 0
  fi
  "$GNOKEY_BIN" "${GNOKEY_BASE_FLAGS[@]}" list | awk -v k="$key" '$2 == k || $1 == k { for (i=1;i<=NF;i++) if ($i ~ /^g1[0-9a-z]{38}$/) { print $i; exit } }'
}

DEPLOYER_ADDR="${DEPLOYER_ADDR:-$(resolve_addr "$KEY_NAME")}"
if [[ -z "$DEPLOYER_ADDR" ]]; then
  echo "ERROR: Could not resolve address for KEY_NAME=$KEY_NAME (set DEPLOYER_ADDR explicitly if needed)" >&2
  exit 1
fi

echo "==> ClearRing deploy target"
echo "    Chain:      $CHAIN_ID"
echo "    Remote RPC: $REMOTE"
echo "    Namespace:  $NAMESPACE"
echo "    Deployer:   $DEPLOYER_ADDR ($KEY_NAME)"

# Stage a temporary parameterized copy so source files remain clean with 'clearring' placeholder namespace.
STAGE_DIR="$(mktemp -d)"
cleanup() { rm -rf "$STAGE_DIR"; }
trap cleanup EXIT

cp -R "$ROOT_DIR/p" "$STAGE_DIR/p"
cp -R "$ROOT_DIR/r" "$STAGE_DIR/r"

if [[ "$NAMESPACE" != "clearring" ]]; then
  find "$STAGE_DIR" -type f \( -name "*.gno" -o -name "gnomod.toml" \) -print0 | while IFS= read -r -d '' f; do
    sed -i.bak \
      -e "s|gno\.land/p/clearring/|gno.land/p/${NAMESPACE}/|g" \
      -e "s|gno\.land/r/clearring/|gno.land/r/${NAMESPACE}/|g" \
      -e "s|/r/clearring/clearring|/r/${NAMESPACE}/clearring|g" \
      "$f"
    rm -f "${f}.bak"
  done
fi

wait_live() {
  local pkg_path="$1"
  for _ in $(seq 1 30); do
    local meta
    meta=$("$GNOKEY_BIN" "${GNOKEY_BASE_FLAGS[@]}" query -remote "$REMOTE" "vm/qpkgmeta_json" -data "$pkg_path" 2>/dev/null || true)
    if echo "$meta" | grep -q '"status":"live"'; then
      echo "    [live] $pkg_path enabled on $CHAIN_ID"
      return 0
    fi
    sleep 2
  done
  echo "    [warn] $pkg_path still not live after 60s"
  return 1
}

deploy_pkg() {
  local local_dir="$1"
  local pkg_path="$2"
  echo ""
  echo "==> Deploying $pkg_path ..."
  local meta
  meta=$("$GNOKEY_BIN" "${GNOKEY_BASE_FLAGS[@]}" query -remote "$REMOTE" "vm/qpkgmeta_json" -data "$pkg_path" 2>/dev/null || true)
  if echo "$meta" | grep -q '"status":"live"'; then
    echo "    [skip] $pkg_path already live on $CHAIN_ID"
    return 0
  fi
  if echo "$meta" | grep -q '"status":"inert"'; then
    echo "    [wait] $pkg_path already submitted (inert), waiting for approver..."
    wait_live "$pkg_path"
    return $?
  fi
  local cmd=(
    "$GNOKEY_BIN" "${GNOKEY_BASE_FLAGS[@]}" maketx addpkg
    -pkgdir "$local_dir"
    -pkgpath "$pkg_path"
    -gas-fee "$GAS_FEE"
    -gas-wanted "$GAS_WANTED"
    -max-deposit "$MAX_DEPOSIT"
    -broadcast
    -chainid "$CHAIN_ID"
    -remote "$REMOTE"
  )
  if [[ "$EMPTY_PASS" == "1" ]]; then
    cmd+=(-insecure-password-stdin "$KEY_NAME")
    printf "\n" | "${cmd[@]}"
  else
    cmd+=("$KEY_NAME")
    "${cmd[@]}"
  fi
  wait_live "$pkg_path"
}

# Deploy in strict topological dependency order.
deploy_pkg "$STAGE_DIR/p/ringnet"        "gno.land/p/${NAMESPACE}/ringnet"
deploy_pkg "$STAGE_DIR/p/ringsvg"        "gno.land/p/${NAMESPACE}/ringsvg"
deploy_pkg "$STAGE_DIR/r/clearring"      "gno.land/r/${NAMESPACE}/clearring"
deploy_pkg "$STAGE_DIR/r/clearring_coop" "gno.land/r/${NAMESPACE}/clearring_coop"

CR_PKG="gno.land/r/${NAMESPACE}/clearring"
COOP_PKG="gno.land/r/${NAMESPACE}/clearring_coop"

call_tx() {
  local signer="$1"
  local pkg="$2"
  local fn="$3"
  local send_amt="$4"
  shift 4
  local cmd=(
    "$GNOKEY_BIN" "${GNOKEY_BASE_FLAGS[@]}" maketx call
    -pkgpath "$pkg"
    -func "$fn"
    -gas-fee "$GAS_FEE"
    -gas-wanted "$GAS_WANTED"
    -broadcast
    -chainid "$CHAIN_ID"
    -remote "$REMOTE"
  )
  if [[ -n "$send_amt" ]]; then
    cmd+=(-send "$send_amt")
  fi
  for arg in "$@"; do
    cmd+=(-args "$arg")
  done
  if [[ "$EMPTY_PASS" == "1" ]]; then
    cmd+=(-insecure-password-stdin "$signer")
    printf "\n" | "${cmd[@]}"
  else
    cmd+=("$signer")
    "${cmd[@]}"
  fi
}

if [[ "$SEED_DEMO" == "1" ]]; then
  ADDR_A="$(resolve_addr "$KEY_A")"
  ADDR_B="$(resolve_addr "$KEY_B")"
  ADDR_C="$(resolve_addr "$KEY_C")"
  ADDR_D="$(resolve_addr "$KEY_D")"

  if [[ -n "$ADDR_A" && -n "$ADDR_B" && -n "$ADDR_C" && -n "$ADDR_D" ]]; then
    echo ""
    echo "==> Seeding flagship 4-node multilateral clearing cycle on $CHAIN_ID ..."
    echo "  [1/11] CreateRing('Builder Guild Q4 Clearing Ring')"
    call_tx "$KEY_A" "$CR_PKG" "CreateRing" "" "Builder Guild Q4 Clearing Ring"

    echo "  [2/11] RegisterMemberLabel (Auditor, Indexer, Designer, Infra)"
    call_tx "$KEY_A" "$CR_PKG" "RegisterMemberLabel" "" "1" "Auditor"
    call_tx "$KEY_B" "$CR_PKG" "RegisterMemberLabel" "" "1" "Indexer"
    call_tx "$KEY_C" "$CR_PKG" "RegisterMemberLabel" "" "1" "Designer"
    call_tx "$KEY_D" "$CR_PKG" "RegisterMemberLabel" "" "1" "Infra"

    echo "  [3/11] Auditor -> Indexer (4,000,000 ugnot)"
    call_tx "$KEY_A" "$CR_PKG" "AcknowledgeDebt" "" "1" "$ADDR_B" "4000000" "Indexer API hosting"

    echo "  [4/11] Indexer -> Designer (3,000,000 ugnot)"
    call_tx "$KEY_B" "$CR_PKG" "AcknowledgeDebt" "" "1" "$ADDR_C" "3000000" "Console UX & graphics"

    echo "  [5/11] Designer -> Infra (3,500,000 ugnot)"
    call_tx "$KEY_C" "$CR_PKG" "AcknowledgeDebt" "" "1" "$ADDR_D" "3500000" "Validator & RPC ops"

    echo "  [6/11] Infra -> Auditor (5,000,000 ugnot)"
    call_tx "$KEY_D" "$CR_PKG" "AcknowledgeDebt" "" "1" "$ADDR_A" "5000000" "Interrealm security audit"

    echo "  [7/11] Permissionless ClearCycles(1) -> cancels 12.00 GNOT with 0 ugnot cash!"
    call_tx "$KEY_A" "$CR_PKG" "ClearCycles" "" "1"

    echo "  [8/11] Partial/Full Residual Settlement: Designer settles 500,000 ugnot to Infra"
    call_tx "$KEY_C" "$CR_PKG" "SettleObligation" "500000ugnot" "3"

    echo "  [9/14] Cross-realm demo: SetupCoopRing('Guild Settlement Coop')"
    call_tx "$KEY_A" "$COOP_PKG" "SetupCoopRing" "" "Guild Settlement Coop"

    echo "  [10/14] Cross-realm guild payable: Coop -> Indexer (1,000,000 ugnot)"
    call_tx "$KEY_A" "$COOP_PKG" "RecordGuildPayable" "" "$ADDR_B" "1000000" "Coop indexing milestone"

    COOP_ADDR=$("$GNOKEY_BIN" "${GNOKEY_BASE_FLAGS[@]}" query -remote "$REMOTE" "vm/qeval" -data "${CR_PKG}.GetObligation(5)" 2>/dev/null | grep -oE 'g1[0-9a-z]{38}' | head -n 1 || true)
    echo "    Resolved Coop realm address: ${COOP_ADDR:-unknown}"
    if [[ -n "$COOP_ADDR" ]]; then
      echo "  [11/14] Label Indexer & Designer in Ring #2"
      call_tx "$KEY_B" "$CR_PKG" "RegisterMemberLabel" "" "2" "Indexer"
      call_tx "$KEY_C" "$CR_PKG" "RegisterMemberLabel" "" "2" "Designer"

      echo "  [12/14] Close cross-realm triangle: Indexer -> Designer (1,000,000 ugnot)"
      call_tx "$KEY_B" "$CR_PKG" "AcknowledgeDebt" "" "2" "$ADDR_C" "1000000" "Coop design sprint"

      echo "  [13/14] Close cross-realm triangle: Designer -> Guild Coop (1,000,000 ugnot)"
      call_tx "$KEY_C" "$CR_PKG" "AcknowledgeDebt" "" "2" "$COOP_ADDR" "1000000" "Coop shared infrastructure dues"
    fi

    echo "  [14/14] RunCoopClearing() -> cancels 3.00 GNOT (100%) cross-realm with 0 ugnot cash!"
    call_tx "$KEY_A" "$COOP_PKG" "RunCoopClearing" ""
  else
    echo ""
    echo "==> Skipping 4-node cycle seed (provide KEY_A, KEY_B, KEY_C, KEY_D for full multi-party demo)."
  fi
fi

echo ""
echo "=================================================================="
echo " ClearRing Deployment Complete on $CHAIN_ID"
echo "=================================================================="
echo " ClearRing Console: ${GNOWEB_BASE}/r/${NAMESPACE}/clearring"
echo " Ring #1 Graph:     ${GNOWEB_BASE}/r/${NAMESPACE}/clearring:ring/1"
echo " Obligation #1:     ${GNOWEB_BASE}/r/${NAMESPACE}/clearring:obligation/1"
echo " Coop Demo Realm:   ${GNOWEB_BASE}/r/${NAMESPACE}/clearring_coop"
echo "=================================================================="
