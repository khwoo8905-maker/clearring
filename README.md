# ClearRing

**On-Chain Multilateral Obligation & Invoice Clearinghouse on Gno.land — Zero-Liquidity Circular Debt Cancellation with Mathematical Net-Position Conservation Proofs & Live Inline SVG Clearing Graphs.**

---

## Why ClearRing Exists

DAOs, builder guilds, service collectives, and supply chains accumulate circular payables:

- **Auditor** owes **Indexer** `4.00 GNOT` (API hosting)
- **Indexer** owes **Designer** `3.00 GNOT` (brand & UI)
- **Designer** owes **Infra** `3.50 GNOT` (RPC & validator ops)
- **Infra** owes **Auditor** `5.00 GNOT` (security audit)

Settling `15.50 GNOT` of gross invoices bilaterally requires **`15.50 GNOT` of cash liquidity** — and stalls the moment any single participant waits on receivables before paying payables.

Inspired by **WIR Bank** (Switzerland), **Sardex** (Sardinia), and **CLS** continuous linked settlement, **ClearRing** brings deterministic multilateral cycle netting natively on-chain:

1. **Zero-Liquidity Atomic Cycle Cancellation**: Extracts every elementary directed cycle on-chain and subtracts its minimum bottleneck (`3.00 GNOT × 4 edges = 12.00 GNOT` eliminated with **`0 ugnot` cash — `77.4%` liquidity saved**).
2. **Mathematical Conservation Enforcement**: Verifies `net_after[v] == net_before[v]` for **every participant `v` to the exact `ugnot`** after every clearing round — aborting the transaction if drift were ever non-zero.
3. **Unforgeable Debt Security Model**: Nobody can forge someone else's debt. Either the debtor directly signs `AcknowledgeDebt`, an external realm binds its own treasury via `RegisterCrossRealmDebt(cross(cur), ...)`, or a creditor proposes a `pending_debtor` invoice that activates **only** when the exact debtor calls `AcceptInvoice`.
4. **Native Residual Settlement with Zero Trapped Funds**: Remaining non-cyclic obligations settle cleanly in `ugnot` via `SettleObligation` (full or partial), forwarding exact payment to the creditor and immediately refunding any overpayment back to the debtor.
5. **Zero-Backend `gnoweb` Live Topology Console**: Renders circular directed clearing graphs (pure integer-trigonometry SVG with curved non-overlapping bidirectional arrows, glowing emerald dashed cleared-cycle arcs, and net-balance vertex badges), radial Liquidity-Saved gauges, and Conservation Proof audit strips directly inside `gnoweb`.

---

## Architecture

```mermaid
flowchart TD
    A["Debtor EOA<br/>AcknowledgeDebt / AcceptInvoice"] --> R["r/clearring<br/>Stateful Multilateral Clearinghouse<br/>(AVL-Indexed Ledger + 4-Route gnoweb Console)"]
    COOP["r/clearring_coop<br/>(Any External DAO / Guild Realm)"] -->|"RegisterCrossRealmDebt(cross(cur))<br/>ClearCycles(cross(cur))"| R
    K["Permissionless Keeper / Member"] -->|"ClearCycles(ringID)"| R
    R -->|"Deterministic BFS Cycle Extraction<br/>O(V*(V+E)) Polynomial Runtime"| NET["p/ringnet (Pure /p/)<br/>ClearAllCycles + VerifyConservation"]
    NET -->|"Exact Proof: net_after[v] == net_before[v]<br/>MaxNetDrift == 0 ugnot"| R
    R -->|"Pure Integer-Trig SVG<br/>Base64 Data URIs"| SVG["p/ringsvg (Pure /p/)<br/>RenderClearingGraph + Gauge + AuditStrip"]
    R -->|"Residual ugnot Escrow Forward<br/>+ Instant Overpayment Refund"| BANK["chain/banker<br/>Direct EOA MsgCall Settlement"]
```

### Package Layout

| Package | Kind | Purpose |
| --- | --- | --- |
| [`p/ringnet/`](p/ringnet/) | Pure (`/p/`) | Zero-state deterministic cycle-clearing engine (`FindNextCycle`, `ClearAllCycles`, `NetPositions`, `VerifyConservation`, `MaxNetDrift`, `ComputeStats`). Pure 64-bit integer arithmetic, overflow-checked, polynomial worst-case runtime per round. |
| [`p/ringsvg/`](p/ringsvg/) | Pure (`/p/`) | Zero-state `gnoweb` CSP-compliant inline SVG renderer (`data:image/svg+xml;base64,...`) powered by a quarter-wave integer sine/cosine lookup table and integer square root (zero floats): `RenderClearingGraph`, `RenderLiquidityGauge`, `RenderAuditStrip`. |
| [`r/clearring/`](r/clearring/) | Realm (`/r/`) | Core stateful clearinghouse (`*avl.Tree` storage, unforgeable debtor binding, permissionless atomic `ClearCycles`, native `ugnot` `SettleObligation` with overpayment refund, cross-realm `RegisterCrossRealmDebt`, and 4-route `gnoweb` v1.6+ console). |
| [`r/clearring_coop/`](r/clearring_coop/) | Realm (`/r/`) | Composable Builder Guild Settlement Cooperative demonstrating cross-realm treasury payable registration (`RegisterCrossRealmDebt(cross(cur), ...)`) and zero-liquidity cooperative cycle clearing. |

---

## Mathematical Conservation Proof

Let $G = (V, E)$ be the directed multigraph of active obligations where each edge $e = (u \to v, w_e)$ means debtor $u$ owes creditor $v$ an integer amount $w_e > 0$ in `ugnot`.

Define each participant's net position as:

$$\text{net}(x) = \sum_{e=(u \to x)} w_e - \sum_{e=(x \to v)} w_e$$

**Theorem (Elementary Cycle Conservation).** Let $C = (v_0 \to v_1 \to \dots \to v_{k-1} \to v_0)$ be any elementary directed cycle with bottleneck $b = \min_{e \in C} w_e > 0$. Subtracting $b$ from every edge $e \in C$ leaves $\text{net}(x)$ strictly invariant for every $x \in V$:

- For every vertex $x \notin C$, neither incoming nor outgoing edges change, so $\Delta \text{net}(x) = 0$.
- For every vertex $v_i \in C$, exactly one incoming edge $(v_{i-1} \to v_i)$ decreases by $b$ (changing receivables by $-b$) and exactly one outgoing edge $(v_i \to v_{i+1})$ decreases by $b$ (changing payables by $-b$), so:

$$\Delta \text{net}(v_i) = (-b) - (-b) = 0$$

- Total gross debt eliminated with **`0 ugnot`** cash is $k \cdot b$, while total system net sum $\sum_{x \in V} \text{net}(x) = 0$ remains invariant.

**Algorithmic Guarantee (`p/ringnet.FindNextCycle`).** Every elementary directed cycle has a unique lexicographically smallest vertex $s$. Running BFS from $s$ over vertices $\{v \in V \mid v \ge s\}$ finds a shortest directed closed walk through $s$ in strictly $O(V + E)$ time. By minimality, a shortest closed walk cannot repeat any internal vertex and is therefore **guaranteed to be an elementary cycle**, eliminating exponential DFS blowups on adversarial graphs while selecting shorter cycles (2-cycles, then 3-cycles, then 4-cycles) and larger bottlenecks deterministically.

---

## Cross-Realm Composition (2 Calls)

Any DAO treasury, cooperative, or supply-chain realm on Gno.land can join a ClearRing network in two crossing calls:

```go
import "gno.land/r/clearring/clearring"

// 1. Bind this realm's address as debtor owing creditor (unforgeable via cur.Previous().Address()):
obID := clearring.RegisterCrossRealmDebt(cross(cur), ringID, creditor, amount, memo)

// 2. Permissionlessly cancel every closed debt loop in the ring with 0 ugnot cash:
cycles, grossCleared := clearring.ClearCycles(cross(cur), ringID)
```

---

## Interrealm v2 & Security Compliance

ClearRing is designed against Gno.land's `onyx-1` Interrealm v2 security model:

- **Unforgeable Debt Creation (Class 2 Defense)**: Zero caller-supplied `debtor` identity forgery. `AcknowledgeDebt` derives debtor exclusively from `cur.Previous().Address()`; `ProposeInvoice` enters `pending_debtor` until `cur.Previous().Address() == ob.debtor` executes `AcceptInvoice`; `RegisterCrossRealmDebt` enforces `cur.Previous().IsCode()` and binds the calling realm's own package address.
- **Payment-Guard Trichotomy**: `SettleObligation` enforces `cur.Previous().IsUserCall()` (rejecting ephemeral `MsgRun` wrappers), validates strictly single-denom positive `ugnot` in `unsafe.OriginSend()`, applies Checks-Effects-Interactions before `banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(...)`, and immediately forwards payment + refunds overpayment so **zero coins can ever lock in the realm**.
- **Safety Hypothesis (A/B/C)**: All persistent state structs (`ClearingRing`, `Obligation`, `ClearingEvent`, `CoopPayable`) are realm-declared with unexported fields stored in unexported `*avl.Tree` variables; all read getters return immutable value copies (`*Snapshot`) with zero leaked interior pointers and zero caller-supplied callbacks/interfaces.
- **Overflow-Safe Integer Determinism**: Strictly `int64`/`uint64` arithmetic everywhere (checked addition/multiplication, overflow-safe basis points, quarter-wave integer trig table + integer Newton square root); zero floats, zero bare Go maps in persistent state or `Render()` ordering.
- **`gnoweb` XSS & CSP Defense**: Every user-controlled text field passes through `gno.land/p/nt/markdown/sanitize/v0` plus literal `$` escaping (`\$`) and `ringsvg.XMLEscape`; zero raw HTML, zero hidden form inputs (transparent `readonly="true"` IDs), 100% inline `data:image/svg+xml;base64,...` visuals.

---

## Quickstart & Local Verification

### Run All Unit, Stress & Cross-Realm Integration Tests

```bash
# Pure cycle-clearing engine (10 unit + 10-node stress conservation tests)
gno test -v ./p/ringnet

# Pure integer-trig SVG topology, gauge, audit strip & XML-escaping tests
gno test -v ./p/ringsvg

# Stateful clearinghouse realm (debtor auth, 4-node 0-cash cycle, figure-8 netting,
# overpayment refund, keeper clearing, cross-realm binding, 4-route Render XSS)
gno test -v ./r/clearring

# Composable cross-realm cooperative integration (clearring_coop -> clearring)
gno test -v ./r/clearring_coop
```

### Deploy & Seed on `onyx-1`

```bash
chmod +x scripts/deploy_onyx.sh
NAMESPACE=<your_namespace_or_g1_addr> \
KEY_NAME=<your_gnokey_name> \
KEY_A=<key1> KEY_B=<key2> KEY_C=<key3> KEY_D=<key4> \
./scripts/deploy_onyx.sh
```

The script stages a temporary copy with placeholder namespace `clearring` rewritten to `$NAMESPACE` (preserving package names cleanly), deploys `p/ringnet -> p/ringsvg -> r/clearring -> r/clearring_coop` in topological order while polling `vm/qpkgmeta_json` for `onyx-1` `inert -> live` activation, and seeds the flagship 4-node zero-cash clearing demo plus the cross-realm cooperative demo.

---

## Live `onyx-1` Deployment Links & Verified On-Chain Proofs

All four packages are deployed, verified `"status": "live"` on **`onyx-1`**, and seeded with two live multilateral clearing rings totaling **`18.50 GNOT`** gross obligations — **`15.00 GNOT` (`81.1%`) cancelled atomically with `0 ugnot` cash** and **`0 ugnot` net drift**:

- **ClearRing Console (`Render("")`)**: https://onyx.testnets.gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring
- **Ring #1 — Flagship 4-Node Guild Clearing Graph (`12.00 GNOT` 0-cash cleared + `0.50 GNOT` residual settled)**: https://onyx.testnets.gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring:ring/1
- **Ring #2 — Cross-Realm Coop 3-Node Triangle (`3.00 GNOT` = `100%` 0-cash cleared)**: https://onyx.testnets.gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring:ring/2
- **Obligation #1 Forensic Receipt (`:obligation/1`)**: https://onyx.testnets.gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring:obligation/1
- **Composable Guild Coop Realm (`r/clearring_coop`)**: https://onyx.testnets.gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring_coop
- **Demo Video (1080p HD, 2:58)**: https://youtu.be/Yp4-hrtdzIQ
- **DoraHacks Gnome Tavern BUIDL**: https://dorahacks.io/build/52500

| Package / Live On-Chain Proof | Block | Status | TX Hash |
| --- | ---: | --- | --- |
| `gno.land/p/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/ringnet` | `1501503` | `live` | `BwiBSQytioKufE0RsJTGRBOVF5FTOuyasjBI3Iw7aCY=` |
| `gno.land/p/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/ringsvg` | `1501512` | `live` | `Be5UBTU1sUVI/RHNB9ztEQmNCJrCkuQFN5qLiMJ9hFM=` |
| `gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring` | `1501529` | `live` | `rzRLJdHofeOfNlCG7f95jZxdQc3+kepcskRxWxhqkwo=` |
| `gno.land/r/g16wh83std72ctxjw5srhkl5dvzle9hvn73v5tar/clearring_coop` | `1501541` | `live` | `QDq4yS7yQ2vTuDenCu5yix6QMI7HyB2ewWbCNlgWHXQ=` |
| Ring #1 `CreateRing` (`Builder Guild Q4 Clearing Ring`) | `1501553` | `ok` | `buAZLwtteyh/HnUmjZzsYgJjGVz1rNkBbPabrTjkFTY=` |
| Ring #1 `ClearCycles(1)` — **`12.00 GNOT` cancelled with `0 cash`, `conserved=true`** | `1501562` | `ok` | `5aH47jvaQe+FqH8pjpbSlklIl2d3hdZgX7BRQAARKl0=` |
| Ring #1 `SettleObligation(3)` — `0.50 GNOT` residual Designer → Infra | `1501563` | `ok` | `RTZUQxeBmqypTNa5Hu2+WROBy+1fqh8EAx3EP9CKRSo=` |
| Ring #2 `SetupCoopRing` (`Guild Settlement Coop`, cross-realm) | `1501564` | `ok` | `jzkxCmwp4fPYP2LvtlhwDX31pG6y6fPF4AIn1g+xZWw=` |
| Ring #2 `RecordGuildPayable` (`RegisterCrossRealmDebt` `Coop → Indexer`) | `1501576` | `ok` | `K+NfG4fjLVT5BhuitYTwMN8WfOLJe7eXiPzEGKeehFQ=` |
| Ring #2 `RunCoopClearing()` — **`3.00 GNOT` (`100%`) cross-realm cleared with `0 cash`** | `1501591` | `ok` | `o712xQyBOqdw2Md5ru++8KM5Ue2AlYmEGHhTx6biL4I=` |

---

## License

MIT — see [LICENSE](LICENSE).
