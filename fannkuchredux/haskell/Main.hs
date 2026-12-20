-- fannkuch-redux. Same work as the Benchmarks Game's plain C program fannkuchredux.gcc-8 (../c/main.c), on unboxed mutable arrays.
-- The Game's plain Haskell entry (fannkuchredux.ghc) works on lists, a different data structure; its array entries call unsafe reads.
{-# LANGUAGE BangPatterns #-}
import Control.Monad
import Control.Monad.ST
import Data.Array.ST
import System.Environment

fannkuch :: Int -> (Int, Int)
fannkuch n = runST $ do
  perm1 <- newListArray (0, n - 1) [0 ..] :: ST s (STUArray s Int Int)
  perm <- newArray (0, n - 1) 0 :: ST s (STUArray s Int Int)
  count <- newArray (0, n - 1) 0 :: ST s (STUArray s Int Int)
  let outer !r !flips !nperm !checksum = do
        forM_ [r, r - 1 .. 2] $ \k -> writeArray count (k - 1) k
        forM_ [0 .. n - 1] $ \i -> readArray perm1 i >>= writeArray perm i
        f <- readArray perm 0 >>= countFlips 0
        let flips' = max flips f
            checksum' = if even nperm then checksum + f else checksum - f
        next <- permute 1
        case next of
          Nothing -> return (checksum', flips')
          Just r' -> outer r' flips' (nperm + 1 :: Int) checksum'
      -- Count flips
      countFlips !f 0 = return f
      countFlips !f k = do
        let swap i = when (2 * i < k) $ do
              a <- readArray perm i
              b <- readArray perm (k - i)
              writeArray perm i b
              writeArray perm (k - i) a
              swap (i + 1)
        swap 0
        readArray perm 0 >>= countFlips (f + 1)
      -- Use incremental change to generate another permutation
      permute r
        | r == n = return Nothing
        | otherwise = do
            p0 <- readArray perm1 0
            forM_ [0 .. r - 1] $ \i -> readArray perm1 (i + 1) >>= writeArray perm1 i
            writeArray perm1 r p0
            c <- subtract 1 <$> readArray count r
            writeArray count r c
            if c > 0 then return (Just r) else permute (r + 1)
  outer n 0 0 0

main :: IO ()
main = do
  n <- (\as -> if null as then 7 else read (head as)) <$> getArgs
  let (checksum, flips) = fannkuch n
  putStrLn (show checksum ++ "\nPfannkuchen(" ++ show n ++ ") = " ++ show flips)
