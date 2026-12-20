-- n-body. Same work as the Benchmarks Game's plain C program nbody.gcc-8 (../c/main.c). The Game's Haskell entries use Foreign
-- pointers; this one keeps the bodies in a safe unboxed mutable array, seven doubles per body (x y z vx vy vz mass).
{-# LANGUAGE BangPatterns #-}
import Control.Monad
import Data.Array.IO
import System.Environment
import Text.Printf

solarMass, daysPerYear :: Double
solarMass = 4 * pi * pi
daysPerYear = 365.24

nb :: Int
nb = 5

initial :: [Double]
initial =
  [ 0, 0, 0, 0, 0, 0, solarMass
  , 4.84143144246472090e+00, -1.16032004402742839e+00, -1.03622044471123109e-01
  , 1.66007664274403694e-03 * daysPerYear, 7.69901118419740425e-03 * daysPerYear, -6.90460016972063023e-05 * daysPerYear
  , 9.54791938424326609e-04 * solarMass
  , 8.34336671824457987e+00, 4.12479856412430479e+00, -4.03523417114321381e-01
  , -2.76742510726862411e-03 * daysPerYear, 4.99852801234917238e-03 * daysPerYear, 2.30417297573763929e-05 * daysPerYear
  , 2.85885980666130812e-04 * solarMass
  , 1.28943695621391310e+01, -1.51111514016986312e+01, -2.23307578892655734e-01
  , 2.96460137564761618e-03 * daysPerYear, 2.37847173959480950e-03 * daysPerYear, -2.96589568540237556e-05 * daysPerYear
  , 4.36624404335156298e-05 * solarMass
  , 1.53796971148509165e+01, -2.59193146099879641e+01, 1.79258772950371181e-01
  , 2.68067772490389322e-03 * daysPerYear, 1.62824170038242295e-03 * daysPerYear, -9.51592254519715870e-05 * daysPerYear
  , 5.15138902046611451e-05 * solarMass ]

type Bodies = IOUArray Int Double

offsetMomentum :: Bodies -> IO ()
offsetMomentum a = do
  let go !i !px !py !pz
        | i == nb = return (px, py, pz)
        | otherwise = do
            vx <- readArray a (7*i+3); vy <- readArray a (7*i+4); vz <- readArray a (7*i+5); m <- readArray a (7*i+6)
            go (i + 1) (px + vx * m) (py + vy * m) (pz + vz * m)
  (px, py, pz) <- go 0 0 0 0
  writeArray a 3 (-px / solarMass); writeArray a 4 (-py / solarMass); writeArray a 5 (-pz / solarMass)

energy :: Bodies -> IO Double
energy a = outer 0 0
  where
    outer !i !e
      | i == nb = return e
      | otherwise = do
          x <- readArray a (7*i); y <- readArray a (7*i+1); z <- readArray a (7*i+2)
          vx <- readArray a (7*i+3); vy <- readArray a (7*i+4); vz <- readArray a (7*i+5); m <- readArray a (7*i+6)
          let inner !j !e'
                | j == nb = return e'
                | otherwise = do
                    dx <- (x -) <$> readArray a (7*j); dy <- (y -) <$> readArray a (7*j+1); dz <- (z -) <$> readArray a (7*j+2)
                    m2 <- readArray a (7*j+6)
                    inner (j + 1) (e' - (m * m2) / sqrt (dx*dx + dy*dy + dz*dz))
          inner (i + 1) (e + 0.5 * m * (vx*vx + vy*vy + vz*vz)) >>= outer (i + 1)

advance :: Bodies -> Double -> IO ()
advance a dt = do
  forM_ [0 .. nb - 1] $ \i -> do
    x <- readArray a (7*i); y <- readArray a (7*i+1); z <- readArray a (7*i+2); m <- readArray a (7*i+6)
    forM_ [i + 1 .. nb - 1] $ \j -> do
      dx <- (x -) <$> readArray a (7*j); dy <- (y -) <$> readArray a (7*j+1); dz <- (z -) <$> readArray a (7*j+2)
      m2 <- readArray a (7*j+6)
      let dsq = dx*dx + dy*dy + dz*dz
          mag = dt / (dsq * sqrt dsq)
          mj = m2 * mag
          mi = m * mag
      sub (7*i+3) (dx * mj); sub (7*i+4) (dy * mj); sub (7*i+5) (dz * mj)
      add (7*j+3) (dx * mi); add (7*j+4) (dy * mi); add (7*j+5) (dz * mi)
  forM_ [0 .. nb - 1] $ \i -> do
    vx <- readArray a (7*i+3); vy <- readArray a (7*i+4); vz <- readArray a (7*i+5)
    add (7*i) (vx * dt); add (7*i+1) (vy * dt); add (7*i+2) (vz * dt)
  where
    add k v = readArray a k >>= \o -> writeArray a k (o + v)
    sub k v = readArray a k >>= \o -> writeArray a k (o - v)

main :: IO ()
main = do
  n <- (\as -> if null as then 1000 else read (head as)) <$> getArgs
  a <- newListArray (0, 7 * nb - 1) initial
  offsetMomentum a
  energy a >>= printf "%.9f\n"
  replicateM_ n (advance a 0.01)
  energy a >>= printf "%.9f\n"
