import CommJson.Parser
import CommJson.Printer
/-! Lean.Data.Json (vendored as CommJson): parse a generated document of n records, print compact and pretty, walk the tree.
Output: `records nodes ints strlen hash`; the same fields are printed by rust/src/bin/json.rs (serde_json). -/
open Lean

def lcg (x : UInt64) : UInt64 := x * 6364136223846793005 + 1442695040888963407
def fnv (s : String) (h : UInt64) : UInt64 := s.foldl (fun h c => (h ^^^ c.toNat.toUInt64) * 1099511628211) h

def words : Array String := #["alpha", "beta", "gamma", "delta", "eps\\\"ilon", "zeta\\n", "eta", "theta", "iota", "kappa"]

/-- Record i as JSON text; keys are not in sorted order. -/
def record (i : Nat) (r : UInt64) : String × UInt64 :=
  let r1 := lcg r; let r2 := lcg r1; let r3 := lcg r2; let r4 := lcg r3
  let w (r : UInt64) := words[(r >>> 33).toNat % words.size]!
  let s := "{\"name\":\"" ++ w r1 ++ "_" ++ toString i ++ "\",\"id\":" ++ toString i ++ ",\"score\":" ++ toString ((r2 >>> 20).toNat % 100000)
    ++ ",\"neg\":-" ++ toString ((r3 >>> 40).toNat % 1000 + 1) ++ ",\"active\":" ++ (if r3 % 2 == 0 then "true" else "false")
    ++ ",\"tags\":[\"" ++ w r2 ++ "\",\"" ++ w r3 ++ "\",\"" ++ w r4 ++ "\"],\"addr\":{\"zip\":\"" ++ toString ((r4 >>> 30).toNat % 90000 + 10000)
    ++ "\",\"city\":\"" ++ w r4 ++ "\",\"geo\":[" ++ toString ((r1 >>> 50).toNat) ++ "," ++ toString ((r2 >>> 50).toNat) ++ "]},\"note\":"
    ++ (if r4 % 3 == 0 then "null" else "\"" ++ w r1 ++ " \\u00e9\\t" ++ w r2 ++ "\"") ++ "}"
  (s, r4)

/-- (nodes, sum of ints, total string length) -/
partial def walk : Json → Nat × Int × Nat → Nat × Int × Nat
  | .null, (n, s, l) => (n + 1, s, l)
  | .bool _, (n, s, l) => (n + 1, s, l)
  | .num x, (n, s, l) => (n + 1, s + x.mantissa, l)
  | .str t, (n, s, l) => (n + 1, s, l + t.utf8ByteSize)
  | .arr xs, a => xs.foldl (fun a x => walk x a) (a.1 + 1, a.2.1, a.2.2)
  | .obj kvs, a => kvs.foldl (fun a k v => let (n, s, l) := walk v a; (n, s, l + k.utf8ByteSize)) (a.1 + 1, a.2.1, a.2.2)

def main (args : List String) : IO UInt32 := do
  let n := (args.head? >>= String.toNat?).getD 2000
  let mut r : UInt64 := 42
  let mut text := "["
  for i in [0:n] do
    let (s, r') := record i r
    r := r'
    text := text ++ (if i == 0 then "" else ",") ++ s
  text := text ++ "]"
  match Json.parse text with
  | .error e => IO.eprintln s!"parse error: {e}"; return 1
  | .ok j =>
    let flat := j.compress
    let pp := j.pretty
    let (nodes, ints, strlen) := walk j (0, 0, 0)
    let ok := (Json.parse pp).toOption.map (·.compress == flat) == some true
    IO.eprintln s!"pretty-bytes={pp.utf8ByteSize} roundtrip={ok}"
    IO.println s!"records={n} nodes={nodes} ints={ints} strlen={strlen} compact={flat.utf8ByteSize} hash={fnv flat 14695981039346656037}"
    return if ok then 0 else 1
