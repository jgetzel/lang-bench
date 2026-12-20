-- mandelbrot. Same work as the Benchmarks Game's plain C program mandelbrot.gcc-8 (../c/main.c). The Game's plain Haskell entry
-- (mandelbrot.ghc) iterates a lazy list of complex numbers per point and needs the vector package; this one is the C loop.
{-# LANGUAGE BangPatterns #-}
import Data.Bits
import qualified Data.ByteString.Builder as B
import Data.Word
import System.Environment
import System.IO

inSet :: Double -> Double -> Bool
inSet cr ci = go 0 0 0 0 (0 :: Int)
  where
    go !zr !zi !tr !ti !i
      | i < 50 && tr + ti <= 4 = let zi' = 2 * zr * zi + ci
                                     zr' = tr - ti + cr
                                 in go zr' zi' (zr' * zr') (zi' * zi') (i + 1)
      | otherwise = tr + ti <= 4

row :: Int -> Int -> B.Builder
row w y = go 0 0 0
  where
    ci = 2 * fromIntegral y / fromIntegral w - 1
    go :: Int -> Int -> Word8 -> B.Builder
    go !x !bits !acc
      | x == w = if bits == 0 then mempty else B.word8 (acc `shiftL` (8 - w `mod` 8))
      | bits == 7 = B.word8 acc' <> go (x + 1) 0 0
      | otherwise = go (x + 1) (bits + 1) acc'
      where
        acc' = (acc `shiftL` 1) .|. (if inSet (2 * fromIntegral x / fromIntegral w - 1.5) ci then 1 else 0)

main :: IO ()
main = do
  w <- (\as -> if null as then 200 else read (head as)) <$> getArgs
  putStr ("P4\n" ++ show w ++ " " ++ show w ++ "\n")
  hFlush stdout
  B.hPutBuilder stdout (mconcat [row w y | y <- [0 .. w - 1]])
