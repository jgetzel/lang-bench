-- Entity simulation ("bunnymark" without drawing): see ../c/main.c for the rules. The natural Haskell shape: the world is an
-- immutable record, the balls a list of strict records stepped with mapAccumL (the random numbers), zipWith and folds.
-- No hand-shaped variant: unboxed mutable vectors of records need the vector or primitive package (README, Gaps).
import Data.Array.Unboxed
import Data.Bits
import Data.List (foldl', mapAccumL)
import Data.Word
import GHC.Float (castFloatToWord32)
import System.Environment

data Ent = Ent { ex, ey, evx, evy, et :: !Float, ekind :: !Word32 } -- ekind: 0 empty slot, 8 ball

data World = World { balls :: [Ent], heat :: [Float], rng :: !Word32, drawn :: !Word64, energy :: !Float }

lw, lh :: Int
lw = 80
lh = 18

tileSize, bs, dt :: Float
tileSize = 32.0
bs = 6.0
dt = 1.0 / 120.0

rnd :: Word32 -> Word32
rnd r0 = r2 `xor` (r2 `shiftL` 5)
  where r1 = r0 `xor` (r0 `shiftL` 13)
        r2 = r1 `xor` (r1 `shiftR` 17)

-- in [0,1)
unit :: Word32 -> Float
unit r = fromIntegral (r `shiftR` 8) / 16777216.0

-- floor with holes, platforms, pillars
solidTile :: Int -> Int -> Bool
solidTile c r = (r >= 16 && c `mod` 20 < 17) || (r == 11 && c `mod` 16 < 5) || (r >= 13 && c `mod` 32 == 30)

type Tiles = UArray Int Word8

-- left and right of the level is solid, above and below is air
solid :: Tiles -> Float -> Float -> Bool
solid tiles x y
  | x < 0 || x >= fromIntegral lw * tileSize = True
  | y < 0 || y >= fromIntegral lh * tileSize = False
  | otherwise = tiles ! (truncate (y / tileSize) * lw + truncate (x / tileSize)) == 1

tileLeft :: Float -> Float
tileLeft v = fromIntegral (floor (v / tileSize) :: Int) * tileSize

spawnBall :: Word32 -> Ent
spawnBall r = Ent (unit r * (fromIntegral lw * tileSize - bs)) (unit r1 * 160.0) ((unit r2 - 0.5) * 240.0) 0.0 (unit (rnd r2)) 8
  where r1 = rnd r
        r2 = rnd r1

ball :: Tiles -> Ent -> Word32 -> Ent
ball tiles e r
  | ny > fromIntegral lh * tileSize = (spawnBall r) { et = et e }
  | vy > 0 && solid tiles (x + bs * 0.5) (ny + bs) = e { ex = x, ey = tileLeft (ny + bs) - bs, evx = vx, evy = -(250.0 + unit r * 350.0) }
  | vy < 0 && solid tiles (x + bs * 0.5) ny = e { ex = x, evx = vx, evy = 0 }
  | otherwise = e { ex = x, ey = ny, evx = vx, evy = vy }
  where
    vy = min 900.0 (evy e + 900.0 * dt)
    nx = ex e + evx e * dt
    hitx = solid tiles (if evx e > 0 then nx + bs else nx) (ey e + bs * 0.5)
    x = if hitx then ex e else nx
    vx = if hitx then -(evx e) else evx e
    ny = ey e + vy * dt

-- every ball steps; an empty slot gets a ball
stress :: Tiles -> World -> World
stress tiles w = w { balls = balls', rng = rng' }
  where
    (rng', balls') = mapAccumL step (rng w) (balls w)
    step r0 e = let r = rnd r0 in (r, if ekind e == 8 then ball tiles e r else spawnBall r)

warm, stats, render :: World -> World
warm w = w { heat = zipWith (\h e -> h * 0.98 + abs (evy e) * dt) (heat w) (balls w) }
stats w = w { energy = foldl' (+) 0 (heat w) }
render w = w { drawn = foldl' (\h e -> fnv4 (fnv4 h (castFloatToWord32 (ex e))) (castFloatToWord32 (ey e))) (drawn w) (balls w) }

fnv4 :: Word64 -> Word32 -> Word64
fnv4 h0 v = (h3 `xor` fromIntegral (v `shiftR` 24)) * p
  where
    p = 1099511628211
    h1 = (h0 `xor` fromIntegral (v .&. 255)) * p
    h2 = (h1 `xor` fromIntegral (v `shiftR` 8 .&. 255)) * p
    h3 = (h2 `xor` fromIntegral (v `shiftR` 16 .&. 255)) * p

frame :: Tiles -> World -> World
frame tiles = render . stats . warm . stress tiles

main :: IO ()
main = do
  args <- getArgs
  let (k, steps) = case args of [a, b] -> (read a, read b); _ -> (1000, 100)
      tiles = listArray (0, lw * lh - 1) [if solidTile (i `mod` lw) (i `div` lw) then 1 else 0 | i <- [0 .. lw * lh - 1]]
      w0 = World (replicate k (Ent 0 0 0 0 0 0)) (replicate k 0) 2463534242 14695981039346656037 0
      w = foldl' (\w' _ -> frame tiles w') w0 [1 .. steps :: Int]
  putStrLn (show (drawn w) ++ " " ++ show (castFloatToWord32 (energy w)))
