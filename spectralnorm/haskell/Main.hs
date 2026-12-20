-- spectral-norm. Same work as the Benchmarks Game's plain C program spectralnorm.gcc-8 (../c/main.c), on immutable unboxed arrays.
-- The Game's single-threaded Haskell entry (spectralnorm.ghc-2) uses unsafeAccumArray; this one has no unsafe call.
import Data.Array.Unboxed
import Data.List (foldl')
import System.Environment
import Text.Printf

type V = UArray Int Double

evalA :: Int -> Int -> Double
evalA i j = 1.0 / fromIntegral ((i + j) * (i + j + 1) `div` 2 + i + 1)

timesA, timesAt, timesAtA :: Int -> V -> V
timesA n u = listArray (0, n - 1) [foldl' (\s j -> s + evalA i j * (u ! j)) 0 [0 .. n - 1] | i <- [0 .. n - 1]]
timesAt n u = listArray (0, n - 1) [foldl' (\s j -> s + evalA j i * (u ! j)) 0 [0 .. n - 1] | i <- [0 .. n - 1]]
timesAtA n = timesAt n . timesA n

main :: IO ()
main = do
  n <- (\as -> if null as then 100 else read (head as)) <$> getArgs
  let go :: Int -> V -> V -> (V, V)
      go 0 u v = (u, v)
      go k u _ = let v' = timesAtA n u in go (k - 1) (timesAtA n v') v'
      (u, v) = go 10 (listArray (0, n - 1) (replicate n 1)) (listArray (0, n - 1) [])
      vBv = foldl' (\s i -> s + u ! i * v ! i) 0 [0 .. n - 1]
      vv = foldl' (\s i -> s + v ! i * v ! i) 0 [0 .. n - 1]
  printf "%.9f\n" (sqrt (vBv / vv) :: Double)
