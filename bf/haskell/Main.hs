-- Brainfuck interpreter: parse the program file into a tree of operations, run it on a growing tape of ints, print the
-- checksum of what it printed. The design of kostya/benchmarks brainfuck/bf-marray.hs (the mutable-array one, quiet mode),
-- without its start/stop notification over a socket and its self-test; safe array reads and writes.
{-# LANGUAGE BangPatterns #-}
import Data.Array.IO
import Data.Bits
import System.Environment

data Op = Inc !Int | Move !Int | Print | Loop [Op]

parse :: String -> ([Op], String)
parse [] = ([], [])
parse (c : cs) = case c of
  '+' -> push (Inc 1)
  '-' -> push (Inc (-1))
  '>' -> push (Move 1)
  '<' -> push (Move (-1))
  '.' -> push Print
  '[' -> let (body, rest) = parse cs
             (ops, rest') = parse rest
         in (Loop body : ops, rest')
  ']' -> ([], cs)
  _ -> parse cs
  where push op = let (ops, rest) = parse cs in (op : ops, rest)

type Tape = IOUArray Int Int
data Machine = Machine !Tape !Int !Int !Int -- tape, position, sum1, sum2

eval :: [Op] -> Machine -> IO Machine
eval [] m = return m
eval (op : ops) m@(Machine tape pos s1 s2) = case op of
  Inc n -> do
    v <- readArray tape pos
    writeArray tape pos (v + n)
    eval ops m
  Move n -> do
    let pos' = pos + n
    (_, hi) <- getBounds tape
    if pos' <= hi
      then eval ops (Machine tape pos' s1 s2)
      else do
        old <- getElems tape
        tape' <- newListArray (0, 2 * hi + 1) (old ++ replicate (hi + 1) 0)
        eval ops (Machine tape' pos' s1 s2)
  Print -> do
    v <- readArray tape pos
    let s1' = (s1 + v) `mod` 255
    eval ops (Machine tape pos s1' ((s2 + s1') `mod` 255))
  Loop body -> do
    v <- readArray tape pos
    if v == 0 then eval ops m else eval body m >>= eval (op : ops)

main :: IO ()
main = do
  [path] <- getArgs
  code <- readFile path
  tape <- newArray (0, 0) 0
  Machine _ _ s1 s2 <- eval (fst (parse code)) (Machine tape 0 0 0)
  putStrLn ("Output checksum: " ++ show ((s2 `shiftL` 8) .|. s1))
