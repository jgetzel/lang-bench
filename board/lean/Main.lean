/-! board: a fixed-board game search. Tic-tac-toe on a `Vector Cell 9`, full minimax (no pruning, no memo) from each of the
nine openings of X, N rounds (round r opens at cell r % 9). Natural functional Lean: the board is a value, a move is `set`, the
search folds over the cells with `Fin.foldl`. Output: the sum of the scores and the number of positions visited. -/
inductive Cell where
  | e | x | o
  deriving BEq, Inhabited

abbrev Board := Vector Cell 9

def other : Cell → Cell
  | .x => .o
  | _ => .x

def wins (b : Board) (c : Cell) : Bool :=
  (b[0] == c && b[1] == c && b[2] == c) || (b[3] == c && b[4] == c && b[5] == c) ||
  (b[6] == c && b[7] == c && b[8] == c) || (b[0] == c && b[3] == c && b[6] == c) ||
  (b[1] == c && b[4] == c && b[7] == c) || (b[2] == c && b[5] == c && b[8] == c) ||
  (b[0] == c && b[4] == c && b[8] == c) || (b[2] == c && b[4] == c && b[6] == c)

/-- The minimax value for X (1 win, 0 draw, -1 loss) of `b` with `turn` to move and `free` empty cells, and the number of
positions visited. -/
def search (b : Board) (turn : Cell) : (free : Nat) → Int × Nat
  | 0 => (0, 1)
  | free + 1 =>
    if wins b .x then (1, 1)
    else if wins b .o then (-1, 1)
    else
      let init : Int × Nat := (if turn == .x then -2 else 2, 1)
      Fin.foldl 9 (fun (best, n) i =>
        if b[i] == .e then
          let (s, m) := search (b.set i turn) (other turn) free
          (if turn == .x then max best s else min best s, n + m)
        else (best, n)) init

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 9
  let empty : Board := Vector.replicate 9 .e
  let mut score : Int := 0
  let mut visited := 0
  for r in [0:n] do
    let (s, m) := search (empty.set! (r % 9) .x) .o 8
    score := score + s
    visited := visited + m
  IO.println s!"{score} {visited}"
